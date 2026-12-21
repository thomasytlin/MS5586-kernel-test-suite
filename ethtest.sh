#!/system/bin/sh
#
# Ethernet Test Script
#
# Purpose:
#   Validate Ethernet functionality including:
#     - MAC address availability
#     - Link status
#     - Speed and duplex mode
#     - Network reachability (ping)
#     - TCP throughput (iperf3)
#
# Features:
#   - Configurable test parameters via external config
#   - Single-stream iperf3 test for realistic 1GbE measurement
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
# Default Ethernet Configuration
# (Used if external config is not provided)
##############################################
IPERF_SERVER="172.16.113.48"
IPERF_TIME=3
IPERF_PASS_THRESHOLD=800    # Mbps threshold


##############################################
# Interface Check
# Verify eth0 network interface exists
##############################################
check_eth0_exist() {
    if [ ! -d "/sys/class/net/eth0" ]; then
        log "[x] eth0 does not exist"
        add_report "Ethernet_driver" "FAIL" "eth0_not_found"
        return 1
    fi

    return 0
}


##############################################
# MAC Address Test
##############################################
run_Test_Eth_MAC() {
    mac=$(cat /sys/class/net/eth0/address 2>/dev/null)
    echo "$mac"

    [ -z "$mac" ] && return 1
    return 0
}


Eth_MAC() {
    clear_dmesg_buffer

    output=$(run_Test_Eth_MAC)
    ret=$?

    capture_dmesg_to_log Eth_MAC

    if [ $ret -ne 0 ]; then
        log "[x] Eth_MAC FAIL"
        #add_report "Eth_MAC" "FAIL" "no_MAC"
        return 1
    fi

    log "[v] Eth_MAC PASS: $output"
    #add_report "Eth_MAC" "PASS" "$output"
    return 0
}


##############################################
# Link Status Test
# Read carrier state from sysfs
##############################################
run_Test_Eth_Link() {
    link=$(cat /sys/class/net/eth0/carrier 2>/dev/null)

    if [ -z "$link" ]; then
        echo "Link Unknown (carrier empty)"
        return 1
    fi

    case "$link" in
        1)
            echo "Link Up"
            return 0
            ;;
        0)
            echo "Link Down"
            return 1
            ;;
        *)
            echo "Link Error ($link)"
            return 1
            ;;
    esac
}


Eth_Link() {
    clear_dmesg_buffer

    output=$(run_Test_Eth_Link)
    ret=$?

    capture_dmesg_to_log Eth_Link

    if [ $ret -ne 0 ]; then
        log "[x] Eth_Link FAIL ($output)"
        #add_report "Eth_Link" "FAIL" "$output"
        return 1
    fi

    log "[v] Eth_Link PASS ($output)"
    #add_report "Eth_Link" "PASS" "$output"
    return 0
}


##############################################
# Speed and Duplex Test
##############################################
run_Test_Eth_SpeedDuplex() {
    speed=$(cat /sys/class/net/eth0/speed 2>/dev/null)
    duplex=$(cat /sys/class/net/eth0/duplex 2>/dev/null)

    echo "Speed=$speed Duplex=$duplex"

    if [ -z "$speed" ] || [ -z "$duplex" ]; then
        return 1
    fi

    if [ "$speed" = "-1" ] || [ "$duplex" = "unknown" ]; then
        return 1
    fi

    return 0
}


Eth_SpeedDuplex() {
    clear_dmesg_buffer

    output=$(run_Test_Eth_SpeedDuplex)
    ret=$?

    capture_dmesg_to_log Eth_SpeedDuplex

    if [ $ret -ne 0 ]; then
        log "[x] Eth_SpeedDuplex FAIL ($output)"
        add_report "Eth_SpeedDuplex" "FAIL" "$output"
        return 1
    fi

    log "[v] Eth_SpeedDuplex PASS ($output)"
    add_report "Eth_SpeedDuplex" "PASS" "$output"
    return 0
}


##############################################
# Throughput Test (iperf3)
##############################################
run_Test_Eth_Throughput() {

    # Force single stream to measure realistic 1GbE throughput
    result=$(iperf3 -c "$IPERF_SERVER" -t "$IPERF_TIME" -P 1 --forceflush 2>&1)

    clean=$(printf "%s\n" "$result" \
            | awk '{gsub(/[^[:print:]\t]/,""); print}')

    # Parse final sender bitrate (Mbits/sec)
    mbits=$(printf "%s\n" "$clean" | awk '
        /sender/ && /Mbits\/sec/ {
            for (i = 1; i <= NF; i++) {
                if ($i == "Mbits/sec") {
                    print $(i - 1)
                }
            }
        }
    ')

    if [ -z "$mbits" ]; then
        echo "0"
        return 1
    fi

    # Round to integer value
    speed=$(printf "%.0f\n" "$mbits")
    echo "$speed"

    return 0
}


Eth_Throughput() {
    clear_dmesg_buffer

    throughput=$(run_Test_Eth_Throughput)
    ret=$?

    capture_dmesg_to_log Eth_Throughput

    if [ $ret -ne 0 ]; then
        log "[x] Eth_Throughput FAIL: no throughput"
        add_report "Eth_Throughput" "FAIL" "no_throughput"
        return 1
    fi

    if [ "$throughput" -ge "$IPERF_PASS_THRESHOLD" ]; then
        log "[v] Eth_Throughput PASS: ${throughput}Mbps"
        add_report "Eth_Throughput" "PASS" \
                   "TCP throughput = ${throughput} Mbps (iperf3, single stream)"
    else
        log "[x] Eth_Throughput FAIL: ${throughput}Mbps (<${IPERF_PASS_THRESHOLD})"
        add_report "Eth_Throughput" "FAIL" \
                   "TCP throughput = ${throughput} Mbps (< ${IPERF_PASS_THRESHOLD} Mbps)"
        return 1
    fi

    return 0
}


##############################################
# Ping Connectivity Test
##############################################
run_Test_Eth_Ping() {
    result=$(ping -c "$PING_COUNT" -W "$PING_TIMEOUT" "$PING_TARGET" 2>&1)
    echo "$result"

    echo "$result" | grep -q "bytes from"
    return $?
}


Eth_Ping() {
    clear_dmesg_buffer

    output=$(run_Test_Eth_Ping)
    ret=$?

    capture_dmesg_to_log Eth_Ping

    if [ $ret -ne 0 ]; then
        log "[x] Eth_Ping FAIL → cannot reach $PING_TARGET"
        #add_report "Eth_Ping" "FAIL" "no_reply_to_${PING_TARGET}"
        return 1
    fi

    log "[v] Eth_Ping PASS → reachable: $PING_TARGET"
    #add_report "Eth_Ping" "PASS" "Ping success (target: $PING_TARGET)"
    return 0
}


##############################################
# Ethernet Test Entry Point
##############################################
run_Eth_test() {
    log "=== Running Ethernet Test ==="
    local status=0

    check_eth0_exist || status=1
    Eth_MAC          || status=1
    Eth_Link         || status=1
    Eth_SpeedDuplex  || status=1
    Eth_Ping         || status=1
    Eth_Throughput   || status=1

    if [ $status -eq 0 ]; then
        log "[v] ******* Ethernet Overall: [PASS] *******"
        # add_report "Ethernet" "PASS" ""
    else
        log "[x] !!!!!! Ethernet Overall: [FAIL] !!!!!!"
        # add_report "Ethernet" "FAIL" ""
    fi

    return $status
}


# Execute test
run_Eth_test
ret=$?
echo "__EXIT_CODE__:$ret"
return 0
