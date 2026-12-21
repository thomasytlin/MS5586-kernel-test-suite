#!/system/bin/sh
#
# DMESG Error Monitoring Test
#
# Purpose:
#   Check dmesg severity-3 messages against the MTK known-error list.
#
# Features:
#   - Capture severity-3 dmesg messages
#   - Filter known MTK errors
#   - PASS when the filtered output is empty
#
# Author:
#   Fred
#
# Maintainer:
#   Fred
#

##############################################
# Load Common Utilities
##############################################
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"


##############################################
# DMESG Monitoring Configuration
##############################################

KNOWN_ERRORS_FILE="/sdcard/Download/mtk_known_errors.txt"


##############################################
# Helper: Capture unknown severity-3 dmesg messages
##############################################
run_dmesg_capture() {
    # usage: run_dmesg_capture <output_file>
    local out_file="$1"

    dmesg -r | grep '^<3>' | grep -Fvf "$KNOWN_ERRORS_FILE" > "$out_file"
    local ret=$?

    # grep returns 1 when no lines match; that is an empty PASS result.
    [ "$ret" -eq 1 ] && return 0
    [ "$ret" -eq 0 ] && return 1
    return 2
}


##############################################
# Main DMESG Monitor Test
##############################################
run_dmesg_monitor_test() {
    local LOG_FILE="$LOG_PATH/dmesg_check_for_panic"

    prepare_dirs

    log "[dmesgtest] Capturing unknown severity-3 dmesg messages"
    run_dmesg_capture "$LOG_FILE"
    ret=$?

    if [ "$ret" -eq 2 ]; then
        log "[dmesgtest] Failed to capture dmesg (ret=$ret)"
        return 2
    fi

    if [ "$ret" -eq 0 ]; then
        log "[dmesgtest] PASS: No unknown severity-3 dmesg messages"
        return 0
    fi

    log "[dmesgtest] FAIL: Unknown severity-3 dmesg messages found"
    return 1
}


##############################################
# DMESG Test Entry Point
##############################################
run_dmesg_test() {
    log "=== Running DMESG Test ==="

    run_dmesg_monitor_test
    result=$?

    if [ "$result" -eq 0 ]; then
        log "[v] ****** DMESG Overall: [PASS] *******"
        add_report "DMESG" "PASS" "No unknown severity-3 dmesg messages."
    elif [ "$result" -eq 1 ]; then
        log "[x] !!!!!! DMESG Overall: [FAIL] !!!!!!"
        add_report "DMESG" "FAIL" "Unknown severity-3 dmesg messages found."
    else
        log "[x] !!!!!! DMESG Overall: [FAIL] !!!!!!"
        add_report "DMESG" "FAIL" "Failed to capture dmesg (ret=$result)."
    fi

    return $result
}


##############################################
# Main Entry Point
##############################################
main() {
    run_dmesg_test
    return $?
}

main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0