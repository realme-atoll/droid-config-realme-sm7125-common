#!/bin/sh
cd /
touch /dev/.coldboot_done

export LD_LIBRARY_PATH=

# Save systemd notify socket name to let droid-init-done.sh pick it up later
if [ -n "${NOTIFY_SOCKET:-}" ]; then
    mkdir -p /run/droid-hal 2>/dev/null || true
    printf '%s\n' "$NOTIFY_SOCKET" > /run/droid-hal/notify-socket-name
fi

# Boot ADSP & CDSP subsystems early (matches SailfishOS-miatoll)
[ -w /sys/kernel/boot_adsp/boot ] && echo 1 > /sys/kernel/boot_adsp/boot
[ -w /sys/kernel/boot_cdsp/boot ] && echo 1 > /sys/kernel/boot_cdsp/boot

# Use exec nohup since systemd may send SIGHUP, but droid-hal-init doesn't
# handle it. This avoids having to modify android_system_core, which would
# require different handling for every different android version.
exec nohup /sbin/droid-hal-init
