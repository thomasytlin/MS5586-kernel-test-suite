#!/system/bin/sh
#
# INA219 Test Script
#
# Author: Thomas
# Description:
#   Read voltage/current/power from INA219 via hwmon sysfs
#

##############################################
# Load Common Utilities
##############################################
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"

# INA219 configuration (can be overridden in test_config.conf)
INA219_HWMON="${INA219_HWMON:-"/sys/class/hwmon/hwmon1"}"
INA219_VOLTAGE_NODE="${INA219_VOLTAGE_NODE:-"$INA219_HWMON/in0_input"}"
INA219_VOLTAGE1_NODE="${INA219_VOLTAGE1_NODE:-"$INA219_HWMON/in1_input"}"
INA219_CURRENT_NODE="${INA219_CURRENT_NODE:-"$INA219_HWMON/curr1_input"}"
INA219_POWER_NODE="${INA219_POWER_NODE:-"$INA219_HWMON/power1_input"}"
##############################################
# Helper to read sysfs file
##############################################
read_sysfs() {
    local file="$1"

    if [ ! -e "$file" ]; then
        echo "ERR:not_exist:$file"
        return 1
    fi

    if [ ! -r "$file" ]; then
        echo "ERR:not_readable:$file"
        ls -l "$file" 2>/dev/null
        return 2
    fi

    local val
    val=$(cat "$file" 2>/dev/null)
    if [ $? -ne 0 ] || [ -z "$val" ]; then
        echo "ERR:read_fail:$file"
        return 3
    fi

    echo "$val"
    return 0
}

dump_ina219_debug() {
    echo "---- INA219 DEBUG INFO ----"
    echo "HWMON DIR: $INA219_HWMON"

    if [ -d "$INA219_HWMON" ]; then
        ls -l "$INA219_HWMON"
    else
        echo "HWMON dir not found"
    fi

    echo ""
    echo "[Node check]"
    for n in \
        "$INA219_VOLTAGE_NODE" \
        "$INA219_VOLTAGE1_NODE" \
        "$INA219_CURRENT_NODE" \
        "$INA219_POWER_NODE"
    do
        if [ -e "$n" ]; then
            echo "OK: $n ($(ls -l "$n" | awk '{print $1,$3,$4}'))"
        else
            echo "MISSING: $n"
        fi
    done
    echo "--------------------------"
}

##############################################
# INA219 Test Function
##############################################
run_Test_INA219() {
    local test_name="INA219_test"
    clear_dmesg_buffer

    voltage=$(read_sysfs "$INA219_VOLTAGE_NODE")
    status0=$?

    voltage1=$(read_sysfs "$INA219_VOLTAGE1_NODE")
    status1=$?

    current=$(read_sysfs "$INA219_CURRENT_NODE")
    status2=$?

    power=$(read_sysfs "$INA219_POWER_NODE")
    status3=$?

    # Combine outputs
    echo "Voltage=${voltage} mV, Voltage1=${voltage1} mV, Current=${current} mA, Power=${power} uW"

    # Return non-zero if any fail
    if [ $status0 -ne 0 ] || [ $status1 -ne 0 ] || [ $status2 -ne 0 ] || [ $status3 -ne 0 ]; then
        echo "[FAIL] INA219 sysfs read error"
        echo "voltage($status0)=$voltage"
        echo "voltage1($status1)=$voltage1"
        echo "current($status2)=$current"
        echo "power($status3)=$power"

        dump_ina219_debug

        echo ""
        echo "[Recent dmesg]"
        dmesg | tail -n 50

        add_report "$test_name" "FAIL" "sysfs_read_failed"
        return 1
    fi
    add_report "${test_name}_Current_check" "PASS" "Current=${current} mA"
    add_report "INA219_Voltage_check" "PASS" "Voltage=${voltage} mV, Voltage1=${voltage1} mV, Power=${power} uW"
    return 0
}

##############################################
# INA219 Test Wrapper
##############################################
INA219_Test() {
    clear_dmesg_buffer

    output=$(run_Test_INA219 2>&1)
    ret=$?

    capture_dmesg_to_log INA219_Test

    if [ $ret -ne 0 ]; then
        log "[x] INA219_Test FAIL"
        log "$output"
        return 1
    fi

    log "[v] INA219_Test PASS: $output"
    return 0
}

##############################################
# INA219 Test Entry Point
##############################################
run_INA219_test() {
    log "=== Running INA219 Test ==="
    local status=0

    INA219_Test || status=1

    if [ $status -eq 0 ]; then
        log "[v] ******* INA219 Overall: [PASS] *******"
    else
        log "[x] !!!!!! INA219 Overall: [FAIL] !!!!!!"
    fi

    return $status
}

# Execute test
run_INA219_test
ret=$?
echo "__EXIT_CODE__:$ret"
return 0