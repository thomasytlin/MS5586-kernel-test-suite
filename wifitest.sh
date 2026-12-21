#!/system/bin/sh
#
# WiFi Test Script
#
# Purpose:
#   Perform Wi-Fi bring-up validation including:
#     - PCIe device detection
#     - Network interface availability
#     - MAC address verification
#     - SSID scan functionality
#
# Features:
#   - PCIe bus detection via lspci
#   - Configurable interface / retry count via config file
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
# PCIe Detection
# Verify Wi-Fi PCIe device presence
##############################################
check_wifi_pcie() {
    pci_raw=$(lspci -n 2>/dev/null)

    # Wi-Fi device (e.g. 01:00.0)
    wifi_pci_line=$(echo "$pci_raw" | grep "$WIFI_PCIE_BUS")

    # Root Port (usually 00:00.0)
    root_pci_line=$(echo "$pci_raw" | grep "^00:00.0")

    if [ -z "$wifi_pci_line" ]; then
        log "[x] WiFi PCIe device NOT detected ($WIFI_PCIE_BUS not found)"
        #add_report "WiFi_PCIe" "FAIL" "not_found"
        return 1
    fi

    log "[v] WiFi PCIe detected:"
    log "    WiFi Device: $wifi_pci_line"
    log "    Root Port  : $root_pci_line"

    #add_report "WiFi_PCIe" "PASS" \
    #           "PCIe device detected (WiFi=$wifi_pci_line, Root=$root_pci_line)"

    return 0
}


##############################################
# Interface Check
# Verify Wi-Fi network interface exists
##############################################
check_wlan_exist() {
    if [ ! -d "/sys/class/net/$WIFI_IFACE" ]; then
        log "[x] $WIFI_IFACE not found (WiFi driver not loaded)"
        # add_report "WiFi_driver" "FAIL" "${WIFI_IFACE}_not_found"
        return 1
    fi

    return 0
}


##############################################
# WiFi MAC Address Test
##############################################
run_Test_WiFi_MAC() {
    ip link set "$WIFI_IFACE" up >/dev/null 2>&1
    [ $? -ne 0 ] && return 1

    mac=$(cat /sys/class/net/$WIFI_IFACE/address 2>/dev/null)
    echo "$mac"

    echo "$mac" \
        | grep -E "([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}" >/dev/null 2>&1

    return $?
}


WiFi_MAC() {
    clear_dmesg_buffer

    out=$(run_Test_WiFi_MAC)
    ret=$?

    capture_dmesg_to_log WiFi_MAC

    if [ $ret -ne 0 ]; then
        log "[x] WiFi_MAC FAIL (Invalid MAC)"
        add_report "WiFi_MAC" "FAIL" "invalid_MAC:$out"
        return 1
    fi

    log "[v] WiFi_MAC PASS: $out"
    add_report "WiFi_MAC" "PASS" "$out"
    return 0
}


##############################################
# WiFi Scan Test
##############################################
run_Test_WiFi_scan() {
    ip link set "$WIFI_IFACE" up >/dev/null 2>&1
    [ $? -ne 0 ] && return 1

    iw dev "$WIFI_IFACE" scan 2>/dev/null
    return $?
}


WiFi_scan() {
    clear_dmesg_buffer

    retry=0
    scan_result=""

    # Retry count is defined in config
    while [ $retry -lt "$WIFI_SCAN_RETRY" ]; do
        scan_result=$(run_Test_WiFi_scan)

        if [ -n "$scan_result" ]; then
            break
        fi

        retry=$((retry + 1))
        sleep 1
    done

    capture_dmesg_to_log WiFi_scan

    ssid_list=$(echo "$scan_result" \
                | grep "SSID:" \
                | awk -F "SSID: " '{print $2}' \
                | sed '/^$/d')

    ssid_count=$(printf '%s\n' "$ssid_list" | grep -c '.')

    # Default if not defined in config
    WIFI_SCAN_MIN_COUNT=${WIFI_SCAN_MIN_COUNT:-1}

    if [ "$ssid_count" -lt "$WIFI_SCAN_MIN_COUNT" ]; then
        log "[x] WiFi_scan FAIL (SSID count=$ssid_count, require >=$WIFI_SCAN_MIN_COUNT)"
        add_report "WiFi_scan" "FAIL" "ssid_count=$ssid_count"
        return 1
    fi
	
    first_ssid=$(echo "$ssid_list" | head -n 1)

    log "[v] WiFi_scan PASS: SSID:$first_ssid"
    add_report "WiFi_scan" "PASS" "Scan success (SSID: $first_ssid)"
    return 0
}

