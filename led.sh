#!/system/bin/sh
#
# LED Test Script
#
# Purpose:
#   Validate kernel LED control via sysfs by toggling LEDs.
#
# Author:
#   Thomas
#
# Maintainer:
#   Thomas
#

##############################################
# Load Common Utilities
##############################################
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"

LED_RED_NODE="${LED_RED_NODE:-"/sys/class/leds/red/brightness"}"
LED_WHITE_NODE="${LED_WHITE_NODE:-"/sys/class/leds/white/brightness"}"
LED_BRIGHTNESS="${LED_BRIGHTNESS:-100}"
LED_CYCLE_COUNT="${LED_CYCLE_COUNT:-3}"

# LED Test Function
run_Test_LED() {
    local test_name="LED_test"
    clear_dmesg_buffer

    for i in $(seq 1 "$LED_CYCLE_COUNT"); do
        echo "$LED_BRIGHTNESS" > "$LED_RED_NODE" 2>/dev/null || {
            add_report "$test_name" "FAIL" "RED_WRITE_FAIL"
            return 1
        }
        sleep 1
        echo 10 > "$LED_RED_NODE" 2>/dev/null || return 1
        sleep 1

        echo "$LED_BRIGHTNESS" > "$LED_WHITE_NODE" 2>/dev/null || {
            add_report "$test_name" "FAIL" "WHITE_WRITE_FAIL"
            return 1
        }
        sleep 1
        echo 10 > "$LED_WHITE_NODE" 2>/dev/null || return 1
        sleep 1
    done

    return 0
}


##############################################
# LED Test Wrapper
##############################################
LED_Test() {
    local TIMEOUT_SEC=10  # timeout in seconds
    clear_dmesg_buffer

    run_Test_LED
    ret=$?

    capture_dmesg_to_log LED_Test

    if [ $ret -ne 0 ]; then
        log "[x] LED_Test FAIL (sysfs write failed)"
        add_report "LED_test" "FAIL" "sysfs_write_failed"
        return 1
    fi

    # LED verification by user
    #while true; do
    #    echo -n "Confirm LED test? (y=PASS / n=FAIL): "
    #    #read -n 1 ans < /dev/tty
    #    # use -t option to add a timeout
    #    if ! read -t "$TIMEOUT_SEC" -n 1 ans < /dev/tty; then
    #        echo
    #        log "[x] LED Test Timeout - User did not respond"
    #        add_report "LED_test" "FAIL" "Manual confirmation timeout"
    #        return 1
    #    fi
    #    echo
    #    case "$ans" in
    #        y|Y)
    #            log "[v] LED confirmed by user"
    #            add_report "LED_test" "PASS" "Manual confirmation"
    #            return 0
    #            ;;
    #        n|N)
    #            log "[x] LED rejected by user"
    #            add_report "LED_test" "FAIL" "Manual confirmation"
    #            return 1
    #            ;;
    #        *)
    #            echo "Only y or n accepted"
    #            ;;
    #    esac
    #done
}


##############################################
# LED Test Entry Point
##############################################
run_LED_test() {
    log "=== Running LED Test ==="
    LED_Test
    ret=$?

    if [ $ret -eq 0 ]; then
        log "[v] ******* LED Overall: [PASS] *******"
        add_report "LED_test" "PASS" "Auto confirmation"
    else
        log "[x] !!!!!! LED Overall: [FAIL] !!!!!!"
        add_report "LED_test" "FAIL" "Auto confirmation"
    fi

    return $ret
}


# Execute test
run_LED_test
ret=$?
echo "__EXIT_CODE__:$ret"
return $ret
