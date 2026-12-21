#!/system/bin/sh
#
# Boot time test
#
# Purpose:
#   Read boot time from /proc/bootprof and verify it is below threshold.
#
# Logic follows the Android BootTimeActivity:
#   tail -n 2 /proc/bootprof
#   find line containing "OFF"
#   parse the value before ":" as milliseconds
#   convert to seconds and compare with 60 seconds by default
#
# Author: Mike

##############################################
# Load Common Utilities
##############################################
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"


##############################################
# Configuration
##############################################
BOOTPROF_PATH="${BOOTPROF_PATH:-/proc/bootprof}"
BOOT_TIME_LIMIT_SEC="${BOOT_TIME_LIMIT_SEC:-60}"


##############################################
# Helpers
##############################################
dump_bootprof_log() {
    prepare_dirs

    if [ -r "$BOOTPROF_PATH" ]; then
        cat "$BOOTPROF_PATH" > "$LOG_PATH/boottime_bootprof.log" 2>/dev/null
    fi
}

get_bootprof_off_line() {
    tail -n 2 "$BOOTPROF_PATH" 2>/dev/null | grep "OFF" | head -n 1
}

parse_boot_time_ms() {
    local line="$1"

    echo "$line" | awk -F: '{
        value = $1
        gsub(/^[ \t]+|[ \t]+$/, "", value)
        print value
        exit
    }'
}

is_number() {
    echo "$1" | grep -Eq '^[0-9]+([.][0-9]+)?$'
}


##############################################
# Boot Time Test
##############################################
run_boot_time_test() {
    local test_name="BootTime"
    local off_line
    local boot_ms
    local boot_sec

    log "=== Running Boot Time Test ==="
    log "[boottime] bootprof path: $BOOTPROF_PATH"
    log "[boottime] pass limit: ${BOOT_TIME_LIMIT_SEC}s"

    if [ ! -r "$BOOTPROF_PATH" ]; then
        log "[x] $test_name FAIL: bootprof node not found or not readable"
        add_report "$test_name" "FAIL" "BOOTPROF_NOT_READABLE path=$BOOTPROF_PATH"
        return 1
    fi

    dump_bootprof_log

    off_line="$(get_bootprof_off_line)"
    if [ -z "$off_line" ]; then
        log "[x] $test_name FAIL: no OFF marker in last 2 bootprof lines"
        add_report "$test_name" "FAIL" "OFF_MARKER_NOT_FOUND path=$BOOTPROF_PATH"
        return 1
    fi

    log "[boottime] OFF line: $off_line"

    boot_ms="$(parse_boot_time_ms "$off_line")"
    if ! is_number "$boot_ms"; then
        log "[x] $test_name FAIL: cannot parse boot time from OFF line"
        add_report "$test_name" "FAIL" "PARSE_FAIL value=$boot_ms"
        return 1
    fi

    boot_sec="$(awk -v ms="$boot_ms" 'BEGIN { printf "%.3f", ms / 1000 }')"
    log "[boottime] boot time: ${boot_sec}s"

    if awk -v sec="$boot_sec" -v limit="$BOOT_TIME_LIMIT_SEC" 'BEGIN { exit !(sec < limit) }'; then
        log "[v] $test_name PASS: boot time ${boot_sec}s"
        add_report "$test_name" "PASS" "boot_time=${boot_sec}s limit=${BOOT_TIME_LIMIT_SEC}s"
        return 0
    else
        log "[x] $test_name FAIL: boot time ${boot_sec}s exceeds limit"
        add_report "$test_name" "FAIL" "boot_time=${boot_sec}s limit=${BOOT_TIME_LIMIT_SEC}s"
        return 1
    fi
}


##############################################
# Main
##############################################
main() {
    run_boot_time_test
    return $?
}

main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0
