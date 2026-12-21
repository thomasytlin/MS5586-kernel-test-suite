#!/system/bin/sh
#
# EEPROM test
#
# Purpose:
#   1. Check the EEPROM node existed and driver name.
#   2. Disable write protect pin and perform read/write test.
#   3. Enable write protect pin and perform read/write test.
#
# Author: Mike

### Load Common Utilities
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"


run_eeprom_node_check() {
    local eeprom_node="/sys/bus/i2c/devices/0-0050/eeprom"
    local name_node="/sys/bus/i2c/devices/0-0050/name"
    local driver_name

    # 1. EEPROM node existence
    if [ ! -e "$eeprom_node" ]; then
        log "[run_eeprom_node_check] EEPROM node not found: $eeprom_node"
        add_report "run_eeprom_node_check" "FAIL" "EEPROM node not found: $eeprom_node"
        return 1
    fi

    # 2. Driver name must be at24
    driver_name="$(cat "$name_node" 2>/dev/null | tr -d '\n')"
    if [ "$driver_name" = "at24" ]; then
        log "[run_eeprom_node_check] EEPROM node and driver name matched: at24"
        add_report "run_eeprom_node_check" "PASS" "EEPROM node exists and driver is at24."
        return 0
    else
        log "[run_eeprom_node_check] EEPROM driver mismatch: $driver_name"
        add_report "run_eeprom_node_check" "FAIL" "EEPROM driver mismatch: expect at24, got $driver_name."
        return 1
    fi
}

run_eeprom_write_basic_test() {
    local eeprom_node="/sys/bus/i2c/devices/0-0050/eeprom"

    local img1="/data/local/tmp/eeprom_img1.bin"
    local img2="/data/local/tmp/eeprom_img2.bin"
    local rd="/data/local/tmp/eeprom_read.bin"

    # Disable write protect
    if ! gpioset 0 80=0; then
        log "[$FN] Failed to disable write protect"
        add_report "$FN" "FAIL" "Failed to enable EEPROM write protect."
        return 1
    fi

    # image1 test
    log "[run_eeprom_write_basic_test] Generating random image1 (16 bytes)"
    dd if=/dev/urandom of="$img1" bs=16 count=1 status=none || return 1

    log "[run_eeprom_write_basic_test] Writing image1 to EEPROM"
    dd if="$img1" of="$eeprom_node" bs=1 count=16 conv=fsync status=none || return 1

    log "[run_eeprom_write_basic_test] Reading back EEPROM (round 1)"
    dd if="$eeprom_node" of="$rd" bs=1 count=16 status=none || return 1

    if ! cmp "$img1" "$rd" >/dev/null 2>&1; then
        log "[run_eeprom_write_basic_test] EEPROM compare failed (round 1)"
        add_report "run_eeprom_write_basic_test" "FAIL" "EEPROM read/write compare failed (round 1)."
        return 1
    fi

    # image2 (overwrite test)
    log "[run_eeprom_write_basic_test] Generating random image2 (16 bytes)"
    dd if=/dev/urandom of="$img2" bs=16 count=1 status=none || return 1

    log "[run_eeprom_write_basic_test] Writing image2 to EEPROM"
    dd if="$img2" of="$eeprom_node" bs=1 count=16 conv=fsync status=none || return 1

    log "[run_eeprom_write_basic_test] Reading back EEPROM (round 2)"
    dd if="$eeprom_node" of="$rd" bs=1 count=16 status=none || return 1

    if ! cmp "$img2" "$rd" >/dev/null 2>&1; then
        log "[run_eeprom_write_basic_test] EEPROM compare failed (round 2)"
        add_report "run_eeprom_write_basic_test" "FAIL" "EEPROM read/write compare failed (round 2)."
        return 1
    fi

    log "[run_eeprom_write_basic_test] EEPROM basic read/write test passed"
    add_report "run_eeprom_write_basic_test" "PASS" "EEPROM basic read/write test passed (two random 16-byte patterns)."
    return 0
}


run_eeprom_write_protect_test() {
    local FN="run_eeprom_write_protect_test"

    local eeprom_node="/sys/bus/i2c/devices/0-0050/eeprom"

    local one_img="/data/local/tmp/one.img"
    local zero_img="/data/local/tmp/zero.img"
    local img1="/data/local/tmp/img1"
    local img2="/data/local/tmp/img2"

    # Enable write protect (WP ON)
    log "[$FN] Enabling EEPROM write protect (GPIO-80 = 1)"
    if ! gpioset 0 80=1; then
        log "[$FN] Failed to enable write protect"
        #add_report "$FN" "FAIL" "Failed to enable EEPROM write protect."
        return 1
    fi

    # Prepare one.img (16 bytes of 0xFF)
    log "[$FN] Preparing one.img (16 bytes of 0xFF)"
    printf '\377%.0s' $(seq 1 16) > "$one_img"

    # Prepare zero.img (16 bytes of 0x00)
    log "[$FN] Preparing zero.img (16 bytes of 0x00)"
    dd if=/dev/zero of="$zero_img" bs=16 count=1 status=none

    # Attempt write one.img (should be blocked)
    log "[$FN] Attempting to write one.img with write protect enabled"
    dd if="$one_img" of="$eeprom_node" bs=1 count=16 status=none 2>/dev/null


    # Read back (img1)
    log "[$FN] Reading EEPROM after one.img write attempt"
    if ! dd if="$eeprom_node" of="$img1" bs=1 count=16 status=none; then
        log "[$FN] Failed to read EEPROM (img1)"
        #add_report "$FN" "FAIL" "Failed to read EEPROM after first write attempt."
        return 1
    fi

    # Attempt write zero.img (should also be blocked)
    log "[$FN] Attempting to write zero.img with write protect enabled"
    dd if="$zero_img" of="$eeprom_node" bs=1 count=16 status=none 2>/dev/null


    # Read back again (img2)
    log "[$FN] Reading EEPROM after zero.img write attempt"
    if ! dd if="$eeprom_node" of="$img2" bs=1 count=16 status=none; then
        log "[$FN] Failed to read EEPROM (img2)"
        #add_report "$FN" "FAIL" "Failed to read EEPROM after second write attempt."
        return 1
    fi

    # Compare img1 and img2 (must be identical)
    if ! cmp "$img1" "$img2" >/dev/null 2>&1; then
        log "[$FN] EEPROM content changed while write protect enabled"
        #add_report "$FN" "FAIL" "EEPROM content changed between two write attempts with write protect enabled."
        return 1
    fi

    log "[$FN] EEPROM write protect test passed"
    #add_report "$FN" "PASS" "EEPROM content unchanged across multiple write attempts with write protect enabled."
    return 0
}


### main entry.
main() {
    run_eeprom_node_check || return 1
    run_eeprom_write_basic_test || return 1
	run_eeprom_write_protect_test || return 1
    return 0
}

main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0