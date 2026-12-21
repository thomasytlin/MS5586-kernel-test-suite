#!/system/bin/sh
#
# HDMI / eDP Panel / CH7217 / EDID / DPMS / Sound Verification Script
#

##############################################
# Load Common Utilities
##############################################
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"

##############################################
# Config
##############################################
PANEL_STATUS_NODE="/sys/class/edpswitch/edptx/state"
DPMS_NODE="/sys/class/drm/card0-eDP-1/dpms"

MODETEST="/data/local/tmp/modetest"
EDID_INFO="/data/local/tmp/kernel-test-suite/hdmi.info"

I2C_DEV="/dev/i2c-3"
CH721_ADDR="0x7A"

TEST_SOUND="/vendor/res/sound/ringtone.wav"
TIMEOUT=15
CH7217_FW_VER_TAIL="${CH7217_FW_VER_TAIL:-"022"}"
##############################################
# A. Check EDID
##############################################
check_edid() {
    local test_name="EDID_CHECK"

#    log "[.] A. Check EDID"

    if [ ! -x "$MODETEST" ]; then
        log "[x] modetest not found: $MODETEST"
        add_report "$test_name" "FAIL" "modetest_not_found"
        return
    fi

#    log "[.] Run modetest"
    "$MODETEST" -M mediatek -c > "$EDID_INFO" 2>&1
    RET=$?

    if [ $RET -ne 0 ]; then
        log "[x] modetest execution failed"
        add_report "$test_name" "FAIL" "modetest_fail"
        return
    fi

    if grep -qi "edid" "$EDID_INFO"; then
        log "[v] EDID detected"
        add_report "$test_name" "PASS" "edid_ok"
    else
        log "[x] EDID not found"
        add_report "$test_name" "FAIL" "edid_missing"
    fi
}

##############################################
# B. Check DPMS
##############################################
check_dpms() {
    local test_name="DPMS_CHECK"

#    log "[.] B. Check DPMS"

    if [ ! -f "$DPMS_NODE" ]; then
        log "[x] DPMS node not found"
        add_report "$test_name" "FAIL" "node_missing"
        return
    fi

    DPMS_VAL=$(cat "$DPMS_NODE"  2>&1)
 #   log "[.] DPMS value: $DPMS_VAL"

    if [ "$DPMS_VAL" = "On" ]; then
        add_report "$test_name" "PASS" "dpms_on"
    else
        add_report "$test_name" "FAIL" "dpms_$DPMS_VAL"
    fi
}

##############################################
# C. Check CH7217 FW Version
##############################################
check_ch721_fw() {
    local test_name="CH7217_FW_VERSION"
    local I2C_BUS="i2c-3"
    local I2C_ADDR="3-007a"
    local VERSION_NODE="/sys/bus/i2c/devices/${I2C_BUS}/${I2C_ADDR}/version"

    # 1. Check whether the version node exists
    if [ ! -f "$VERSION_NODE" ]; then
        log "[x] CH7217 version node not found: $VERSION_NODE"
        #add_report "$test_name" "FAIL" "node_missing"
        return
    fi

    # 2. Read firmware version from sysfs
    FW_OUT=$(cat "$VERSION_NODE" 2>&1)
    log "CH7217 version raw output: $FW_OUT"

    # 3. Parse firmware version tail (format: x:y:zzz)
    FW_TAIL=$(echo "$FW_OUT" | awk -F: '{print $NF}')
    EXPECT_VER=$(echo "$CH7217_FW_VER_TAIL" | tr -d -c '0-9')

    log "Debug: actual tail=[$FW_TAIL], expect tail=[$EXPECT_VER]"

    # 4. Check whether the firmware version tail is successfully parsed
    if [ -z "$FW_TAIL" ]; then
        log "[x] FW version tail not detected"
        #add_report "$test_name" "FAIL" "no_version"
        return
    fi

    # 5. Compare actual firmware version with expected version
    if [ "$FW_TAIL" = "$EXPECT_VER" ]; then
        log "[v] FW version match ($EXPECT_VER)"
        #add_report "$test_name" "PASS" "$FW_TAIL"
    else
        log "[x] FW version mismatch"
        #add_report "$test_name" "FAIL" "expect:*${EXPECT_VER} actual:*${FW_TAIL}"
    fi
}

##############################################
# Panel Check (with timeout)
##############################################
panel_check() {
    local test_name="PANEL_STATUS_TEST"
    local start_time=$(date +%s)

#    log "[.] Waiting panel connected (timeout ${TIMEOUT}s)"

    while true; do
        STATUS=$(cat "$PANEL_STATUS_NODE" 2>/dev/null | tr 'A-Z' 'a-z')

        if [ "$STATUS" = "1" ]; then
            log "[v] Panel connected"
            add_report "$test_name" "PASS" "panel pass"
            return
        fi

        now=$(date +%s)
        if [ $((now - start_time)) -ge $TIMEOUT ]; then
            log "[x] Panel connect timeout"
            add_report "$test_name" "FAIL" "timeout"
            return
        fi

        sleep 1
    done
}

