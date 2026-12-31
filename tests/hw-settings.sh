#!/bin/sh
# Simulate thermal probe order and RAM variants without touching real sysfs.
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sed 's|/run/sm7125|.|;s|/sys/class/|./|g;s|/proc/meminfo|meminfo|' \
    "$(dirname "$0")/../sparse/usr/bin/droid/sm7125-hw-settings.sh" > "$work/init.sh"
cd "$work"
mkdir -p power_supply/battery
echo 250 > power_supply/battery/temp
zone() {
    mkdir -p "thermal/thermal_zone$1"
    echo "$2" > "thermal/thermal_zone$1/type"
    echo 27000 > "thermal/thermal_zone$1/temp"
}
zone 7 cpu-0-max-step
zone 1 cpu-1-max-step
zone 5 sdm-skin-therm-usr
zone 2 gpu
echo 'MemTotal: 5580116 kB' > meminfo
sh init.sh
grep -q '^Temp: ./power_supply/battery/temp dC$' thermal.conf
grep -A1 '^Name: core1$' thermal.conf | grep -q 'thermal_zone1/temp mC'
grep -A1 '^Name: core0$' thermal.conf | grep -q 'thermal_zone7/temp mC'
grep -A1 '^Name: surface$' thermal.conf | grep -q 'thermal_zone5/temp mC'
[ "$(grep -c '^Name:' thermal.conf)" = 4 ]
grep -q '/warning/used=1185774$' memnotify.conf
grep -q '/critical/used=1325277$' memnotify.conf
rm -r thermal
echo 'MemTotal: 8000000 kB' > meminfo
sh init.sh
[ "$(grep -c '^Name:' thermal.conf)" = 1 ]
grep -q '/warning/used=1700000$' memnotify.conf
grep -q '/critical/used=1900000$' memnotify.conf
echo "PASS thermal sensors and memory thresholds"
