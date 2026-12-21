#!/system/bin/sh
#
# Button Test Script
#
# Purpose:
#   Validate physical button input using the getevent command.
#   The script listens for EV_KEY events within a timeout window.
#
# Author:
#   Ting
#
# Maintainer:
#   Ting
#
# Notes:
#   - Framework integration assistance by Fred
#

##############################################
# Load Common Utilities
##############################################
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"


##############################################
# Load Configuration
##############################################
EVENT_LIST="$BUTTON_EVENTS"


##############################################
# Single Button Test
##############################################
run_Button_test() {
    local dev_node="$1"

    if [ -z "$dev_node" ]; then
        log "[x] Button_test: device node is empty."
        add_report "Button_test($dev_node)" "FAIL" "EMPTY_DEVICE"
        return 1
    fi

    # Default timeout if not defined
    BUTTON_TIMEOUT=${BUTTON_TIMEOUT:-15}

    echo -e "\033[93m===============================================\033[0m"
    echo -e "\033[97m   🔵  🔵  🔵   Button Test Started   🔵  🔵  🔵 \033[0m"
    echo -e "\033[96m    👉  Please press the physical button (${BUTTON_TIMEOUT}s timeout)\033[0m"
    echo -e "\033[93m===============================================\033[0m"

    START=$(date +%s)
    clear_dmesg_buffer

    local test_name="Button_test($dev_node)"
    local output_file="/data/local/tmp/button_tmp_$$.txt"

    rm -f "$output_file"


    # -----------------------------------------------------
    # Core logic:
    #   Run getevent in background and return once EV_KEY
    #   is detected within the timeout window.
    # -----------------------------------------------------
    getevent -lt "$dev_node" >"$output_file" 2>&1 &
    GETEVENT_PID=$!

    pressed=0
    for i in $(seq 1 "$BUTTON_TIMEOUT"); do
        sleep 1

        # Check whether any EV_KEY event appears
        if grep -q "EV_KEY" "$output_file"; then
            pressed=1
            kill "$GETEVENT_PID" 2>/dev/null
            break
        fi
    done


    # Timeout: no key pressed
    if [ "$pressed" -eq 0 ]; then
        kill "$GETEVENT_PID" 2>/dev/null
        END=$(date +%s)

        log "[x] $test_name failed: timeout (${BUTTON_TIMEOUT}s)"
        add_report "$test_name" "FAIL" \
                   "No key event detected within ${BUTTON_TIMEOUT}s (manual press required)"

        rm -f "$output_file"
        return 1
    fi


    END=$(date +%s)
    log "[v] $test_name passed in $(($END - $START)) seconds."
    add_report "$test_name" "PASS" "Key event detected"

    rm -f "$output_file"
    return 0
}


##############################################
# Main Entry Point
##############################################
main() {
    local overall_status=0

    # Test each event node sequentially
    for dev in $EVENT_LIST; do
        # --- Added: skip specific node logic ---
        if [ "$dev" = "/dev/input/event1" ]; then
            log "[i] Skipping Button_test for $dev (User requested)"
            continue
        fi
        # ----------------------------    
        run_Button_test "$dev" || overall_status=1
    done

    if [ "$overall_status" -eq 0 ]; then
        log "[v] ******* Button Overall: [PASS] *******"
        # add_report "Button" "PASS" ""
    else
        log "[x] !!!!!! Button Overall: [FAIL] !!!!!!"
        # add_report "Button" "FAIL" ""
    fi

    return "$overall_status"
}


# Execute
main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0
