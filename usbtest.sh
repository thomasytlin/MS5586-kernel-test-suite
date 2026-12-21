#!/system/bin/sh
#
# SoC CPU name test
#
# Purpose:
#   1. Confirm all usb devices appears
#   2. Check if one 2.0 or 3.0 usb disk is inserted to port A
#
# Author: Mike

### Load Common Utilities
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"


run_usb_controller_check() {
    local usb_root="/sys/bus/usb/devices"
    local expected=5
    local count
    local usb_list

    # Collect usbX nodes
    usb_list="$(ls -d "$usb_root"/usb* 2>/dev/null | xargs -n1 basename | sort)"
    count="$(echo "$usb_list" | wc -l)"

    if [ "$count" -eq "$expected" ]; then
        log "[run_usb_controller_check] USB controller count correct: $count"
        #add_report "run_usb_controller_check" "PASS" "USB controller count correct ($count)."
        return 0
    else
        log "[run_usb_controller_check] USB controller count mismatch"
        log "[run_usb_controller_check] Expect: $expected, Got: $count"
        log "[run_usb_controller_check] Detected controllers: $usb_list"

        #add_report "run_usb_controller_check" "FAIL" "USB controller count mismatch: expect $expected, got $count. Detected: $usb_list"
        return 1
    fi
}

check_usb_disk_speed() {
    local dev="$1"
    local expect_speed="$2"
    local intf="/sys/bus/usb/devices/$dev:1.0"
    local cls speed

    [ -r "$intf/bInterfaceClass" ] || return 1
    cls="$(cat "$intf/bInterfaceClass" | tr -d '\n')"
    [ "$cls" = "08" ] || return 1

    speed="$(cat "/sys/bus/usb/devices/$dev/speed" | tr -d '\n')"
    [ "$speed" = "$expect_speed" ] || return 1

    return 0
}

run_usb_typea_disk_check() {
    # usb disk 2.0
    if check_usb_disk_speed "3-1" "480"; then
        log "[run_usb_typea_disk_check] USB 2.0 disk detected on 3-1"
        add_report "run_usb_typea_disk_check" "PASS" "USB 2.0 disk detected on Type-A port (3-1, 480 Mb/s)."
        return 0
    fi
    # usb disk 3.0
    if check_usb_disk_speed "4-1" "5000"; then
        log "[run_usb_typea_disk_check] USB 3.0 disk detected on 4-1"
        add_report "run_usb_typea_disk_check" "PASS" "USB 3.0 disk detected on Type-A port (4-1, 5000 Mb/s)."
        return 0
    fi

    log "[run_usb_typea_disk_check] Invalid or no USB disk on Type-A port"
    add_report "run_usb_typea_disk_check" "FAIL" "No valid USB disk detected on Type-A port."
    return 1
}

# --- General detection logic: with 20s timeout mechanism ---
# Parameters: $1: Device ID, $2: Expected speed, $3: Test name, $4: Port description
wait_for_usb_device() {
    local dev="$1"
    local speed="$2"
    local test_name="$3"
    local port_desc="$4"
    local timeout=20
    local elapsed=0

    log "[$test_name] Starting detection for $port_desc ($speed Mb/s)... Timeout: ${timeout}s"

    while [ $elapsed -lt $timeout ]; do
        if check_usb_disk_speed "$dev" "$speed"; then
            log "[$test_name] Device detected successfully: $dev"
            add_report "$test_name" "PASS" "USB disk detected on $port_desc ($speed Mb/s)"
            return 0
        fi
        
        sleep 1
        elapsed=$((elapsed + 1))
    done

    log "[$test_name] Detection timeout: No matching device found"
    add_report "$test_name" "FAIL" "Failed to detect $port_desc ($speed Mb/s) disk within ${timeout}s."
    return 1
}

### main entry.
main() {
    run_usb_controller_check || return 1
    #run_usb_typea_disk_check || return 1
    # Detect USB 2.0 (Path 3-1, Speed 480)
    # Note: If 2.0 and 3.0 share the same physical port, decide sequence based on test requirements
    wait_for_usb_device "3-1" "480" "run_usb2_typea_disk_check" "Type-A Port(2.0)"
    USB2_RET=$?
    # --- Add 2s buffer to allow Kernel time to update device status ---
    sleep 2
    # Detect USB 3.0 (Path 4-1, Speed 5000)
    wait_for_usb_device "4-1" "5000" "run_usb3_typea_disk_check" "Type-A Port(3.0)"
    USB3_RET=$?
    # --- Final assessment ---
    if [ $USB2_RET -ne 0 ]; then
        log "[MAIN] USB 2.0 detection FAILED."
        return 1
    fi
    if [ $USB3_RET -ne 0 ]; then
        log "[MAIN] USB 3.0 detection FAILED."
        return 1
    fi
    log "[MAIN] All USB tests passed successfully."
    return 0
}

main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0