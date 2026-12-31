#!/bin/sh
# Bring up QCA CLD3 wlan0/p2p0 interfaces on SM7125 once the modem subsystem is online.
# On Android, WifiHal writes ON to /dev/wlan; Sailfish OS uses wpa_supplicant + connman directly.

[ -d /sys/class/net/wlan0 ] && exit 0

modem_online() {
    for s in /sys/bus/msm_subsys/devices/subsys*; do
        [ -r "$s/name" ] || continue
        read -r name < "$s/name" || continue
        [ "$name" = modem ] || continue
        read -r state < "$s/state" && [ "$state" = ONLINE ]
        return
    done
    return 1
}

# A CLD3 write can block for 20 s, or return success even if driver load
# failed. Budget by uptime, leaving room under the unit's 90 s timeout for
# the last write and interface registration. Never touch a running wlan0.
read -r start _ < /proc/uptime || exit 1
deadline=$((${start%%.*} + 60))
attempts=0
reason="startup timed out"
while :; do
    [ -d /sys/class/net/wlan0 ] && exit 0
    read -r now _ < /proc/uptime || exit 1
    [ "${now%%.*}" -lt "$deadline" ] && [ "$attempts" -lt 3 ] || break
    if ! modem_online; then
        reason="modem is not online"
    elif [ ! -c /dev/wlan ]; then
        reason="missing /dev/wlan character device"
    else
        attempts=$((attempts + 1))
        if printf 'ON\n' > /dev/wlan; then
            reason="driver did not register wlan0"
        else
            reason="failed to write ON to /dev/wlan"
            echo "sm7125-wlan-init: $reason (attempt $attempts)" >&2
        fi
        # Give the kernel time to publish wlan0 before another request.
        i=0
        while [ "$i" -lt 5 ]; do
            [ -d /sys/class/net/wlan0 ] && exit 0
            sleep 1
            i=$((i + 1))
        done
        continue
    fi
    sleep 1
done

echo "sm7125-wlan-init: wlan0 unavailable after $attempts attempts ($reason)" >&2
exit 1