##############################################
# WiFi STA Connection Test
##############################################

wpa_get_status_field() {
    # usage: wpa_get_status_field <field>
    # example: wpa_get_status_field "wpa_state"
    wpa_cli -i "$WIFI_IFACE" status 2>/dev/null | awk -F= -v k="$1" '$1==k{print $2; exit}'
}

wifi_sta_prepare_iface() {
    ip link set "$WIFI_IFACE" up >/dev/null 2>&1 || return 1
    return 0
}

wifi_sta_flush_networks_if_needed() {
    if [ "${WIFI_STA_FLUSH_NETWORKS:-0}" -eq 1 ]; then
        # Disable all and remove each network id
        wpa_cli -i "$WIFI_IFACE" disable_network all >/dev/null 2>&1
        wpa_cli -i "$WIFI_IFACE" list_networks 2>/dev/null \
            | awk 'NR>1 {print $1}' \
            | while read -r nid; do
                [ -n "$nid" ] && wpa_cli -i "$WIFI_IFACE" remove_network "$nid" >/dev/null 2>&1
              done
        wpa_cli -i "$WIFI_IFACE" save_config >/dev/null 2>&1
    fi
    return 0
}

wifi_sta_wait_connected() {
    # usage: wifi_sta_wait_connected <expected_ssid> <timeout_sec>
    exp_ssid="$1"
    timeout="$2"

    t=0
    while [ $t -lt "$timeout" ]; do
        state=$(wpa_get_status_field "wpa_state")
        cur_ssid=$(wpa_get_status_field "ssid")

        if [ "$state" = "COMPLETED" ] && [ "$cur_ssid" = "$exp_ssid" ]; then
            return 0
        fi

        sleep 1
        t=$((t + 1))
    done
    return 1
}

wifi_sta_scan_for_ssid() {
    # usage: wifi_sta_scan_for_ssid <expected_ssid> <timeout_sec>
    exp_ssid="$1"
    timeout="$2"

    attempt=0
    while [ $attempt -lt 3 ]; do
        scan_ret=$(wpa_cli -i "$WIFI_IFACE" scan 2>/dev/null)
        echo "$scan_ret" | grep -q '^OK' && break

        sleep 1
        attempt=$((attempt + 1))
    done
    [ $attempt -lt 3 ] || return 1

    t=0
    while [ $t -lt "$timeout" ]; do
        scan_line=$(wpa_cli -i "$WIFI_IFACE" scan_results 2>/dev/null \
            | awk -v s="$exp_ssid" '$0 ~ (s"$") {print; exit}')
        [ -n "$scan_line" ] && return 0

        sleep 1
        t=$((t + 1))
    done
    return 2
}

wifi_sta_set_static_ip() {
    # usage: wifi_sta_set_static_ip <ip> <netmask>
    ipaddr="$1"
    netmask="$2"

    # Ifconfig style (Android often has ifconfig)
    ifconfig "$WIFI_IFACE" "$ipaddr" netmask "$netmask" up >/dev/null 2>&1
    return $?
}

wifi_sta_ping() {
    # usage: wifi_sta_ping <target> <count> <timeout>
    target="$1"
    count="$2"
    timeout="$3"

    ping -I "$WIFI_IFACE" -c "$count" -W "$timeout" "$target" >/dev/null 2>&1
    return $?
}

wifi_sta_fail() {
    # usage: wifi_sta_fail <stage>
    WIFI_STA_FAIL_REASON="$1"
    log "[x] WiFi_STA_${band} FAIL stage=$WIFI_STA_FAIL_REASON"
    return 1
}

