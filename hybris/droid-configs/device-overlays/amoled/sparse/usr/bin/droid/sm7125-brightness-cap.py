#!/usr/bin/env python3
"""Cap manual AMOLED brightness slider at 2047 while keeping 4095 for ALS sunlight HBM.

Watches MCE's /system/osso/dsm/display/als_enabled setting over system D-Bus
(zero polling once initial state is known) and toggles /sys/kernel/oppo_display/max_brightness:
  - ALS disabled (manual mode): 2047 -> slider 0..100% scales smoothly to 1..2047
  - ALS enabled (auto mode):       0 -> 70-sm7125-amoled-als.ini controls up to 4095
"""

import os
import re
import select
import signal
import subprocess
import sys
import time

ALS_KEY = "/system/osso/dsm/display/als_enabled"
CAP_NODE = "/sys/kernel/oppo_display/max_brightness"
BL_NODE = "/sys/class/backlight/panel0-backlight/brightness"
MANUAL_CAP = 2047

BOOL_RE = re.compile(r"\bboolean\s+(true|false)\b")

_running = True


def _stop(_signum, _frame):
    global _running
    _running = False


def parse_als_bool(text):
    """Return True/False from dbus-send/dbus-monitor boolean payload, or None."""
    m = BOOL_RE.search(text)
    if not m:
        return None
    return m.group(1) == "true"


def apply_cap(als_enabled, last_state):
    target = 0 if als_enabled else MANUAL_CAP
    if target == last_state:
        return last_state
    try:
        with open(CAP_NODE, "w", encoding="ascii") as f:
            f.write(f"{target}\n")
    except OSError as exc:
        print(f"sm7125-brightness-cap: failed writing {CAP_NODE}: {exc}", file=sys.stderr, flush=True)
        return last_state
    # Only re-apply current brightness when engaging the manual cap so exiting
    # manual mode never flashes raw 4095 before MCE sends the next ALS level.
    if target == MANUAL_CAP:
        try:
            with open(BL_NODE, "r", encoding="ascii") as f:
                cur = f.read().strip()
            if cur and int(cur) > 0:
                with open(BL_NODE, "w", encoding="ascii") as f:
                    f.write(f"{cur}\n")
        except (OSError, ValueError):
            pass
    print(f"sm7125-brightness-cap: als_enabled={als_enabled} -> max_brightness_cap={target}", flush=True)
    return target


def query_als_enabled():
    try:
        res = subprocess.run(
            [
                "dbus-send",
                "--system",
                "--print-reply",
                "--dest=com.nokia.mce",
                "/com/nokia/mce/request",
                "com.nokia.mce.request.get_config",
                f"string:{ALS_KEY}",
            ],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if res.returncode != 0:
        return None
    return parse_als_bool(res.stdout)


class ConfigChangeParser:
    """Incremental line parser for dbus-monitor config_change_ind output."""

    def __init__(self):
        self._awaiting_value = False

    def feed(self, line):
        if "member=config_change_ind" in line:
            self._awaiting_value = False
            return None
        if f'"{ALS_KEY}"' in line:
            self._awaiting_value = True
            return None
        if self._awaiting_value:
            val = parse_als_bool(line)
            if val is not None:
                self._awaiting_value = False
                return val
            if line.startswith(("signal ", "method ", "error ")):
                self._awaiting_value = False
        return None


def iter_config_changes(stream):
    parser = ConfigChangeParser()
    for line in stream:
        val = parser.feed(line)
        if val is not None:
            yield val


def main():
    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)
    if not os.path.exists(CAP_NODE):
        return 0

    last_state = None
    while _running:
        # Start monitor before initial query so no transition is missed during startup.
        try:
            proc = subprocess.Popen(
                [
                    "dbus-monitor",
                    "--system",
                    "type='signal',interface='com.nokia.mce.signal',member='config_change_ind'",
                ],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
            )
        except OSError as exc:
            print(f"sm7125-brightness-cap: dbus-monitor failed: {exc}", file=sys.stderr, flush=True)
            time.sleep(2)
            continue

        parser = ConfigChangeParser()
        try:
            assert proc.stdout is not None
            while _running:
                if last_state is None:
                    initial = query_als_enabled()
                    if initial is not None:
                        last_state = apply_cap(initial, last_state)
                timeout = 2.0 if last_state is None else None
                readable, _, _ = select.select([proc.stdout], [], [], timeout)
                if not readable:
                    continue
                line = proc.stdout.readline()
                if not line:
                    break
                val = parser.feed(line)
                if val is not None:
                    last_state = apply_cap(val, last_state)
        finally:
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()
        if _running:
            time.sleep(2)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
