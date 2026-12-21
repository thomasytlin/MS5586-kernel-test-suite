#!/system/bin/sh
#
# EMMC test
#
# Purpose:
#   1. Check the EMMC size.
#   2. Perform EMMC read/write test.
#
# Author: Mike

### Load Common Utilities
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"


run_emmc_size_check() {
    local FN="run_emmc_size_check"
    local size_path="/sys/block/mmcblk0/size"

    if [ ! -r "$size_path" ]; then
        log "[$FN] mmcblk0 size node not found"
        add_report "$FN" "FAIL" "mmcblk0 size node not found."
        return 1
    fi

    block_count=$(cat "$size_path")
    total_bytes=$(awk -v c="$block_count" -v s="512" 'BEGIN {print c * s}')
    total_gib=$(awk -v b="$total_bytes" 'BEGIN {printf "%.2f", b / (1024^3)}')

    if awk "BEGIN {exit !($total_gib >= $EMMC_MIN_GIB)}"; then
        log "[$FN] eMMC size OK: ${total_gib} GiB"
        add_report "$FN" "PASS" "eMMC size ${total_gib} GiB (>= ${EMMC_MIN_GIB} GiB)."
        return 0
    else
        log "[$FN] eMMC size too small: ${total_gib} GiB"
        add_report "$FN" "FAIL" "eMMC size ${total_gib} GiB (< ${EMMC_MIN_GIB} GiB)."
        return 1
    fi
}

run_emmc_rw_basic_test() {
    local FN="run_emmc_rw_basic_test"

    local FILE_PATH="/data/local/tmp/stress_test"
    local FILE_COPY_PATH="/data/local/tmp/stress_test_copy"

    log "[$FN] Writing 1GB random data to eMMC test file"

    dd if=/dev/urandom of="$FILE_PATH" bs=1M count=1024 conv=fsync 2>&1
    ret=$?

    if [ $ret -ne 0 ]; then
        log "[$FN] eMMC write test failed (ret=$ret)"
        add_report "$FN" "FAIL" "eMMC write test failed."
        return 1
    fi

    log "[$FN] Copying eMMC test file"
    dd if="$FILE_PATH" of="$FILE_COPY_PATH" conv=fsync >/dev/null 2>&1
    ret=$?

    if [ $ret -ne 0 ]; then
        log "[$FN] eMMC read/copy test failed (ret=$ret)"
        add_report "$FN" "FAIL" "eMMC read/copy test failed."
        return 1
    fi

    log "[$FN] Comparing eMMC test files"
    cmp "$FILE_PATH" "$FILE_COPY_PATH" >/dev/null 2>&1
    ret=$?

    if [ $ret -ne 0 ]; then
        log "[$FN] eMMC data compare failed"
        add_report "$FN" "FAIL" "eMMC read/write data mismatch."
        return 1
    fi

    log "[$FN] eMMC read/write test passed"
    add_report "$FN" "PASS" "eMMC basic read/write test passed."
    return 0
}


### main entry.
main() {
    run_emmc_size_check || return 1
    run_emmc_rw_basic_test || return 1
    return 0
}

main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0