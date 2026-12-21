#!/system/bin/sh
#
# Bluetooth Test Script
#
# Purpose:
#   Kernel-level Bluetooth bring-up and validation script.
#   Focuses on HCI presence, transport type, rfkill state,
#   framework enablement, and MAC address availability.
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
# BT_HCI
# Check whether Bluetooth HCI device (hci0) exists
##############################################
BT_HCI() {
    if [ ! -d /sys/class/bluetooth/hci0 ]; then
        log "[x] Bluetooth HCI device not found (hci0)"
        #add_report "BT_HCI" "FAIL" "hci_device_not_present"
        return 1
    fi

    log "[v] Bluetooth HCI detected: hci0"
    #add_report "BT_HCI" "PASS" "hci_device_present"
    return 0
}


##############################################
# BT_Transport
# Verify Bluetooth transport type (USB / UART)
##############################################
BT_Transport() {
    modalias=$(cat /sys/class/bluetooth/hci0/device/modalias 2>/dev/null)

    if [ -z "$modalias" ]; then
        log "[x] BT_Transport FAIL (modalias missing)"
        #add_report "BT_Transport" "FAIL" "transport_info_missing"
        return 1
    fi

    if echo "$modalias" | grep -q "^usb:"; then
        vidpid=$(echo "$modalias" \
                 | sed -n 's/.*v\([0-9a-fA-F]\+\)p\([0-9a-fA-F]\+\).*/\1:\2/p')

        log "[v] BT_Transport PASS: USB ($vidpid)"
        #add_report "BT_Transport" "PASS" \
        #           "usb_transport_detected (vid:pid=$vidpid)"
        return 0
    fi

    log "[x] BT_Transport FAIL (unexpected transport)"
    #add_report "BT_Transport" "FAIL" "unexpected_transport_type"
    return 1
}


##############################################
# BT_Device_Link
# Check whether hci0 is linked to a physical device
##############################################
BT_Device_Link() {
    link=$(readlink /sys/class/bluetooth/hci0/device 2>/dev/null)

    if [ -z "$link" ]; then
        log "[x] BT_Device_Link FAIL (no device link)"
        #add_report "BT_Device_Link" "FAIL" "no_physical_device_attached"
        return 1
    fi

    port=$(basename "$link")

    log "[v] BT_Device_Link PASS: $link"
    #add_report "BT_Device_Link" "PASS" \
    #           "controller_attached_to_physical_device (port=$port)"
    return 0
}


##############################################
# BT_RFKill
# Check rfkill state (blocked / unblocked)
##############################################
BT_RFKill() {
    state=$(cat /sys/class/bluetooth/hci0/rfkill0/state 2>/dev/null)

    if [ "$state" = "1" ]; then
        log "[v] BT_RFKill PASS (unblocked)"
        add_report "BT_RFKill" "PASS" "radio_unblocked (rfkill=off)"
        return 0
    fi

    log "[x] BT_RFKill FAIL (blocked)"
    add_report "BT_RFKill" "FAIL" "radio_blocked_by_rfkill"
    return 1
}


##############################################
# BT_enable
# Enable Bluetooth via Android framework
##############################################
BT_enable() {
    clear_dmesg_buffer

    /system/bin/cmd bluetooth_manager enable >/dev/null 2>&1
    ret=$?

    capture_dmesg_to_log BT_enable

    if [ $ret -ne 0 ]; then
        log "[x] BT_enable FAIL"
        add_report "BT_enable" "FAIL" "framework_enable_failed"
        return 1
    fi

    log "[v] BT_enable PASS"
    add_report "BT_enable" "PASS" "bluetooth_enabled_by_framework"
    return 0
}

