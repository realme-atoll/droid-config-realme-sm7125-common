#!/bin/sh
# Match SailfishOS-miatoll droid-system early init: audio module symlink + stune + binderfs links.

for mod in /usr/lib64/pulse-*/modules/libdroid-util.so; do
    if [ -f "$mod" ] && [ ! -e /usr/lib64/pulseaudio/libdroid-util.so ]; then
        mkdir -p /usr/lib64/pulseaudio
        ln -sf "$mod" /usr/lib64/pulseaudio/libdroid-util.so
        break
    fi
done

# Mount binderfs and expose /dev/{binder,hwbinder,vndbinder} for SM7125 kernels
# built with CONFIG_ANDROID_BINDERFS=y (no static devtmpfs binder nodes).
if [ ! -e /dev/binder ] && grep -qw binder /proc/filesystems; then
    mkdir -p /dev/binderfs
    if ! grep -q ' /dev/binderfs ' /proc/mounts; then
        mount -t binder binder /dev/binderfs 2>/dev/null || true
    fi
    chmod 0755 /dev/binderfs 2>/dev/null || true
fi
if [ -d /dev/binderfs ]; then
    for b in binder hwbinder vndbinder; do
        if [ -e "/dev/binderfs/$b" ]; then
            chmod 0666 "/dev/binderfs/$b" 2>/dev/null || true
            [ -e "/dev/$b" ] || ln -s "/dev/binderfs/$b" "/dev/$b" 2>/dev/null || true
        fi
    done
fi

if [ -x /usr/bin/droid/stune-fix.sh ]; then
    sh /usr/bin/droid/stune-fix.sh
fi

# Match SailfishOS-miatoll: bind-mount 64-bit audio helper libs over /vendor/lib/
# paths hardcoded inside audio.primary.atoll.so when loaded by 64-bit pulseaudio.
for lib in libqtigef.so soundfx/libqcompostprocbundle.so soundfx/libqcomvisualizer.so; do
    if [ -f "/vendor/lib64/$lib" ] && [ -f "/vendor/lib/$lib" ]; then
        mount --bind "/vendor/lib64/$lib" "/vendor/lib/$lib" 2>/dev/null || true
    fi
done

# RMX2170/RMX3081 media_profiles_vendor.xml skips cameraId="3", causing
# MediaProfiles.cpp:642 CHECK(refIndex != -1) to abort minimediaservice.
if [ -f /vendor/etc/media_profiles.xml ] && [ -f /vendor/etc/media_profiles_vendor.xml ] \
        && ! grep -q 'cameraId="3"' /vendor/etc/media_profiles_vendor.xml; then
    mount --bind /vendor/etc/media_profiles.xml /vendor/etc/media_profiles_vendor.xml 2>/dev/null || true
fi

# Keep UFS RPMB well-known LUN (W-LUN 0x44 -> SCSI LUN 49476, typically sg2) awake
# so qseecomd/Gatekeeper/Goodix TA never hit EBUSY (-16).
for sg in /sys/class/scsi_generic/sg*; do
    case "$(readlink -f "$sg/device" 2>/dev/null)" in
        *:49476)
            [ -w "$sg/device/power/control" ] && echo on > "$sg/device/power/control" 2>/dev/null || true
            ;;
    esac
done

# Match Ubuntu Touch sm7125-subsys.sh: ensure Android user-0 fpdata dirs exist
# for Oplus Goodix optical fingerprint HAL (hardcodes /data/vendor_de/0/fpdata).
for fpdir in /data/system/users/0/fpdata /data/vendor_de/0/fpdata; do
    parent="$(dirname "$fpdir")"
    if [ ! -d "$parent" ]; then
        mkdir -p "$parent" 2>/dev/null || true
        chown 1000:1000 "$parent" 2>/dev/null || true
        chmod 0700 "$parent" 2>/dev/null || true
    fi
    if [ ! -d "$fpdir" ]; then
        mkdir -p "$fpdir" 2>/dev/null || true
        chown 1000:1000 "$fpdir" 2>/dev/null || true
        chmod 0770 "$fpdir" 2>/dev/null || true
    fi
done