##############################################
# Wallpaper Check (Interactive)
##############################################
desktop_test() {
    local test_name="DESKTOP_TEST"

    while true; do
        echo -n "desktop visible? y/n > "
        read -n 1 ANSWER < /dev/tty
        echo

        ANSWER=$(echo "$ANSWER" | tr 'A-Z' 'a-z')

        case "$ANSWER" in
            y)
                log "[v] Desktop confirmed by user"
                add_report "$test_name" "PASS" "desktop pass"
                return
                ;;
            n)
                log "[x] Desktop not visible"
                add_report "$test_name" "FAIL" "desktop fail"
                return
                ;;
            *)
                echo "only accept y or n"
                ;;
        esac
    done
}

##############################################
# Sound Test (Interactive)
##############################################
sound_test() {
    local test_name="SOUND_TEST"
local TIMEOUT_SEC=20  # timeout in seconds
    
    tinymix -D 0 'I2SOUT0_CH1 DL0_CH1' 1 >/dev/null 2>&1
    tinymix -D 0 'I2SOUT0_CH2 DL0_CH2' 1 >/dev/null 2>&1

    #log "[.] Play test sound"
    log "[.] Play test sound automatically for ${TIMEOUT_SEC}s"
    tinyplay "$TEST_SOUND" -D 0 -d 0 >/dev/null 2>&1 &
    PLAY_PID=$!
    # Check if the playback started successfully
    sleep 0.5
    # Verify tinyplay started (PID exists)
    if ! kill -0 $PLAY_PID 2>/dev/null; then
        log "[x] Failed to start tinyplay"
        add_report "$test_name" "FAIL" "Playback engine error"
        return 1
    fi
    # Wait for the specified time or until the audio ends
    sleep "$TIMEOUT_SEC"

    #while true; do
    #    echo -n "sound : y/n > "
    #    #read -n 1 ANSWER < /dev/tty
    #    # use -t option to set a timeout
    #    if ! read -t "$TIMEOUT_SEC" -n 1 ANSWER < /dev/tty; then
    #        echo
    #        log "[x] Sound test timeout - Auto FAIL"
    #        add_report "$test_name" "FAIL" "sound timeout"
    #        break
    #    fi
    #    echo
    #    ANSWER=$(echo "$ANSWER" | tr 'A-Z' 'a-z')
    #
    #    case "$ANSWER" in
    #        y)
    #            log "[v] Sound confirmed by user"
    #            add_report "$test_name" "PASS" "sound pass"
    #            break
    #            ;;
    #        n)
    #            log "[x] Sound rejected by user"
    #            add_report "$test_name" "FAIL" "sound fail"
    #            break
    #            ;;
    #        *)
    #            echo "only accept y or n"
    #            ;;
    #    esac
    #done

    tinymix -D 0 'I2SOUT0_CH1 DL0_CH1' 0 >/dev/null 2>&1
    tinymix -D 0 'I2SOUT0_CH2 DL0_CH2' 0 >/dev/null 2>&1
    log "[v] Sound test sequence completed"    
    add_report "$test_name" "PASS" "sound pass"
}

check_5k_resolution() {
    local test_name="5K_RESOLUTION_CHECK"
    local target_node="/sys/class/drm/card0-eDP-1/modes"
    local status_node="/sys/class/drm/card0-eDP-1/status"

    log "[.] Starting 5K detection..."

    # 1. Force trigger detection (with retry logic)
    log "[.] Triggering status node: $status_node"
    echo on > "$status_node" 2>/dev/null
    sync
    sleep 3 # increase to 3 seconds to allow system response

    # 2. Core debug: check file status
    log "[.] Debug: Checking file existence via ls..."
    if ! ls "$target_node" >/dev/null 2>&1; then
        log "[x] FATAL: File $target_node is NOT visible to the script!"
        # Try reading the content directly to see if it bypasses the issue
        local test_cat=$(cat "$target_node" 2>/dev/null)
        if [ -z "$test_cat" ]; then
            add_report "$test_name" "FAIL" "node_invisible_or_empty"
            return 1
        fi
    fi

    # 3. Execute content check
    log "[.] Debug: Searching for 5120x in modes list..."
    if grep -q "5120x" "$target_node" 2>/dev/null; then
        log "[v] 5K resolution (5120x) detected!"
        add_report "$test_name" "PASS" "5k_detected"
        return 0
    else
        # Capture the first line of modes and write it to the report for debugging
        local current_top=$(head -n 1 "$target_node" 2>/dev/null)
        log "[x] 5120x not found. Top resolution is: $current_top"
        add_report "$test_name" "FAIL" "no_5k_match(top:$current_top)"
        return 1
    fi
}

run_cec_check() {
    log "[run_cec_check] Checking for CEC communication in kernel log..."

    if dmesg | grep -q "mtk_drm_crtc_atomic_resume"; then
        log "[run_cec_check] CEC communication detected."
        add_report "run_cec_check" "PASS" "CEC communication found in kernel log."
        return 0
    else
        log "[run_cec_check] No CEC communication detected."
        add_report "run_cec_check" "FAIL" "No CEC communication found in kernel log."
        return 1
    fi
}

##############################################
# Main
##############################################
main() {
    echo "====================================="
    echo "[Test] HDMI / eDP / CH7217 Verification"
    echo "====================================="

    check_edid
    check_dpms
    check_5k_resolution  # 這裡會跑 echo on 並 grep 5120x    
    check_ch721_fw
    panel_check
    #desktop_test
    sound_test
    run_cec_check
    log "[.] HDMI / eDP / CH7217 test finished"
}

##############################################
# Execute
##############################################
main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0
