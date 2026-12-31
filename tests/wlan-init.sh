#!/bin/sh
# Run with sh tests/wlan-init.sh. All sysfs, uptime and driver I/O is simulated.
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
script=$(dirname "$0")/../sparse/usr/bin/droid/sm7125-wlan-init.sh
sed 's|/sys/|./sys/|g; s|/proc/|./proc/|g; s|/dev/wlan|./dev/wlan|g' \
    "$script" > "$work/init.sh"
cd "$work"

# Run the unprivileged fixtures with the same shell as the test. Advance a
# virtual clock so delayed hardware, driver timeouts and retries are cheap.
run_case() (
    scenario=$1
    mkdir "$scenario"
    cd "$scenario"
    modem=sys/bus/msm_subsys/devices/subsys3
    other=sys/bus/msm_subsys/devices/subsys0
    mkdir -p proc dev sys/class/net "$modem" "$other"
    echo adsp > "$other/name"
    echo ONLINE > "$other/state"
    echo modem > "$modem/name"
    echo ONLINE > "$modem/state"
    ln -s /dev/null dev/wlan
    case "$scenario" in
        ready) mkdir sys/class/net/wlan0 ;;
        offline|late|independent) echo OFFLINE > "$modem/state" ;;
        wrong-node) rm dev/wlan; echo untouched > dev/wlan ;;
        missing) rm dev/wlan ;;
    esac
    ticks=0
    writes=0
    echo 0.41 0 > proc/uptime
    sleep() {
        ticks=$((ticks + $1))
        [ "$ticks" -le 85 ] || exit 99
        echo "$ticks.41 0" > proc/uptime
        case "$scenario:$ticks" in
            late:59) echo ONLINE > "$modem/state" ;;
            independent:2|late:82|retry:7|delayed:8) mkdir sys/class/net/wlan0 ;;
        esac
    }
    printf() {
        [ "$1" = 'ON\n' ] || exit 98
        writes=$((writes + 1))
        echo "$ticks" >> writes.log
        case "$scenario:$writes" in
            retry:1|failed:*) return 1 ;;
            late:1) sleep 20 ;;
        esac
        command printf "$@"
    }
    . ../init.sh
)

check_case() {
    result=0
    run_case "$1" 2> "$1.err" || result=$?
    count=0
    if [ -e "$1/writes.log" ]; then
        count=$(grep -c '^' "$1/writes.log")
    fi
    if [ "$result" != "$2" ] || [ "$count" != "$3" ] ||
            { [ -n "$4" ] && ! grep -Fq "$4" "$1.err"; }; then
        echo "FAIL $1 (exit $result, writes $count)" >&2
        cat "$1.err" >&2
        exit 1
    fi
    echo "PASS $1"
}

check_case ready       0 0 ""
check_case independent 0 0 ""
check_case late        0 1 ""
check_case retry       0 2 "failed to write ON"
check_case delayed     0 2 ""
check_case absent      1 3 "did not register wlan0"
check_case failed      1 3 "failed to write ON"
check_case offline     1 0 "modem is not online"
check_case missing     1 0 "character device"
check_case wrong-node  1 0 "character device"
[ ! -e missing/dev/wlan ] && [ "$(cat wrong-node/dev/wlan)" = untouched ]
