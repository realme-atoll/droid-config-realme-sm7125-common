#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/statfs.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

#ifndef MSDOS_SUPER_MAGIC
#define MSDOS_SUPER_MAGIC 0x4d44UL
#endif

#ifndef O_TMPFILE
#define O_TMPFILE 020200000
#endif

/* Fixed Linux arm64 AIO ABI (include/uapi/linux/aio_abi.h & asm-generic/unistd.h). */
#define SM7125_NR_io_setup     0
#define SM7125_NR_io_destroy   1
#define SM7125_NR_io_submit    2
#define SM7125_NR_io_cancel    3
#define SM7125_NR_io_getevents 4
#define SM7125_IOCB_CMD_PREAD  0

struct sm7125_io_event {
    uint64_t data;
    uint64_t obj;
    int64_t  res;
    int64_t  res2;
};

struct sm7125_iocb {
    uint64_t aio_data;
    uint32_t aio_key;
    int32_t  aio_rw_flags;
    uint16_t aio_lio_opcode;
    int16_t  aio_reqprio;
    uint32_t aio_fildes;
    uint64_t aio_buf;
    uint64_t aio_nbytes;
    int64_t  aio_offset;
    uint64_t aio_reserved2;
    uint32_t aio_flags;
    uint32_t aio_resfd;
};

_Static_assert(sizeof(struct sm7125_iocb) == 64, "iocb must be 64 bytes");
_Static_assert(sizeof(struct sm7125_io_event) == 32, "io_event must be 32 bytes");

#define MTP_EP2_PATH  "/dev/mtp/ep2"
#define AIO_DEPTH     8
#define AIO_BUF_SIZE  65536U  /* 64 KiB: 512-byte aligned, kmalloc order-4 */

enum slot_state {
    SLOT_IDLE = 0,
    SLOT_INFLIGHT,
    SLOT_DONE,
};

static int (*real_open_fn)(const char *, int, ...);
static ssize_t (*real_read_fn)(int, void *, size_t);
static int (*real_close_fn)(int);
static int (*real_fallocate_fn)(int, int, off_t, off_t);
static int (*real_fallocate64_fn)(int, int, off64_t, off64_t);

static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_getevents_cv = PTHREAD_COND_INITIALIZER;
static int g_getevents_waiters = 0;
static int g_ep2_fd = -1;
static int g_aio_init_tried = 0;
static int g_aio_ok = 0;
static int g_closing = 0;
static int g_dead = 0;
static unsigned long g_ctx = 0;
static unsigned char *g_buf[AIO_DEPTH];
static struct sm7125_iocb g_iocb[AIO_DEPTH];
static enum slot_state g_state[AIO_DEPTH];
static size_t g_len[AIO_DEPTH];
static size_t g_off[AIO_DEPTH];
static int g_err[AIO_DEPTH];
static int g_head = 0;
static int g_tail = 0;
static int g_inflight = 0;

static pthread_once_t g_syms_once = PTHREAD_ONCE_INIT;

static void init_syms(void)
{
    real_open_fn = dlsym(RTLD_NEXT, "open");
    real_read_fn = dlsym(RTLD_NEXT, "read");
    real_close_fn = dlsym(RTLD_NEXT, "close");
    real_fallocate_fn = dlsym(RTLD_NEXT, "fallocate");
    real_fallocate64_fn = dlsym(RTLD_NEXT, "fallocate64");
}

static void ensure_syms(void)
{
    pthread_once(&g_syms_once, init_syms);
}

static int is_vfat_fd(int fd)
{
    struct statfs st;
    return fd >= 0 && fstatfs(fd, &st) == 0 &&
           (unsigned long)st.f_type == MSDOS_SUPER_MAGIC;
}

static void aio_teardown_locked(void)
{
    if (g_aio_ok) {
        struct sm7125_io_event ev;
        unsigned long ctx = g_ctx;
        for (int i = 0; i < AIO_DEPTH; i++) {
            if (g_state[i] == SLOT_INFLIGHT)
                syscall(SM7125_NR_io_cancel, ctx, &g_iocb[i], &ev);
        }
        g_aio_ok = 0;
        while (g_getevents_waiters > 0)
            pthread_cond_wait(&g_getevents_cv, &g_mu);
        syscall(SM7125_NR_io_destroy, ctx);
        g_ctx = 0;
    }
    for (int i = 0; i < AIO_DEPTH; i++) {
        free(g_buf[i]);
        g_buf[i] = NULL;
        g_state[i] = SLOT_IDLE;
        g_len[i] = 0;
        g_off[i] = 0;
        g_err[i] = 0;
    }
    g_head = 0;
    g_tail = 0;
    g_inflight = 0;
    g_aio_init_tried = 0;
    g_dead = 0;
}

