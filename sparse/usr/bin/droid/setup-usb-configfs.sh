#!/bin/sh
# Create /config/usb_gadget/g1 for usb-moded on SM7125 (0009-hybris disables Android USB rc import).

if ! grep -q ' /config ' /proc/mounts; then
    mkdir -p /config
    mount -t configfs none /config 2>/dev/null || exit 0
fi

G=/config/usb_gadget/g1
mkdir -p "$G" "$G/strings/0x409" "$G/configs/b.1/strings/0x409" 2>/dev/null || exit 0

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

for fn in rndis.rndis gsi.rndis ffs.mtp mass_storage.usb0; do
    mkdir -p "$G/functions/$fn" 2>/dev/null || true
done

[ -e "$G/os_desc/b.1" ] || ln -s "$G/configs/b.1" "$G/os_desc/b.1" 2>/dev/null || true

mkdir -p /dev/mtp 2>/dev/null || true
exit 0
