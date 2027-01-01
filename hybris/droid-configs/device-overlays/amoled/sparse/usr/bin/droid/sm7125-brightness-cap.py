#!/usr/bin/env python3
"""Scale manual AMOLED brightness to 2047 and let MCE control auto brightness."""

import signal
import subprocess
import sys

CAP_NODE = "/sys/kernel/oppo_display/max_brightness"
MANUAL_CAP = 2047
DISPLAY = "/system/osso/dsm/display"
# The master sensor switch and the display's automatic brightness switch
# are independent. MCE can keep the sensor on for other consumers.
KEYS = (f"{DISPLAY}/als_enabled", f"{DISPLAY}/als_autobrightness")


def read_flag(key):
    reply = subprocess.check_output(
        [
            "dbus-send", "--system", "--print-reply=literal",
            "--dest=com.nokia.mce", "/com/nokia/mce/request",
            "com.nokia.mce.request.get_config", f"string:{key}",
        ],
        text=True, timeout=5,
    ).split()
    if reply == ["variant", "boolean", "true"]:
        return True
    if reply == ["variant", "boolean", "false"]:
        return False
    raise ValueError(f"unexpected MCE reply for {key}")


def sync_cap(previous):
    target = 0 if all(read_flag(key) for key in KEYS) else MANUAL_CAP
    if target != previous:
        # The kernel reapplies the cap to the current backlight under lock.
        # Replaying a brightness read here could race a slider or blank event.
        with open(CAP_NODE, "w", encoding="ascii") as node:
            node.write(f"{target}\n")
        print(f"AMOLED brightness cap: {target}", flush=True)
    return target


def main():
    rules = [
        "type='signal',sender='com.nokia.mce',interface='com.nokia.mce.signal',"
        f"member='config_change_ind',arg0='{key}'"
        for key in KEYS
    ]
    rules.append("type='signal',sender='org.freedesktop.DBus',"
                 "member='NameOwnerChanged',arg0='com.nokia.mce'")
    # --profile gives one line per signal. Re-read MCE instead of applying
    # queued values. The initial bus name signals also cover the interval
    # between launching dbus-monitor and installing its match rules.
    with subprocess.Popen(
        ["dbus-monitor", "--system", "--profile", *rules],
        stdout=subprocess.PIPE, text=True,
    ) as monitor:
        try:
            previous = sync_cap(None)
            for line in monitor.stdout:
                if line.startswith("sig\t"):
                    previous = sync_cap(previous)
        finally:
            monitor.terminate()


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        sys.exit(f"sm7125-brightness-cap: {exc}")
    # systemd restarts on monitor EOF as well as query or sysfs failure.
    sys.exit("sm7125-brightness-cap: D-Bus monitor disconnected")
