#!/system/bin/sh
#
# RTC Write & Tick Verification Test Script
#
# Purpose:
#   1. Check RAM size. It shall be 7G ~ 8G
#   2. Check RAM speed. It shall be 6.4GHz (6,400,000,000)
#
# Author:
#   Mike
#

SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"


run_ddr_capacity_check() {
    local mem_kb
    local min_kb max_kb

    # Expect 7~8 GiB
    min_kb=$((7 * 1024 * 1024))
    max_kb=$((8 * 1024 * 1024))

    mem_kb="$(awk '/MemTotal/ {print $2}' /proc/meminfo 2>/dev/null)"

    if [ -z "$mem_kb" ]; then
        log "[run_ddr_capacity_check] failed to read MemTotal from /proc/meminfo"
        add_report "run_ddr_capacity_check" "FAIL" \
            "Cannot read MemTotal from /proc/meminfo."
        return 1
    fi

    if [ "$mem_kb" -ge "$min_kb" ] && [ "$mem_kb" -le "$max_kb" ]; then
        log "[run_ddr_capacity_check] DDR capacity OK: ${mem_kb} kB"
        add_report "run_ddr_capacity_check" "PASS" \
            "DDR capacity within expected range (7~8 GiB): ${mem_kb} kB."
        return 0
    else
        log "[run_ddr_capacity_check] DDR capacity out of range: ${mem_kb} kB"
        add_report "run_ddr_capacity_check" "FAIL" \
            "DDR capacity out of range. Expect 7~8 GiB, actual ${mem_kb} kB."
        return 1
    fi
}
run_ddr_speed_check() {
    local freq_hz
    local expected_hz
    local freq_path="/sys/class/devfreq/mtk-dvfsrc-devfreq/max_freq"

    expected_hz=6400000000

    # 1. node exist?
    if [ ! -e "$freq_path" ]; then
        log "[run_ddr_speed_check] max_freq node not exist: $freq_path"
        add_report "run_ddr_speed_check" "FAIL" "DDR max frequency node not found."
        return 1
    fi

    # 2. node readable?
    if [ ! -r "$freq_path" ]; then
        log "[run_ddr_speed_check] max_freq node not readable: $freq_path"
        add_report "run_ddr_speed_check" "FAIL" "DDR max frequency node not readable."
        return 1
    fi

    freq_hz="$(cat "$freq_path" 2>/dev/null | tr -d '\n')"

    if [ -z "$freq_hz" ]; then
        log "[run_ddr_speed_check] failed to read max_freq"
        add_report "run_ddr_speed_check" "FAIL" "Failed to read DDR max frequency."
        return 1
    fi

    if [ "$freq_hz" = "$expected_hz" ]; then
        log "[run_ddr_speed_check] DDR max frequency match: ${freq_hz} Hz"
        add_report "run_ddr_speed_check" "PASS" "DDR max frequency matches expected 6.4 GHz."
        return 0
    else
        log "[run_ddr_speed_check] DDR max frequency mismatch: ${freq_hz} Hz"
        add_report "run_ddr_speed_check" "FAIL" "DDR max frequency mismatch. Expect 6.4 GHz, actual ${freq_hz} Hz."
        return 1
    fi
}

run_ddr_memtester() {
    local FN="run_ddr_memtester"

    # Check the script execution status, referencing: https://linux.die.net/man/8/memtester
    /data/local/tmp/memtester 100M $MEMTESTER_LOOPS 2>/dev/null
    ret=$?

    if [ $ret -ne 0 ]; then
        log "[$FN] memtester failed (ret=$ret)"
        add_report "$FN" "FAIL" "memtester failed (ret=$ret)."
        return 1
    fi

    log "[$FN] memtester passed"
    add_report "$FN" "PASS" "memtester basic DDR read/write test passed."
    return 0
}

run_ddr_stressapptest() {
    local FN="run_ddr_stressapptest"
    /data/local/tmp/stressapptest -s $STRESSTEST_SECONDS -M 2048 2>/dev/null
    ret=$?

    if [ $ret -ne 0 ]; then
        log "[$FN] stressapptest failed (ret=$ret)"
        add_report "$FN" "FAIL" "stressapptest DDR stress test failed (ret=$ret)."
        return 1
    fi

    log "[$FN] stressapptest passed"
    add_report "$FN" "PASS" "stressapptest DDR stress test passed."
    return 0
}

# Main
main() {
    run_ddr_capacity_check || return 1
    run_ddr_speed_check || return 1
    run_ddr_memtester || return 1
    run_ddr_stressapptest || return 1
    return 0
}

### Execute
main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0