run_Test_WiFi_STA_connect_once() {
    # usage: run_Test_WiFi_STA_connect_once <ssid> <psk>
    ssid="$1"
    psk="$2"

    wifi_sta_prepare_iface || { wifi_sta_fail "prepare_iface"; return 1; }
    wifi_sta_flush_networks_if_needed || { wifi_sta_fail "flush_networks"; return 1; }

    nid=$(wpa_cli -i "$WIFI_IFACE" add_network 2>/dev/null | tail -n 1)
    echo "$nid" | grep -E '^[0-9]+$' >/dev/null 2>&1 || { wifi_sta_fail "add_network"; return 1; }

    # Trigger a fresh scan and wait for this SSID to appear.
    wifi_sta_scan_for_ssid "$ssid" "${WIFI_STA_SCAN_TIMEOUT_SEC:-20}"
    scan_ret=$?
    if [ "$scan_ret" -eq 1 ]; then
        wifi_sta_fail "scan_failed"
        return 1
    fi
    if [ "$scan_ret" -eq 2 ]; then
        wifi_sta_fail "ssid_not_found_in_scan_results"
        return 1
    fi

    scan_line=$(wpa_cli -i "$WIFI_IFACE" scan_results 2>/dev/null \
        | awk -v s="$ssid" '$0 ~ (s"$") {print; exit}')
    scan_flags=$(echo "$scan_line" | awk '{print $4}')
    scan_bssid=$(echo "$scan_line" | awk '{print $1}')
    scan_freq=$(echo "$scan_line" | awk '{print $2}')

    # Important: wpa_cli expects quotes for ssid/psk strings
    wpa_cli -i "$WIFI_IFACE" set_network "$nid" ssid "\"$ssid\"" >/dev/null 2>&1 || { wifi_sta_fail "set_ssid"; return 1; }
    wpa_cli -i "$WIFI_IFACE" set_network "$nid" psk  "\"$psk\""  >/dev/null 2>&1 || { wifi_sta_fail "set_psk"; return 1; }

    # --- If SAE is advertised, force WPA3-SAE + PMF required ---
    if echo "$scan_flags" | grep -q "SAE"; then
        wpa_cli -i "$WIFI_IFACE" set_network "$nid" key_mgmt SAE >/dev/null 2>&1 || { wifi_sta_fail "set_sae_key_mgmt"; return 1; }
        wpa_cli -i "$WIFI_IFACE" set_network "$nid" ieee80211w 2 >/dev/null 2>&1 || { wifi_sta_fail "set_sae_pmf"; return 1; }
    fi

    # --- Optional but recommended: pin BSSID for 6G to avoid selection stuck ---
    if [ "$ssid" = "TP-Link_19C2_6G" ] && echo "$scan_bssid" | grep -qiE "^([0-9a-f]{2}:){5}[0-9a-f]{2}$"; then
        wpa_cli -i "$WIFI_IFACE" set_network "$nid" bssid "$scan_bssid" >/dev/null 2>&1 || { wifi_sta_fail "set_bssid"; return 1; }
    fi

    wpa_cli -i "$WIFI_IFACE" enable_network "$nid" >/dev/null 2>&1 || { wifi_sta_fail "enable_network"; return 1; }
    wpa_cli -i "$WIFI_IFACE" select_network "$nid" >/dev/null 2>&1 || { wifi_sta_fail "select_network"; return 1; }

    wifi_sta_wait_connected "$ssid" "${WIFI_STA_CONNECT_TIMEOUT_SEC:-20}" || { wifi_sta_fail "connect_timeout"; return 1; }

    wifi_sta_set_static_ip "${WIFI_STA_STATIC_IP}" "${WIFI_STA_NETMASK:-255.255.255.0}" || { wifi_sta_fail "set_static_ip"; return 1; }
    wifi_sta_ping "${WIFI_STA_PING_TARGET:-192.168.1.1}" "${WIFI_STA_PING_COUNT:-3}" "${WIFI_STA_PING_TIMEOUT:-1}" || { wifi_sta_fail "ping"; return 1; }

    return 0
}


WiFi_STA_connect() {
    # usage: WiFi_STA_connect <band_label> <ssid>
    band="$1"
    ssid="$2"
    WIFI_STA_FAIL_REASON=""

    clear_dmesg_buffer

    # snapshot status before
    before_state=$(wpa_get_status_field "wpa_state")
    before_ssid=$(wpa_get_status_field "ssid")

    run_Test_WiFi_STA_connect_once "$ssid" "${WIFI_STA_PSK}"
    ret=$?

    # snapshot status after
    after_state=$(wpa_get_status_field "wpa_state")
    after_ssid=$(wpa_get_status_field "ssid")
    after_ip=$(ifconfig "$WIFI_IFACE" 2>/dev/null | grep -Eo 'inet (addr:)?([0-9]+\.){3}[0-9]+' | head -n 1)

    capture_dmesg_to_log "WiFi_STA_${band}"

    if [ $ret -ne 0 ]; then
        fail_reason="${WIFI_STA_FAIL_REASON:-unknown}"
        log "[x] WiFi_STA_${band} FAIL stage=$fail_reason (SSID=$ssid, state=$after_state, ssid_now=$after_ssid)"
        add_report "WiFi_STA_${band}" "FAIL" "stage=$fail_reason ssid=$ssid state=$after_state ssid_now=$after_ssid ip=$after_ip"
        return 1
    fi

    log "[v] WiFi_STA_${band} PASS (SSID=$ssid, ip=$after_ip, ping=${WIFI_STA_PING_TARGET})"
    add_report "WiFi_STA_${band}" "PASS" "ssid=$ssid ip=$after_ip ping=${WIFI_STA_PING_TARGET}"
	
    return 0
}

