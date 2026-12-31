#!/bin/sh
# DSME and MCE read these defaults once at startup. Keep /etc read-only.
set -eu
cd /run/sm7125

# Report temperatures to CSD. Equal thresholds suppress policy transitions:
# leave thermal protection to the kernel and the vendor thermal service.
sensor() {
    [ -r "$2" ] || return 0
    cat <<END
Name: $1
Temp: $2 $3
Low:     -50 30 60
Normal:  -50 30 60
Warning: 150 30 60
Alert:   150 30 60
Fatal:   150 30 60
Invalid: 150 30 60
END
}

# Qualcomm thermal zone numbers depend on probe order.
{
    sensor battery /sys/class/power_supply/battery/temp dC
    for zone in /sys/class/thermal/thermal_zone*; do
        [ -r "$zone/type" ] && read -r type < "$zone/type" || continue
        case "$type" in
            cpu-0-max-step) sensor core0 "$zone/temp" mC ;;
            cpu-1-max-step) sensor core1 "$zone/temp" mC ;;
            sdm-skin-therm-usr) sensor surface "$zone/temp" mC ;;
        esac
    done
} > thermal.conf

# MCE's cgroup v1 mempressure plugin expects used pages, including cache.
# Scale the warning and critical defaults to actual RAM on 6/8 GB variants.
awk '/^MemTotal:/ { pages=int($2/4) }
     END {
         if (!pages) exit 1
         print "/system/osso/dsm/memnotify/warning/used=" int(pages*0.85)
         print "/system/osso/dsm/memnotify/critical/used=" int(pages*0.95)
     }' /proc/meminfo > memnotify.conf
