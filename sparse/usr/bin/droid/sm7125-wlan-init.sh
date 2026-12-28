#!/bin/sh
# Bring up QCA CLD3 wlan0/p2p0 interfaces on SM7125 once the modem subsystem is online.
# On Android, WifiHal writes ON to /dev/wlan; Sailfish OS uses wpa_supplicant + connman directly.

[ -d /sys/class/net/wlan0 ] && exit 0

i=0
while [ "$i" -lt 60 ]; do
    if [ "$(cat /sys/bus/msm_subsys/devices/subsys0/state 2>/dev/null)" = "ONLINE" ] && [ -e /dev/wlan ]; then
        echo ON > /dev/wlan 2>/dev/null || true
        break
    fi
    sleep 1
    i=$((i + 1))
done

# Wait briefly for wlan0 to register.
i=0
while [ "$i" -lt 10 ]; do
    [ -d /sys/class/net/wlan0 ] && exit 0
    sleep 1
    i=$((i + 1))
done
exit 0
