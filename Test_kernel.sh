#!/system/bin/sh
#
# Full Test Suite Runner
#
# Purpose:
#   Execute all enabled test modules defined in item.conf,
#   collect individual results, and generate unified reports
#   (CSV / HTML / XML).
#
# Author:
#   Fred
#
# Maintainer:
#   Fred
#

#########################################
# Load Common Utilities
#########################################
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
source "$SCRIPT_DIR/test_common.sh"

#########################################
# Run Mode
#   no arg  : run all enabled items
#   <name>  : run single item (by Name or Script)
#########################################
TARGET="$1"

MODE="ALL"
if [ "$TARGET" = "REBOOT_ONLY" ]; then
    MODE="REBOOT_ONLY"
    IS_RETEST=1
    TARGET=""
else
    IS_RETEST=0
fi
#########################################
# Load item.conf (test list and settings)
#########################################
ITEM_CONF="$SCRIPT_DIR/item.conf"

if [ ! -f "$ITEM_CONF" ]; then
    log "[x] item.conf not found. Please create it to define test items."
    exit 1
fi


#########################################
# Global Settings
#########################################

# Default value (can be overridden by STOP_ON_FAIL in item.conf)
STOP_ON_FAIL=0


log "===================================="
log "       Running Full Test Suite      "
log "===================================="
#########################################
# Report file selection (Phase1 / Phase2)
#########################################
REPORT_DIR="$REPORT_PATH"
mkdir -p "$REPORT_DIR"

if [ "$IS_RETEST" = "1" ]; then
    export CSV_REPORT="$REPORT_DIR/report_retest.csv"
    export HTML_REPORT="$REPORT_DIR/report_retest.html"
    export XML_REPORT="$REPORT_DIR/report_retest.xml"
else
    export CSV_REPORT="$REPORT_DIR/report.csv"
    export HTML_REPORT="$REPORT_DIR/report.html"
    export XML_REPORT="$REPORT_DIR/report.xml"
fi


#########################################
# Initialize Report Engines
# - run_all  : generate fresh report
# - single   : update existing report only
#########################################
if [ -z "$TARGET" ] && [ "$IS_RETEST" != "1" ]; then
    init_html_report
    init_xml_report
fi


#########################################
# Helper: Run Single Test Module
#########################################
run_module() {
    local name="$1"
    local script="$2"
    local verify_mode="$3"

    log ""
    log "--- Running $name ---"

    chmod 755 "$script"

    local tmp_out="/data/local/tmp/module_out_$$.log"
    rm -f "$tmp_out"

    # Execute test module with optional verify_mode argument
    "$script" "$verify_mode" \
        | tee "$tmp_out" >/dev/tty

    # Extract exit code from script output
    local ret
    ret=$(grep "__EXIT_CODE__" "$tmp_out" | awk -F: '{print $2}')
    sed -i '/__EXIT_CODE__/d' "$tmp_out"


    #########################################
    # MANUAL_VERIFY Mode
    # run_all handles PASS / FAIL decision
    #########################################
    if grep -q "__REQUIRE_CONFIRM__" "$tmp_out"; then

        printf "$name PASS? (y/n): "
        read ans < /dev/tty

        if [ "$ans" = "y" ] || [ "$ans" = "Y" ]; then
            add_report "$name" "PASS" "manual_confirm: PASS by operator"
        else
            add_report "$name" "FAIL" "manual_confirm: FAIL by operator"
        fi

        rm -f "$tmp_out"
        return 0
    fi

    rm -f "$tmp_out"
    return "$ret"
}


#########################################
# Execute Test Items (from item.conf)
#########################################
TOTAL_RESULT=0

while IFS= read -r line; do

    # Trim leading and trailing whitespace
    line="$(echo "$line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"

    # Skip empty lines
    [ -z "$line" ] && continue

    # Skip comment lines
    case "$line" in
        \#*) continue ;;
    esac


    #########################################
    # Handle global configuration
    #########################################
    case "$line" in
        STOP_ON_FAIL=*)
            eval "$line"
            log "[i] STOP_ON_FAIL set to $STOP_ON_FAIL"
            continue
            ;;
    esac


    #########################################
    # Parse test item definition
    # Format:
    #   <Name>  <ScriptFile>  <Enable>  <VerifyMode>  <NeedReboot>
    #########################################
    set -- $line
    name="$1"
    script="$2"
    flag="$3"
    verify_mode="$4"
	need_reboot="$5"
	
    [ -z "$flag" ] && flag=1
    [ -z "$need_reboot" ] && need_reboot=0

    #########################################
    # SINGLE mode filter (by Name or Script)
    #########################################
    if [ -n "$TARGET" ]; then
        if [ "$TARGET" != "$name" ] && [ "$TARGET" != "$script" ]; then
            continue
        fi
    fi

    # Default enable flag
    [ -z "$flag" ] && flag=1


    #########################################
    # Resolve script path
    #########################################
    if echo "$script" | grep -q '^/'; then
        script_path="$script"
    else
        script_path="$SCRIPT_DIR/$script"
    fi


    #########################################
    # Skip disabled test items
    #########################################
    if [ "$flag" -eq 0 ]; then
        log ""
        log "[ ] Skip $name (disabled in item.conf)"
        add_report "$name" "SKIP" ""
        continue
    fi

    #########################################
    # REBOOT_ONLY mode: only run NeedReboot=1
    #########################################
    if [ "$MODE" = "REBOOT_ONLY" ] && [ "$need_reboot" != "1" ]; then
        log "[ ] Skip $name (NeedReboot=0)"
        continue
    fi
	

    #########################################
    # Execute test module
    #########################################
    if [ -z "$TARGET" ] && [ "$IS_RETEST" != "1" ]; then
		add_section_header "$name"
	fi


    run_module "$name" "$script_path" "$verify_mode"
    ret=$?

    if [ $ret -ne 0 ]; then
        TOTAL_RESULT=1

        if [ "$STOP_ON_FAIL" -eq 1 ]; then
            log "[!] $name FAIL and STOP_ON_FAIL=1 → abort remaining tests."
            break
        fi
    fi
	
done < "$ITEM_CONF"


#########################################
# Final Result Summary
#########################################
log ""
log "===================================="

if [ $TOTAL_RESULT -eq 0 ]; then
    log "[v] FINAL RESULT: PASS"
    # add_report "FINAL" "PASS" ""
else
    log "[x] FINAL RESULT: FAIL"
    # add_report "FINAL" "FAIL" ""
fi

log "===================================="


#########################################
# Finalize Reports
#########################################
if [ -z "$TARGET" ] && [ "$IS_RETEST" != "1" ]; then
    finalize_html_report
    finalize_xml_report
else
    # Phase2: only refresh summary if you have the function
    if type html_refresh_summary >/dev/null 2>&1; then
        html_refresh_summary
    fi
fi



exit $TOTAL_RESULT