##############################################
# WiFi Regulatory Domain & Supported Channels
##############################################

run_Test_WiFi_phy_info() {
    iw phy phy0 info 2>&1
    return $?
}

WiFi_RegDomain_Channels() {
    clear_dmesg_buffer

    reg_info=$(iw reg get 2>&1);        ret1=$?
    phy_info=$(iw phy phy0 info 2>&1);  ret2=$?
    #ret1=$?
    #ret2=$?

    capture_dmesg_to_log WiFi_RegDomain_Channels

    if [ $ret1 -ne 0 ] || [ -z "$reg_info" ]; then
        log "[x] WiFi_RegDomain_Channels FAIL (iw reg get failed)"
        add_report "WiFi_RegDomain_Channels" "FAIL" "iw reg get failed"
        return 1
    fi

    if [ $ret2 -ne 0 ] || [ -z "$phy_info" ]; then
        log "[x] WiFi_RegDomain_Channels FAIL (iw phy phy0 info failed)"
        add_report "WiFi_RegDomain_Channels" "FAIL" "iw phy phy0 info failed"
        return 1
    fi

    # ---- 1) Parse country code from iw reg get (global) ----
    #country=$(echo "$reg_info" | awk '/^country [A-Z]{2}:/ {gsub(":","",$2); print $2; exit}')
    country=$(echo "$reg_info" | grep "country" | awk '{print $2}' | tr -d ':' | grep -E '^[0-9A-Z]{2}$' | head -n 1)
    # If global format is different, try "global" block parsing
    if [ -z "$country" ]; then
        country=$(echo "$reg_info" | awk '
            /^global/ {in_global=1; next}
            in_global && /^country [A-Z]{2}:/ {gsub(":","",$2); print $2; exit}
        ')
    fi

    if [ -z "$country" ]; then
        log "[x] WiFi_RegDomain_Channels FAIL (cannot parse country code from iw reg get)"
        add_report "WiFi_RegDomain_Channels" "FAIL" "country_code_unknown"
        return 1
    fi

    # ---- 2) Check band/channel support from iw phy phy0 info ----
    has_24g=$(echo "$phy_info" | grep -E "2412|2422|2437|2462")
    has_5g=$(echo "$phy_info" | grep -E "5180|5200|5240|5280|5320")
    has_6g=$(echo "$phy_info" | grep -E "5955|5975|5995|6015|6035|5945|5965")

    # ---- 3) Identify passive scan in 6G (from iw reg get) ----
    passive_6g=$(echo "$reg_info" | grep -E "5925 - 7125" | grep -i "PASSIVE")

    if [ -z "$has_24g" ] || [ -z "$has_5g" ] || [ -z "$has_6g" ]; then
        log "[x] WiFi_RegDomain_Channels FAIL (missing band support)"
        add_report "WiFi_RegDomain_Channels" "FAIL" \
            "country=$country 24G=${has_24g:+yes},5G=${has_5g:+yes},6G=${has_6g:+yes}"
        return 1
    fi

    detail="country=$country; 24G=yes; 5G=yes; 6G=yes"
    [ -n "$passive_6g" ] && detail="$detail; 6G=PASSIVE-SCAN"

    log "[v] WiFi_RegDomain_Channels PASS ($detail)"
    add_report "WiFi_RegDomain_Channels" "PASS" "$detail"

    # dump full info to logs
    echo "$reg_info" >> "$LOG_PATH/WiFi_RegDomain_full.log"
    echo "$phy_info" >> "$LOG_PATH/WiFi_phy_full.log"

    return 0
}

##############################################
# WiFi SoftAP (AP mode) Test - 2.4G/5G/6G
# - Use cmd wifi start-softap
# - OPEN security (no password)
# - Ask user to confirm scan/connect
##############################################

wifi_ap_get_iface() {
    # return first AP interface name
    iw dev 2>/dev/null | awk '
        $1=="Interface"{iface=$2}
        $1=="type" && $2=="AP"{print iface; exit}
    '
}

wifi_ap_stop() {
    # Stop softap and clear neighbor table for AP iface (to avoid false PASS in next run)

    ap_iface=$(wifi_ap_get_iface)

    # Flush neighbors BEFORE stopping (iface may disappear after stop)
    if [ -n "$ap_iface" ]; then
        ip neigh flush dev "$ap_iface" >/dev/null 2>&1
    fi

    cmd wifi stop-softap >/dev/null 2>&1
    sleep 2

    # Flush again (best effort)
    if [ -n "$ap_iface" ]; then
        ip neigh flush dev "$ap_iface" >/dev/null 2>&1
    fi
}


wifi_ap_start_open() {
    # usage: wifi_ap_start_open <band> <ssid>
    # band: 2G / 5G / 6G
    band="$1"
    ssid="$2"

    # Stop any existing softap first (avoid FAIL-BUSY)
    wifi_ap_stop

    if [ "${WIFI_AP_OPEN:-1}" -eq 1 ]; then
        # OPEN AP: cmd wifi start-softap <ssid> open 0 <channel/freq>
        case "$band" in
            "2G")
                cmd wifi start-softap "$ssid" wpa2 "$WIFI_AP_PWD_2G" -b 2 -w 20 >/dev/null 2>&1
                ;;
            "5G")
                cmd wifi start-softap "$ssid" wpa2 "$WIFI_AP_PWD_5G" -b 5 -w 80 >/dev/null 2>&1
                ;;
            "6G")
                # some platforms accept freq for 6G; if not supported, this will fail and you can adjust later
                cmd wifi start-softap "$ssid" wpa3 "$WIFI_AP_PWD_6G" -b 6 -w 160 >/dev/null 2>&1
                ;;
            *)
                return 1
                ;;
        esac
    else
        # (optional) if you later want WPA2/WPA3, add here
        return 1
    fi

    ret=$?
    sleep 3
    return $ret
}

