#!/system/bin/sh
#
# SoC CPU name test
#
# Purpose:
#   1. Read and check SoC CPU name. Node must be existed.
#   2. cat /sys/devices/soc0/soc_id
#   3. match string: MT8371

# Author: Mike

### Load Common Utilities
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"

SOC_ID_PATH="/sys/devices/soc0/soc_id"

### Check SoC ID path
run_cpu_name_path_check() {
    if [ ! -e "$SOC_ID_PATH" ]; then
        log "[.] soc_id node not exist: $SOC_ID_PATH"
        add_report "cpu_name_path" "FAIL" "node not found. $SOC_ID_PATH"
        return 1
    else
        return 0
    fi
}

### Compare soc id
run_cpu_name_compare() {
    local soc_id
    soc_id="$(cat "$SOC_ID_PATH" 2>/dev/null | tr -d '\n')"
    if [ "$soc_id" = "$SOC_CPU_ID" ]; then
        log "[run_cpu_name_compare] soc_id name matched"
        add_report "run_cpu_name_compare" "PASS" "CPU name matches."
        return 0
    else
        log "[run_cpu_name_compare] soc_id name NOT match, $soc_id"
        add_report "run_cpu_name_compare" "FAIL" "CPU name NOT match, $soc_id"
        return 1
    fi
}


### main entry.
main() {
    local overall_status=0

    run_cpu_name_path_check || return "$overall_status"
    run_cpu_name_compare || return "$overall_status"

    return "$overall_status"
}

main "$@"
ret=$?
echo "__EXIT_CODE__:$ret"
return 0