##############################################
# BT_Check_device_present
# Check whether target BT device is connected
# (state=Connected) within BT_CHECK_TIMEOUT seconds
##############################################
BT_Check_device_present() {
    log "[*] BT_Check_device_present: checking '$BT_CHECK_DEVICE_NAME' ($BT_CHECK_DEVICE_MAC)..."

    local timeout=${BT_CHECK_TIMEOUT:-15}
    local interval=${BT_CHECK_INTERVAL:-2}
    local elapsed=0

    while [ $elapsed -lt $timeout ]; do
        connected=$(dumpsys bluetooth_manager 2>/dev/null \
                    | grep -E "mDevice: .* name=.* state=Connected" \
                    | grep -i "$BT_CHECK_DEVICE_MAC")

        if [ -n "$connected" ]; then
            log "[v] BT_Check_device_present PASS: '$BT_CHECK_DEVICE_NAME' connected"
            log "    $connected"
            add_report "BT_Check_device_present" "PASS" \
                "device_connected ($BT_CHECK_DEVICE_MAC)"
            return 0
        fi

        sleep $interval
        elapsed=$((elapsed + interval))
        log "[*] BT_Check_device_present: waiting... (${elapsed}s / ${timeout}s)"
    done

    log "[x] BT_Check_device_present FAIL: '$BT_CHECK_DEVICE_NAME' not connected within ${timeout}s"
    add_report "BT_Check_device_present" "FAIL" \
        "device_not_connected ($BT_CHECK_DEVICE_MAC)"
    return 1
}

##############################################
# BT_Check_device_present
# Check whether target BT device is present
# in bonded list within BT_CHECK_TIMEOUT seconds
##############################################
BT_Check_device_present2() {
    log "[*] BT_Check_device_present: checking '$BT_CHECK_DEVICE_NAME' ($BT_CHECK_DEVICE_MAC)..."

    local timeout=${BT_CHECK_TIMEOUT:-10}
    local interval=${BT_CHECK_INTERVAL:-2}
    local elapsed=0

    while [ $elapsed -lt $timeout ]; do
        connected=$(dumpsys bluetooth_manager 2>/dev/null \
                    | grep -A 10 "Bonded devices:" \
                    | grep -E "\[" \
                    | grep -i "$BT_CHECK_DEVICE_MAC")

        if [ -n "$connected" ]; then
            log "[v] BT_Check_device_present PASS: '$BT_CHECK_DEVICE_NAME' found"
            log "    $connected"
            add_report "BT_Check_device_present" "PASS" \
                "device_present ($BT_CHECK_DEVICE_MAC)"
            return 0
        fi

        sleep $interval
        elapsed=$((elapsed + interval))
        log "[*] BT_Check_device_present: waiting... (${elapsed}s / ${timeout}s)"
    done

    log "[x] BT_Check_device_present FAIL: '$BT_CHECK_DEVICE_NAME' not found within ${timeout}s"
    add_report "BT_Check_device_present" "FAIL" \
        "device_not_found ($BT_CHECK_DEVICE_MAC)"
    return 1
}

##############################################
# BT_Scan
# 啟動 BluetoothActivity 執行藍牙掃描
# 結果由 Activity 寫入 /sdcard/BluetoothActivity_result.txt
# 內容為 "PASS" 或 "Fail"
##############################################
BT_Scan() {
    local result_file="/sdcard/BluetoothActivity_result.txt"
    local timeout=${BT_SCAN_TIMEOUT:-60}
    local interval=${BT_SCAN_INTERVAL:-3}
    local elapsed=0

    log "[*] BT_Scan: launching BluetoothActivity..."

    # 清除上次殘留的結果檔
    rm -f "$result_file"

    # 發送 broadcast 觸發掃描流程
    /system/bin/am broadcast \
        -a com.msi.systest.START_BT_SCAN \
        >/dev/null 2>&1

    # 啟動 BluetoothActivity
    /system/bin/am start \
        -n com.msi.systest/com.msi.systest.BluetoothActivity \
        --es locale ENGLISH \
        --es type BluetoothActivity \
        >/dev/null 2>&1

    # 輪詢等待 Activity 寫出結果檔
    while [ $elapsed -lt $timeout ]; do
        if [ -f "$result_file" ]; then
            result=$(cat "$result_file" | tr -d '[:space:]')

            if [ "$result" = "PASS" ]; then
                log "[v] BT_Scan PASS"
                add_report "BT_Scan" "PASS" "bt_device_found_and_signal_ok"
                return 0
            else
                log "[x] BT_Scan FAIL (result=$result)"
                add_report "BT_Scan" "FAIL" "bt_scan_result_fail"
                return 1
            fi
        fi

        sleep $interval
        elapsed=$((elapsed + interval))
        log "[*] BT_Scan: waiting for result... (${elapsed}s / ${timeout}s)"
    done

    log "[x] BT_Scan FAIL: result file not found within ${timeout}s"
    add_report "BT_Scan" "FAIL" "bt_scan_timeout"
    return 1
}