ask_user_yesno_timeout() {
    # usage: ask_user_yesno_timeout "<question>" <timeout_sec>
    q="$1"
    to="$2"

    echo "=============================================="
    echo "$q"
    echo "Input y = PASS, others = FAIL (timeout ${to}s)"
    echo "=============================================="

    # read with timeout (toybox read supports -t on many builds; if not, it will just block)
    ans=""
    read -r -t "$to" ans 2>/dev/null
    [ "$ans" = "y" ] && return 0
    return 1
}

WiFi_AP_test_once() {
    # usage: WiFi_AP_test_once <band> <ssid>
    band="$1"
    ssid="$2"
    local timeout=60       # total wait time in seconds
    local interval=5       # check every 5 seconds
    local max_retries=$((timeout / interval))
    local count=0
    clear_dmesg_buffer

    wifi_ap_start_open "$band" "$ssid"
    ret=$?

    ap_iface=$(wifi_ap_get_iface)

    capture_dmesg_to_log "WiFi_AP_${band}"

    if [ $ret -ne 0 ] || [ -z "$ap_iface" ]; then
        log "[x] WiFi_AP_${band} FAIL (start-softap failed or no AP iface, ssid=$ssid, iface=$ap_iface)"
        add_report "WiFi_AP_${band}" "FAIL" "ssid=$ssid iface=$ap_iface start_ret=$ret"
        wifi_ap_stop
        return 1
    fi

    # START PASS (代表 AP 已起來、介面已存在)
    log "[v] WiFi_AP_${band} START PASS (SSID=$ssid, iface=$ap_iface)"
    #add_report "WiFi_AP_${band}_Start" "PASS" "ssid=$ssid iface=$ap_iface"

    # ---------------------------------------------------------
    # Fallback manual confirm (if auto not detected)
    # ---------------------------------------------------------
    #timeout="${WIFI_AP_USER_TIMEOUT:-30}"
    #q="AUTO detect failed.\nPlease check on phone/laptop:\n  1) Can you see SSID: $ssid ?\n  2) Can you connect to it? (OPEN / no password)\n\nIf OK, input y within ${timeout}s to PASS."
    #echo ""
    #echo "=============================================="
    #echo -e "$q"
    #echo "=============================================="

    #echo -n "Manual result for WiFi_AP_${band} (y=PASS, n=FAIL): "

    #ans=""
    #if read -t "$timeout" -n 1 ans < /dev/tty; then
    #	echo
    #else
    #	echo
    #	ans=""
    #fi

    #ans=$(echo "$ans" | tr 'A-Z' 'a-z')

    #if [ "$ans" = "y" ]; then
    #	log "[v] WiFi_AP_${band} PASS (manual confirmed, ssid=$ssid)"
    #	add_report "WiFi_AP_${band}" "PASS" "manual_ok ssid=$ssid iface=$ap_iface"
    #	wifi_ap_stop
    #	return 0
    #else
    #	log "[x] WiFi_AP_${band} FAIL (no client auto-detected and manual not confirmed, ssid=$ssid)"
    #	add_report "WiFi_AP_${band}" "FAIL" "auto_ng manual_ng ssid=$ssid iface=$ap_iface"
    #	wifi_ap_stop
    #	return 1
    #fi

    for i in $(seq 1 $max_retries); do
        raw=$(dumpsys wifi 2>/dev/null | grep -i "getConnectedClientList().size()" | head -n 1 | awk -F': ' '{print $2}' | tr -d '[:space:]')
        #count=${count:-0}
        case "$raw" in
            ''|*[!0-9]*) count=0 ;; # if empty or non-numeric, set to 0
            *) count=$raw ;;        # otherwise use the parsed number
        esac

        #log "  [check #${i}] current connected client count: $count"

        if [ "$count" -ge 1 ]; then
            log "[v] WiFi_AP_${band} PASS (ssid=$ssid, clients=$count)"
            add_report "WiFi_AP_${band}" "PASS" "ssid=$ssid clients=$count"
            wifi_ap_stop
            return 0
        fi

        sleep $interval
    done

    log "[x] WiFi_AP_${band} FAIL (no client auto-detected and manual not confirmed, ssid=$ssid)"
    add_report "WiFi_AP_${band}" "FAIL" "auto_ng manual_ng ssid=$ssid iface=$ap_iface"

    wifi_ap_stop
    return 1
}



