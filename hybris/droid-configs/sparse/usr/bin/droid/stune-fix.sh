#!/bin/sh
# Create minimal /dev/stune cgroup stubs expected by Android 11 vendor HALs
# when booted under Sailfish OS systemd (adapted from SailfishOS-miatoll).

mkdir -p /dev/stune/background /dev/stune/foreground /dev/stune/nnapi-hal /dev/stune/top-app /dev/stune/rt
for grp in "" background foreground nnapi-hal top-app rt; do
    dir="/dev/stune${grp:+/$grp}"
    for f in cgroup.clone_children cgroup.procs notify_on_release schedtune.boost schedtune.prefer_high_cap schedtune.prefer_idle tasks; do
        [ -e "$dir/$f" ] || touch "$dir/$f" 2>/dev/null || true
    done
done
[ -e /dev/stune/cgroup.sane_behavior ] || touch /dev/stune/cgroup.sane_behavior 2>/dev/null || true
chmod 664 /dev/stune/tasks /dev/stune/*/tasks 2>/dev/null || true
