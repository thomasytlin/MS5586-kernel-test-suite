#!/system/bin/sh
#
# RTC Write & Tick Verification Test Script
#
# Purpose:
#   1. Read original RTC time
#   2. Set system time to target time
#   3. Write system time to RTC (hwclock -w)
#   4. Sleep 1 second
#   5. Re-read RTC (simulate wakeup)
#   6. Verify RTC is ticking (RTC time > set time by >1s)
#
# Author:
#   Annie
#

##############################################
# Load Common Utilities
##############################################
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"

##############################################
# Configuration
##############################################
# Time to set (UTC or local depending on hwclock config)
RTC_NEW_TIME="${RTC_NEW_TIME:-"2025-12-15 15:30:00"}"

# RTC device list
RTC_DEV_LIST="${RTC_DEV_LIST:-"/dev/rtc0"}"

##############################################
# Single RTC Write + Tick Test
##############################################
run_RTC_write_test() {
    local dev_node="$1"
    local test_name="RTC_write_test($dev_node)"

    echo "==============================================="
    echo "   RTC Write & Tick Test Started"
    echo "    Device   : $dev_node"
    echo "    Set Time : $RTC_NEW_TIME"
    echo "==============================================="

    clear_dmesg_buffer

    ##############################################
    # Step 1: Read original RTC time
    ##############################################
    OLD_TIME=$(hwclock -f "$dev_node" -r 2>/dev/null)
    if [ $? -ne 0 ]; then
        log "[x] $test_name FAIL: cannot read original RTC."
        add_report "$test_name" "FAIL" "READ_ORIGINAL_FAIL"
        return 1
    fi

    log "[.] Original RTC time: $OLD_TIME"

    ##############################################
    # Step 2: Set system time
    ##############################################
    date -s "$RTC_NEW_TIME" >/dev/null 2>&1
    if [ $? -ne 0 ]; then
        log "[x] $test_name FAIL: cannot set system time."
        add_report "$test_name" "FAIL" "SET_SYS_TIME_FAIL"
        return 1
    fi

    log "[.] System time set to $RTC_NEW_TIME"

    # Save set time epoch
    SET_EPOCH=$(date -d "$RTC_NEW_TIME" +%s)
    log "[.] Set time epoch: $SET_EPOCH"

    ##############################################
    # Step 3: Write system time to RTC
    ##############################################
    hwclock -f "$dev_node" -w 2>/dev/null
    if [ $? -ne 0 ]; then
        log "[x] $test_name FAIL: cannot write RTC."
        add_report "$test_name" "FAIL" "RTC_WRITE_FAIL"
        return 1
    fi

    log "[.] RTC write done"

    ##############################################
    # Step 4: Sleep 1 second (RTC should tick)
    ##############################################
    sleep 3

    ##############################################
    # Step 5: Read RTC again (simulate wakeup)
    ##############################################
    NEW_TIME=$(hwclock -f "$dev_node" -r 2>/dev/null)
    if [ $? -ne 0 ]; then
        log "[x] $test_name FAIL: cannot re-read RTC."
        add_report "$test_name" "FAIL" "RTC_REREAD_FAIL"
        return 1
    fi

    log "[.] RTC after write: $NEW_TIME"

    ##############################################
    # Step 6: Compare RTC time with set time
    ##############################################
    # Remove timezone (e.g. +0000 / +08:00)
    RTC_SIMPLE=$(echo "$NEW_TIME" | cut -d+ -f1)

    RTC_EPOCH=$(date -d "$RTC_SIMPLE" +%s 2>/dev/null)
    if [ -z "$RTC_EPOCH" ]; then
        log "[x] $test_name FAIL: cannot parse RTC time."
        add_report "$test_name" "FAIL" "RTC_PARSE_FAIL"
        return 1
    fi

    DIFF=$(( RTC_EPOCH - SET_EPOCH ))

    log "[.] RTC time epoch : $RTC_EPOCH"
    log "[.] Time diff      : ${DIFF}s"

    ##############################################
    # Step 7: Pass / Fail decision
    ##############################################
    if [ "$DIFF" -gt 1 ]; then
        log "[v] $test_name PASS: RTC ticking normally (diff > 1s)."
        add_report "$test_name" "PASS" "RTC_TICK_OK(diff=${DIFF}s)"
        return 0
    else
        log "[x] $test_name FAIL: RTC not ticking (diff <= 1s)."
        add_report "$test_name" "FAIL" "RTC_NOT_TICKING(diff=${DIFF}s)"
        return 1
    fi
}

##############################################
# Main
##############################################
main() {
    local overall_status=0

    for dev in $RTC_DEV_LIST; do
        run_RTC_write_test "$dev" || overall_status=1
    done

    if [ "$overall_status" -eq 0 ]; then
        log "[v] ******* RTC Test Overall: [PASS] *******"
    else
        log "[x] !!!!!! RTC Test Overall: [FAIL] !!!!!!"
    fi

    return "$overall_status"
}

##############################################
# Execute
##############################################
main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0