static void aio_refill_locked(int fd)
{
    if (!g_aio_ok || g_dead || g_closing)
        return;

    while (g_state[g_tail] == SLOT_IDLE) {
        struct sm7125_iocb *cb = &g_iocb[g_tail];
        memset(cb, 0, sizeof(*cb));
        cb->aio_data = (uint64_t)(unsigned int)g_tail;
        cb->aio_lio_opcode = SM7125_IOCB_CMD_PREAD;
        cb->aio_fildes = (uint32_t)fd;
        cb->aio_buf = (uint64_t)(uintptr_t)g_buf[g_tail];
        cb->aio_nbytes = AIO_BUF_SIZE;
        cb->aio_offset = 0;

        struct sm7125_iocb *ptrs[1] = { cb };
        long rc = syscall(SM7125_NR_io_submit, g_ctx, 1L, ptrs);
        if (rc != 1) {
            if (rc < 0 && (errno == ESHUTDOWN || errno == ENODEV))
                g_dead = 1;
            break;
        }
        g_state[g_tail] = SLOT_INFLIGHT;
        g_len[g_tail] = 0;
        g_off[g_tail] = 0;
        g_err[g_tail] = 0;
        g_inflight++;
        g_tail = (g_tail + 1) % AIO_DEPTH;
    }
}

static int aio_init_locked(int fd)
{
    if (g_aio_init_tried)
        return g_aio_ok;
    g_aio_init_tried = 1;

    unsigned long ctx = 0;
    if (syscall(SM7125_NR_io_setup, (unsigned int)AIO_DEPTH, &ctx) != 0)
        return 0;

    for (int i = 0; i < AIO_DEPTH; i++) {
        void *p = NULL;
        if (posix_memalign(&p, 4096, AIO_BUF_SIZE) != 0 || !p) {
            for (int j = 0; j < i; j++) {
                free(g_buf[j]);
                g_buf[j] = NULL;
            }
            syscall(SM7125_NR_io_destroy, ctx);
            return 0;
        }
        g_buf[i] = (unsigned char *)p;
        g_state[i] = SLOT_IDLE;
        g_len[i] = 0;
        g_off[i] = 0;
        g_err[i] = 0;
    }

    g_ctx = ctx;
    g_head = 0;
    g_tail = 0;
    g_inflight = 0;
    g_dead = 0;
    g_aio_ok = 1;

    aio_refill_locked(fd);
    if (g_inflight == 0) {
        aio_teardown_locked();
        /* Prevent retrying forever if kernel f_fs rejects AIO */
        g_aio_init_tried = 1;
        return 0;
    }
    return 1;
}

int open(const char *path, int flags, ...)
{
    mode_t mode = 0;
    int has_mode = (flags & O_CREAT) || ((flags & O_TMPFILE) == O_TMPFILE);
    if (has_mode) {
        va_list ap;
        va_start(ap, flags);
        mode = (mode_t)va_arg(ap, int);
        va_end(ap);
    }

    ensure_syms();
    if (!real_open_fn) {
        errno = ENOSYS;
        return -1;
    }

    int fd = has_mode ? real_open_fn(path, flags, mode) : real_open_fn(path, flags);
    if (fd >= 0 && strcmp(path, MTP_EP2_PATH) == 0) {
        pthread_mutex_lock(&g_mu);
        if (g_ep2_fd >= 0 && g_ep2_fd != fd)
            aio_teardown_locked();
        g_closing = 0;
        __atomic_store_n(&g_ep2_fd, fd, __ATOMIC_RELEASE);
        pthread_mutex_unlock(&g_mu);
    }
    return fd;
}

int close(int fd)
{
    ensure_syms();
    if (!real_close_fn) {
        errno = ENOSYS;
        return -1;
    }

    if (fd >= 0 && fd == __atomic_load_n(&g_ep2_fd, __ATOMIC_ACQUIRE)) {
        pthread_mutex_lock(&g_mu);
        if (fd == g_ep2_fd) {
            g_closing = 1;
            __atomic_store_n(&g_ep2_fd, -1, __ATOMIC_RELEASE);
            aio_teardown_locked();
            g_closing = 0;
        }
        pthread_mutex_unlock(&g_mu);
    }
    return real_close_fn(fd);
}