##############################################
# BT_MAC
# Read Bluetooth MAC address from framework
# (Used as a fallback verification method)
##############################################
#BT_MAC() {
#    clear_dmesg_buffer
#
#    mac=$(/system/bin/dumpsys bluetooth_manager 2>/dev/null \
#            | grep address \
#            | awk '{print $2}' \
#            | head -n 1 \
#            | tr '[:upper:]' '[:lower:]')
#
#    capture_dmesg_to_log BT_MAC
#
#    if [ -z "$mac" ] || [ "$mac" = "null" ]; then
#        log "[x] BT_MAC FAIL (invalid MAC)"
#        add_report "BT_MAC" "FAIL" "mac_address_not_available"
#        return 1
#    fi
#
#    log "[v] BT_MAC PASS: $mac"
#    add_report "BT_MAC" "PASS" "$mac"
#
#    return 0
#}

##############################################
# BT_MAC
# Read Bluetooth MAC address from bluedroid config
# (Modified to read from bt_config.conf)
##############################################
BT_MAC() {
    clear_dmesg_buffer    
    local config_file="/data/misc/bluedroid/bt_config.conf"
    # 1. Check whether the config file exists
    if [ ! -f "$config_file" ]; then
        log "[x] BT_MAC FAIL (Config file missing: $config_file)"
        capture_dmesg_to_log BT_MAC
        add_report "BT_MAC" "FAIL" "config_file_not_found"
        return 1
    fi

    # 2. Extract Address from the config file (convert to lowercase for consistency)
    # Parse the second half of a line like: Address = 00:11:22:33:44:55
    mac=$(cat "$config_file" | grep "Address" | head -n 1 | awk '{print $3}' | tr '[:upper:]' '[:lower:]')
    capture_dmesg_to_log BT_MAC

    if [ -z "$mac" ]; then
        log "[x] BT_MAC FAIL (No address found in config)"
        add_report "BT_MAC" "FAIL" "mac_not_in_config"
        return 1
    fi

    log "[v] BT_MAC PASS: $mac"
    add_report "BT_MAC" "PASS" "$mac"

    return 0
}

##############################################
# Bluetooth Test Entry Point
##############################################
run_BT_test() {
    log "=== Running Bluetooth Test ==="

    # Hard dependency: HCI device must exist
    if ! BT_HCI; then
        log "[x] No HCI device, skip remaining BT tests"

        #add_report "BT_Transport"   "FAIL" "hci_device_not_present"
        #add_report "BT_Device_Link" "FAIL" "hci_device_not_present"
        #add_report "BT_RFKill"      "FAIL" "hci_device_not_present"
        add_report "BT_enable"      "FAIL" "hci_device_not_present"
        add_report "BT_MAC"         "FAIL" "hci_device_not_present"
        #add_report "BT_Scan"   "FAIL" "hci_device_not_present"
        log "[x] !!!!!! Bluetooth Overall: [FAIL] !!!!!!"
        return 1
    fi

    result=0

    BT_Transport   || result=1
    BT_Device_Link || result=1
    # BT_RFKill      || result=1
    BT_enable      || result=1
    #BT_Check_device_present  || result=1   # ← 新增這行
    BT_MAC         || result=1
    #BT_Scan        || result=1
    if [ $result -eq 0 ]; then
        log "[v] ****** Bluetooth Overall: [PASS] *******"
    else
        log "[x] !!!!!! Bluetooth Overall: [FAIL] !!!!!!"
    fi

    return $result
}


# Execute test
run_BT_test
ret=$?
echo "__EXIT_CODE__:$ret"
return 0
