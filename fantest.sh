#!/system/bin/sh
#
# Fan PWM Auto Test Script
#   - RPM convergence + timeout
#   - All parameters loaded from test_config.conf
#
# Author:
#   Jiaxunguo
#
# Maintainer:
#   Jiaxunguo
#
# Notes:
#   - Framework integration assistance by Fred
#

##############################################
# Load Common Utilities & Config
##############################################
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"

##############################################
# PWM Configuration (from test_config.conf)
##############################################
PWM_FAN_NODE="$PWM_NODE"
PWM_FULL="$MAX_DUTY"
PWM_MID="$MID_DUTY"
PWM_OFF="$MIN_DUTY"

##############################################
# FAN RPM Configuration (from test_config.conf)
##############################################
FAN_RPM_NODE="$FAN_RPM_NODE"

CHECK_INTERVAL="$FAN_CHECK_INTERVAL"
TIMEOUT_SEC="$FAN_TIMEOUT_SEC"
STABLE_COUNT_REQUIRED="$FAN_STABLE_COUNT"
POST_SAMPLE_COUNT="$FAN_POST_SAMPLE_COUNT"

RPM_FULL_MIN="$FAN_RPM_FULL_MIN"
RPM_FULL_MAX="$FAN_RPM_FULL_MAX"

RPM_MID_MIN="$FAN_RPM_MID_MIN"
RPM_MID_MAX="$FAN_RPM_MID_MAX"

##############################################
# Execution Mode
##############################################
MODE="$1"

##############################################
# Check Nodes
##############################################
check_nodes() {
    if [ ! -f "$PWM_FAN_NODE" ]; then
        add_report "FAN" "FAIL" "PWM node missing ($PWM_FAN_NODE)"
        exit 1
    fi

    if [ ! -f "$FAN_RPM_NODE" ]; then
        add_report "FAN" "FAIL" "RPM node missing ($FAN_RPM_NODE)"
        exit 1
    fi
}

##############################################
# PWM Duty Helper
##############################################
fan_set_duty() {
    echo 74000 > /sys/class/thermal/thermal_zone0/emul_temp
    echo "$1" > "$PWM_FAN_NODE" || return 1
    log "[•] PWM duty set to $1"
    return 0
}

##############################################
# Wait until RPM stable in range (with timeout)
##############################################
wait_until_rpm_stable() {
    local min="$1"
    local max="$2"

    local stable=0
    local elapsed=0

    while [ "$(echo "$elapsed < $TIMEOUT_SEC" | bc)" -eq 1 ]; do
        rpm=$(cat "$FAN_RPM_NODE" 2>/dev/null)

        if [ "$rpm" -ge "$min" ] && [ "$rpm" -le "$max" ]; then
            stable=$((stable + 1))
            log "[i] RPM=$rpm in range ($stable/$STABLE_COUNT_REQUIRED)"
        else
            stable=0
            log "[i] RPM=$rpm (waiting for target range)"
        fi

        if [ "$stable" -ge "$STABLE_COUNT_REQUIRED" ]; then
            return 0
        fi

        sleep "$CHECK_INTERVAL"
        elapsed=$(echo "$elapsed + $CHECK_INTERVAL" | bc)
    done

    return 1
}

##############################################
# Collect RPM samples (post-stable)
##############################################
collect_rpm_samples() {
    local i=0
    local samples=""

    while [ $i -lt $POST_SAMPLE_COUNT ]; do
        rpm=$(cat "$FAN_RPM_NODE" 2>/dev/null)
        samples="$samples $rpm"
        sleep "$CHECK_INTERVAL"
        i=$((i + 1))
    done

    echo "$samples"
}

##############################################
# Calculate Median
##############################################
calc_median() {
    echo "$@" | tr ' ' '\n' \
        | sort -n \
        | awk '
            { a[NR]=$1 }
            END {
                if (NR==0) exit 1
                if (NR%2) print a[(NR+1)/2]
                else print (a[NR/2]+a[NR/2+1])/2
            }'
}

##############################################
# Verify One PWM Level
##############################################
verify_pwm_level() {
    local duty="$1"
    local min="$2"
    local max="$3"
    local label="$4"

    fan_set_duty "$duty" || return 1

    log "[i] Waiting for RPM to reach target range..."
    if ! wait_until_rpm_stable "$min" "$max"; then
        add_report "$label" "FAIL" \
            "RPM did not reach target range within ${TIMEOUT_SEC}s"
        log "[!] $label FAIL: RPM did not reach target range within ${TIMEOUT_SEC}s"        
        return 1
    fi

    samples=$(collect_rpm_samples)

    log "[i] $label sample RPMs:$(echo "$samples" | sed 's/^/ /')"

    median=$(calc_median $samples)

    log "[i] $label median RPM = $median"


    if [ "$median" -lt "$min" ] || [ "$median" -gt "$max" ]; then
        add_report "$label" "FAIL" "RPM unstable (median=$median)"
        log "[!] $label FAIL: RPM unstable or out of range (median=$median)"        
        return 1
    fi

    #add_report "$label" "PASS" "median=$median"
    return 0
}

##############################################
# AUTO_VERIFY MODE
##############################################
auto_verify_mode() {
    log "=== FAN AUTO VERIFY MODE ==="

    verify_pwm_level "$PWM_FULL" "$RPM_FULL_MIN" "$RPM_FULL_MAX" "FAN_FULL" || exit 0
    CURRENT_FULL=$(cat "$FAN_RPM_NODE")
    #add_report "FAN_FULL" "PASS" "RPM: $CURRENT_FULL"
    verify_pwm_level "$PWM_MID"  "$RPM_MID_MIN"  "$RPM_MID_MAX"  "FAN_MID"  || exit 0
    CURRENT_MID=$(cat "$FAN_RPM_NODE")
    #add_report "FAN_MID" "PASS" "RPM: $CURRENT_MID"
    fan_set_duty "$PWM_OFF"
    add_report "FAN SPEED" "PASS" "Full:$CURRENT_FULL, Mid:$CURRENT_MID"    
    add_report "FAN" "PASS" "RPM convergence verification passed"
}

##############################################
# MANUAL / AUTO (legacy behavior)
##############################################
ask_mode() {
    echo "__REQUIRE_CONFIRM__"
    exit 0
}

auto_mode() {
    printf "Fan test PASS? (y/n): "
    read ans
    [ "$ans" = "y" ] && log "[v] FAN PASS" || log "[x] FAN FAIL"
    exit 0
}

##############################################
# Main Entry
##############################################
check_nodes
auto_verify_mode

case "$MODE" in
    MANUAL_VERIFY)
        ask_mode
		ret=$?
		echo "__EXIT_CODE__:$ret"
		return 0
        ;;
    AUTO|"")
        ret=$?
		echo "__EXIT_CODE__:$ret"
		return 0
        ;;
    *)
        echo "Unknown mode: $MODE"
        exit 1
        ;;
esac