wifi_ap_get_sta_count() {
    # usage: wifi_ap_get_sta_count <ap_iface>
    # Count unique L2 clients via neighbor table (ARP/ND)
    ap_iface="$1"

    # Filter out incomplete/failed entries, count unique lladdr (MAC)
    ip neigh show dev "$ap_iface" 2>/dev/null \
        | awk '
            $0 ~ /lladdr/ && $0 !~ /(FAILED|INCOMPLETE)/ {print $5}
        ' \
        | sort -u \
        | grep -c .
}

wifi_ap_wait_client_connected() {
    # usage: wifi_ap_wait_client_connected <ap_iface> <timeout_sec>
    ap_iface="$1"
    timeout="$2"

    # Make sure neighbor table is clean at start of waiting
    ip neigh flush dev "$ap_iface" >/dev/null 2>&1

    t=0
    while [ $t -lt "$timeout" ]; do
        cnt=$(wifi_ap_get_sta_count "$ap_iface")
        if [ "$cnt" -ge 1 ]; then
            echo "$cnt"
            return 0
        fi
        sleep 1
        t=$((t + 1))
    done

    echo "0"
    return 1
}



##############################################
# WiFi Test Entry Point
##############################################
run_WiFi_test() {
    log "=== Running WiFi Test ==="

    result=0
	
	
	svc wifi enable
	sleep 3
	
    check_wifi_pcie   || result=1
	
    check_wlan_exist  || result=1
    WiFi_MAC          || result=1
    # WiFi_scan         || result=1
	WiFi_RegDomain_Channels || result=1
	
	# SoftAP test (OPEN) - manual confirm scan/connect
    WiFi_AP_test_once "2G" "$WIFI_AP_SSID_2G" || result=1
    WiFi_AP_test_once "5G" "$WIFI_AP_SSID_5G" || result=1
    WiFi_AP_test_once "6G" "$WIFI_AP_SSID_6G" || result=1
	
	WiFi_STA_connect "2G" "$WIFI_STA_SSID_2G" || result=1
    WiFi_STA_connect "5G" "$WIFI_STA_SSID_5G" || result=1
    WiFi_STA_connect "6G" "$WIFI_STA_SSID_6G" || result=1
	
    if [ $result -eq 0 ]; then
        log "[v] ****** WiFi Overall: [PASS] *******"
        # add_report "WiFi" "PASS" ""
    else
        log "[x] !!!!!! WiFi Overall: [FAIL] !!!!!!"
        # add_report "WiFi" "FAIL" ""
    fi
	
	svc wifi disable
	sleep 1
	
    return $result
}


# Execute test
run_WiFi_test
ret=$?
echo "__EXIT_CODE__:$ret"
return 0
