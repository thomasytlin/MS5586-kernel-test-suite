#!/system/bin/sh
#
# DC12V Power Source Detection Test Script
#
# Purpose:
#   Detect whether the external 12V power source is present.
#   Using gpioget to read GPIO value: 1 = Power ON, 0 = Power OFF.

##############################################
# Load Common Utilities
##############################################
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"

##############################################
# Load Configuration
##############################################
# Default: check gpiochip0 line 74
GPIO_CHIP="${GPIO_CHIP:-gpiochip0}"
GPIO_LINE_LIST="${GPIO_LINE_LIST:-"74"}"
PASS_CONDITION="${PASS_CONDITION:-X}"
OVERALL_POWER="$DETECTED"

##############################################
# Single 12V Detection Test
##############################################
run_DC12V_test() {
    local line="$1"
    local test_name="DC12V_test(${GPIO_CHIP}:${line})"

    if [ -z "$line" ]; then
        log "[x] $test_name failed: GPIO line is empty."
        add_report "$test_name" "FAIL" "EMPTY_GPIO_LINE"
        return 1
    fi

    echo -e "\033[93m===============================================\033[0m"
    echo -e "\033[97m      DC12V Detection Started   \033[0m"
    echo -e "\033[96m     GPIO: ${GPIO_CHIP} line ${line}\033[0m"
    echo -e "\033[93m===============================================\033[0m"

    clear_dmesg_buffer

    ##############################################
    # Step 1: Read GPIO value
    ##############################################
    VALUE=$(gpioget "$GPIO_CHIP" "$line" 2> /dev/null)

    if [ $? -ne 0 ]; then
        log "[x] $test_name failed: Unable to read GPIO."
        add_report "$test_name" "FAIL" "GPIO_READ_FAIL"
        return 1
    fi

    log "[.] Read GPIO value = $VALUE"

    ##############################################
    # Step 2: Determine power source & pass condition
    ##############################################
    COND=$(echo "$PASS_CONDITION" | tr 'A-Z' 'a-z')

    if [ "$VALUE" -eq 0 ]; then
        DETECTED="12V"
    else
        DETECTED="POE"
    fi
    OVERALL_POWER="$DETECTED"

    log "[.] Detected power source = $DETECTED"
    log "[.] Pass condition       = $PASS_CONDITION"

    case "$COND" in
        "12v")
            if [ "$VALUE" -eq 0 ]; then
                log "[v] PASS: Expected 12V, detected 12V"
                add_report "$test_name" "PASS" "12V_MATCH"
                return 0
            else
                log "[x] FAIL: Expected 12V, detected POE"
                add_report "$test_name" "FAIL" "EXPECT_12V_BUT_POE"
                return 1
            fi
            ;;
        "poe")
            if [ "$VALUE" -eq 1 ]; then
                log "[v] PASS: Expected POE, detected POE"
                add_report "$test_name" "PASS" "POE_MATCH"
                return 0
            else
                log "[x] FAIL: Expected POE, detected 12V"
                add_report "$test_name" "FAIL" "EXPECT_POE_BUT_12V"
                return 1
            fi
            ;;
        "x")
            log "[v] PASS: Auto mode (X), detected $DETECTED"
            add_report "$test_name" "PASS" "AUTO_DETECT_$DETECTED"
            return 0
            ;;
        *)
            log "[x] FAIL: Unknown pass_condition = $PASS_CONDITION"
            add_report "$test_name" "FAIL" "INVALID_PASS_CONDITION"
            return 1
            ;;
    esac

}

##############################################
# Main Entry Point
##############################################
main() {
    local overall_status=0

    for line in $GPIO_LINE_LIST; do
        run_DC12V_test "$line" || overall_status=1
    done

    if [ "$overall_status" -eq 0 ]; then
        log "[v] ******* ${OVERALL_POWER} Overall: [PASS] *******"
    else
        log "[x] !!!!!! ${OVERALL_POWER} Overall: [FAIL] !!!!!!"
    fi

    return "$overall_status"
}

# Execute
main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0
