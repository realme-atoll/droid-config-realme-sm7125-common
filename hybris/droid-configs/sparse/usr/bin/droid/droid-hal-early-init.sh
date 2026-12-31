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
    for b in binder hwbinder vndbinder puddlejumper hwpuddlejumper vndpuddlejumper anbox-binder anbox-hwbinder anbox-vndbinder; do
        if [ -e "/dev/binderfs/$b" ]; then
            chmod 0666 "/dev/binderfs/$b" 2>/dev/null || true
            [ -e "/dev/$b" ] || ln -sf "/dev/binderfs/$b" "/dev/$b" 2>/dev/null || true
        fi
    done
fi

if [ -x /usr/bin/droid/stune-fix.sh ]; then
    sh /usr/bin/droid/stune-fix.sh
fi

# Match SailfishOS-miatoll: bind-mount 64-bit audio helper libs over /vendor/lib/
# paths hardcoded inside audio.primary.atoll.so when loaded by 64-bit pulseaudio.
for lib in libqtigef.so soundfx/libqcompostprocbundle.so soundfx/libqcomvisualizer.so; do
    if [ -f "/vendor/lib64/$lib" ] && [ -f "/vendor/lib/$lib" ] \
        && ! awk -v p="/vendor/lib/$lib" '$2 == p { found = 1 } END { exit !found }' /proc/mounts; then
        mount --bind "/vendor/lib64/$lib" "/vendor/lib/$lib" || true
    fi
done

# Keep UFS RPMB well-known LUN (W-LUN 0x44 -> SCSI LUN 49476, typically sg2) awake
# so qseecomd/Gatekeeper/Goodix TA never hit EBUSY (-16).
for sg in /sys/class/scsi_generic/sg*; do
    case "$(readlink -f "$sg/device" 2>/dev/null)" in
        *:49476)
            [ -w "$sg/device/power/control" ] && echo on > "$sg/device/power/control" 2>/dev/null || true
            ;;
    esac
done

# Hide disabled vendor.vibrator-1-0 (see overrides.rc) from /vendor/etc/vintf/manifest.xml
# so host hwservicemanager does not loop ctl.interface_start when clients (e.g. Waydroid
# HALIUM_11 via /dev/host_hwbinder) look up android.hardware.vibrator@1.0::IVibrator/default.
if [ -f /vendor/etc/vintf/manifest.xml ] \
    && ! awk '$2 == "/vendor/etc/vintf/manifest.xml" { found = 1 } END { exit !found }' /proc/mounts; then
    python3 - <<'PY' || true
import os
import sys
import xml.etree.ElementTree as ET
src = "/vendor/etc/vintf/manifest.xml"
dst = "/run/sm7125-vendor-manifest.xml"
tmp = dst + ".tmp"
try:
    tree = ET.parse(src)
    root = tree.getroot()
    removed = 0
    for hal in list(root.findall("hal")):
        name = hal.find("name")
        if name is not None and name.text and name.text.strip() == "android.hardware.vibrator":
            root.remove(hal)
            removed += 1
    if removed:
        tree.write(tmp, encoding="utf-8", xml_declaration=True)
        os.chmod(tmp, 0o644)
        os.replace(tmp, dst)
except Exception as exc:
    if os.path.exists(tmp):
        os.unlink(tmp)
    print(f"droid-hal-early-init: failed to filter {src}: {exc}", file=sys.stderr)
PY
    if [ -s /run/sm7125-vendor-manifest.xml ]; then
        mount --bind /run/sm7125-vendor-manifest.xml /vendor/etc/vintf/manifest.xml || true
    fi
fi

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