ssize_t read(int fd, void *buf, size_t count)
{
    if (fd < 0 || fd != __atomic_load_n(&g_ep2_fd, __ATOMIC_ACQUIRE)) {
        ensure_syms();
        if (!real_read_fn) {
            errno = ENOSYS;
            return -1;
        }
        return real_read_fn(fd, buf, count);
    }

    if (count == 0)
        return 0;

    ensure_syms();
    pthread_mutex_lock(&g_mu);
    if (fd != g_ep2_fd || g_closing) {
        pthread_mutex_unlock(&g_mu);
        errno = ESHUTDOWN;
        return -1;
    }

    if (!aio_init_locked(fd)) {
        pthread_mutex_unlock(&g_mu);
        if (!real_read_fn) {
            errno = ENOSYS;
            return -1;
        }
        return real_read_fn(fd, buf, count);
    }

    while (g_state[g_head] != SLOT_DONE) {
        if (g_inflight == 0) {
            if (g_dead) {
                pthread_mutex_unlock(&g_mu);
                errno = ESHUTDOWN;
                return -1;
            }
            aio_refill_locked(fd);
            if (g_inflight == 0) {
                pthread_mutex_unlock(&g_mu);
                errno = EIO;
                return -1;
            }
        }

        unsigned long ctx = g_ctx;
        g_getevents_waiters++;
        pthread_mutex_unlock(&g_mu);

        struct sm7125_io_event evs[AIO_DEPTH];
        /* Bound wait so aio_teardown_locked() cannot deadlock if f_fs rejects io_cancel. */
        struct timespec timeout = { .tv_sec = 0, .tv_nsec = 200000000L };
        long n = syscall(SM7125_NR_io_getevents, ctx, 1L, (long)AIO_DEPTH, evs, &timeout);
        int saved_errno = errno;

        pthread_mutex_lock(&g_mu);
        g_getevents_waiters--;
        if (g_getevents_waiters == 0)
            pthread_cond_broadcast(&g_getevents_cv);

        if (n < 0) {
            int closing = (fd != g_ep2_fd || g_closing || !g_aio_ok);
            pthread_mutex_unlock(&g_mu);
            errno = (closing && saved_errno == EINTR) ? ESHUTDOWN : saved_errno;
            return -1;
        }
        if (fd != g_ep2_fd || g_closing || !g_aio_ok) {
            pthread_mutex_unlock(&g_mu);
            errno = ESHUTDOWN;
            return -1;
        }
        if (n == 0)
            continue;
        for (long i = 0; i < n; i++) {
            uint64_t slot = evs[i].data;
            if (slot >= AIO_DEPTH || g_state[slot] != SLOT_INFLIGHT)
                continue;
            g_inflight--;
            if (evs[i].res >= 0) {
                g_len[slot] = (size_t)evs[i].res;
                g_off[slot] = 0;
                g_err[slot] = 0;
            } else {
                int e = (int)(-evs[i].res);
                g_len[slot] = 0;
                g_off[slot] = 0;
                g_err[slot] = e;
                if (e == ESHUTDOWN || e == ENODEV)
                    g_dead = 1;
            }
            g_state[slot] = SLOT_DONE;
        }
    }

    int s = g_head;
    if (g_err[s] != 0) {
        int e = g_err[s];
        g_state[s] = SLOT_IDLE;
        g_err[s] = 0;
        g_head = (g_head + 1) % AIO_DEPTH;
        aio_refill_locked(fd);
        pthread_mutex_unlock(&g_mu);
        errno = e;
        return -1;
    }

    size_t avail = g_len[s] - g_off[s];
    if (avail == 0) {
        /* USB zero-length packet (ZLP). */
        g_state[s] = SLOT_IDLE;
        g_len[s] = 0;
        g_off[s] = 0;
        g_head = (g_head + 1) % AIO_DEPTH;
        aio_refill_locked(fd);
        pthread_mutex_unlock(&g_mu);
        return 0;
    }

    size_t copy_n = avail < count ? avail : count;
    memcpy(buf, g_buf[s] + g_off[s], copy_n);
    g_off[s] += copy_n;
    if (g_off[s] == g_len[s]) {
        g_state[s] = SLOT_IDLE;
        g_len[s] = 0;
        g_off[s] = 0;
        g_head = (g_head + 1) % AIO_DEPTH;
        aio_refill_locked(fd);
    }
    pthread_mutex_unlock(&g_mu);
    return (ssize_t)copy_n;
}

int fallocate(int fd, int mode, off_t offset, off_t len)
{
    /* Linux 4.14 fat_fallocate(mode=0) synchronously zero-fills the entire file
     * on vfat (mounted with flush), stalling buteo-mtp in D-state on large MTP
     * copies and blocking usb_moded. Skip preallocation on FAT; write() fills
     * the real bytes and still reports ENOSPC if full. */
    if (mode == 0 && is_vfat_fd(fd))
        return 0;

    ensure_syms();
    if (!real_fallocate_fn) {
        errno = ENOSYS;
        return -1;
    }
    return real_fallocate_fn(fd, mode, offset, len);
}

int fallocate64(int fd, int mode, off64_t offset, off64_t len)
{
    if (mode == 0 && is_vfat_fd(fd))
        return 0;

    ensure_syms();
    if (!real_fallocate64_fn) {
        errno = ENOSYS;
        return -1;
    }
    return real_fallocate64_fn(fd, mode, offset, len);
}
