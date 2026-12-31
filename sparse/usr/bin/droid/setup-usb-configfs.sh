#!/bin/sh
# Prepare /config/usb_gadget/g1 with configs/b.1 for usb-moded.
# hybris-boot's init-debug leaves configs/c.1 (rndis.usb0) bound to UDC, which
# blocks creating configs/b.1 with EBUSY on Qualcomm configfs kernels.

if ! grep -q ' /config ' /proc/mounts; then
    mkdir -p /config
    mount -t configfs none /config 2>/dev/null || exit 0
fi

G=/config/usb_gadget/g1
mkdir -p "$G" 2>/dev/null || exit 0

if [ ! -d "$G/configs/b.1" ]; then
    if [ -w "$G/UDC" ] && [ -n "$(cat "$G/UDC" 2>/dev/null)" ]; then
        echo "" > "$G/UDC" 2>/dev/null || true
    fi
    if [ -d "$G/configs/c.1" ]; then
        for s in "$G/configs/c.1/"*; do
            [ -L "$s" ] && rm -f "$s" 2>/dev/null || true
        done
        [ -L "$G/os_desc/c.1" ] && rm -f "$G/os_desc/c.1" 2>/dev/null || true
        for s in "$G/configs/c.1/strings/"*; do
            [ -d "$s" ] && rmdir "$s" 2>/dev/null || true
        done
        rmdir "$G/configs/c.1" 2>/dev/null || true
    fi
fi

mkdir -p "$G/strings/0x409" "$G/configs/b.1/strings/0x409" 2>/dev/null || exit 0

echo 0x0200 > "$G/bcdUSB" 2>/dev/null || true
echo 0x22d9 > "$G/idVendor" 2>/dev/null || true
echo 1 > "$G/os_desc/use" 2>/dev/null || true
echo 0x1 > "$G/os_desc/b_vendor_code" 2>/dev/null || true
echo MSFT100 > "$G/os_desc/qw_sign" 2>/dev/null || true
echo 900 > "$G/configs/b.1/MaxPower" 2>/dev/null || true

SERIAL="$(sed -n 's/.*androidboot\.serialno=\([^ ]*\).*/\1/p' /proc/cmdline 2>/dev/null | head -n 1)"
[ -n "$SERIAL" ] || SERIAL="sm7125"
MODEL="$(sed -n 's/^ro\.product\.system\.model=//p' /system/build.prop 2>/dev/null | head -n 1)"
[ -n "$MODEL" ] || MODEL="realme SM7125"

echo "$SERIAL" > "$G/strings/0x409/serialnumber" 2>/dev/null || true
echo "realme" > "$G/strings/0x409/manufacturer" 2>/dev/null || true
echo "$MODEL" > "$G/strings/0x409/product" 2>/dev/null || true

# Free usb0 if hybris-boot's init-debug created functions/rndis.usb0.
for old in rndis.usb0 rndis.rndis; do
    [ -d "$G/functions/$old" ] && rmdir "$G/functions/$old" 2>/dev/null || true
done

for fn in ncm.usb0 ffs.mtp mass_storage.usb0; do
    mkdir -p "$G/functions/$fn" 2>/dev/null || true
done

# Advertise WINNCM so Windows 10/11 binds UsbNcm.sys natively alongside macOS/Linux CDC-NCM.
if [ -w "$G/functions/ncm.usb0/os_desc/interface.ncm/compatible_id" ]; then
    echo WINNCM > "$G/functions/ncm.usb0/os_desc/interface.ncm/compatible_id" 2>/dev/null || true
fi

[ -e "$G/os_desc/b.1" ] || [ -L "$G/os_desc/b.1" ] || ln -s "$G/configs/b.1" "$G/os_desc/b.1" 2>/dev/null || true

# Disable non-Android g_ether developer_mode.ini when developer_mode-android.ini
# is present so usb_moded does not expose a duplicate developer_mode entry.
if [ -f /etc/usb-moded/dyn-modes/developer_mode-android.ini ] \
        && [ -f /etc/usb-moded/dyn-modes/developer_mode.ini ]; then
    mv -f /etc/usb-moded/dyn-modes/developer_mode.ini /etc/usb-moded/dyn-modes/developer_mode.ini.disabled 2>/dev/null || true
fi

mkdir -p /dev/mtp 2>/dev/null || true
exit 0
