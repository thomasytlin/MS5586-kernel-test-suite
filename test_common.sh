#!/system/bin/sh
#
# Common Utilities for Kernel Test Suite
#
# Purpose:
#   - Provide unified logging helpers
#   - Implement CSV / HTML / XML report engines (replace + append mode)
#   - Offer dmesg handling utilities for test scripts
#
# Author:
#   Fred
#
# Maintainer:
#   Fred
#

#############################################
# Base Paths and Configuration
#############################################

BASE_PATH=$(dirname "$(readlink -f "$0")")
LOG_PATH="$BASE_PATH/log"
REPORT_PATH="$BASE_PATH/report"
CONF_FILE="$BASE_PATH/test_config.conf"


#############################################
# Load External Configuration (if present)
#############################################
if [ -f "$CONF_FILE" ]; then
    . "$CONF_FILE"
else
    echo "[WARN] test_config.conf not found, using default values"
fi


#############################################
# Prepare Output Directories
#############################################
prepare_dirs() {
    [ ! -d "$LOG_PATH" ] && mkdir -p "$LOG_PATH"
    [ ! -d "$REPORT_PATH" ] && mkdir -p "$REPORT_PATH"
}


#############################################
# Report File Paths
#############################################
CSV_REPORT="$REPORT_PATH/report.csv"
HTML_REPORT="$REPORT_PATH/report.html"
XML_REPORT="$REPORT_PATH/report.xml"


#############################################
# HTML Report Engine
#############################################

init_html_report() {
    prepare_dirs

    cat > "$HTML_REPORT" <<EOF
<html>
<head>
    <title>GOD Kernel Test Suite Report</title>
    <style>
        body {
            font-family: Arial, sans-serif;
        }
        table {
            width: 100%;
            border-collapse: collapse;
        }
        th, td {
            border: 1px solid #cccccc;
            padding: 4px;
        }
        /* Table header */
        th {
            background-color: #1E3A5F; /* Dark blue */
            color: white;
        }
        /* Section header (WiFi / Ethernet / ...) */
        .section-header {
            background-color: #E6ECF5;  /* Light gray-blue */
            color: #1E3A5F;
            font-weight: bold;
            text-align: left;
            padding: 6px;
            font-size: 16px;
        }
        /* PASS / FAIL row background */
        .pass-row {
            background-color: #E6F4EA;  /* Light green */
        }
        .fail-row {
            background-color: #FDE7E9;  /* Light red */
        }
        /* Summary table header */
        .summary-header {
            background-color: #1E3A5F;
            color: white;
        }
    </style>
</head>
<body>
<h1>GOD Kernel Test Suite Report</h1>
<table>
<tr>
    <th>Test case</th>
    <th>Result</th>
    <th>Remark</th>
</tr>
EOF
}


#############################################
# HTML Helpers
#############################################

add_category() {
    local title="$1"
    echo "<tr><td colspan='3' style='font-weight:bold;'>${title}</td></tr>" >> "$HTML_REPORT"
}


add_section_header() {
    local title="$1"
    echo "<tr><td colspan='3' class='section-header'>${title}</td></tr>" >> "$HTML_REPORT"
}


# Remove existing HTML row for the same test item
html_remove_item() {
    local item="$1"
    [ ! -f "$HTML_REPORT" ] && return

    # Remove any <tr ...> that contains <td>ITEM</td>
    sed -i "/<tr[^>]*>.*<td>${item}<\/td>/d" "$HTML_REPORT"
}



finalize_html_report() {
    local pass_count
    local fail_count
    local total

    pass_count=$(grep ",PASS," "$CSV_REPORT" | wc -l)
    fail_count=$(grep ",FAIL" "$CSV_REPORT" | wc -l)
    total=$((pass_count + fail_count))

cat >> "$HTML_REPORT" <<EOF
</table>
<br/><br/><br/>

<!-- SUMMARY_START -->
<table>
<tr class='summary-header'>
    <th>Test case</th>
    <th>PASS</th>
    <th>FAILURE</th>
</tr>
<tr>
    <td style='text-align:center;'>${total}</td>
    <td style='text-align:center;'>${pass_count}</td>
    <td style='text-align:center;'>${fail_count}</td>
</tr>
</table>
<!-- SUMMARY_END -->

</body>
</html>
EOF
}

html_refresh_summary() {
    [ ! -f "$HTML_REPORT" ] && return
    [ ! -f "$CSV_REPORT" ] && return

    local pass_count
    local fail_count
    local total

    pass_count=$(grep ",PASS," "$CSV_REPORT" | wc -l)
    fail_count=$(grep ",FAIL" "$CSV_REPORT" | wc -l)
    total=$((pass_count + fail_count))

    # If summary block does not exist (e.g. first single-item execution), do nothing
    grep -q "<!-- SUMMARY_START -->" "$HTML_REPORT" || return

    # Remove existing summary block
    sed -i '/<!-- SUMMARY_START -->/,/<!-- SUMMARY_END -->/d' "$HTML_REPORT"

    # Append updated summary block
    cat >> "$HTML_REPORT" <<EOF
<!-- SUMMARY_START -->
<table>
<tr class='summary-header'>
    <th>Test case</th>
    <th>PASS</th>
    <th>FAILURE</th>
</tr>
<tr>
    <td style='text-align:center;'>${total}</td>
    <td style='text-align:center;'>${pass_count}</td>
    <td style='text-align:center;'>${fail_count}</td>
</tr>
</table>
<!-- SUMMARY_END -->
EOF
}

#############################################
# XML Report Engine
#############################################

init_xml_report() {
    prepare_dirs
    echo "<TestInfo>" > "$XML_REPORT"
}


finalize_xml_report() {
    echo "</TestInfo>" >> "$XML_REPORT"
}


# Remove existing XML TestItem with the same key
xml_remove_item() {
    local item="$1"
    [ ! -f "$XML_REPORT" ] && return

    sed -i "/<TestItem Key=\"${item}\"/,/<\/TestItem>/d" "$XML_REPORT"
}


html_replace_row() {
    local item="$1"
    local new_row="$2"

    [ ! -f "$HTML_REPORT" ] && return 1

    if ! grep -q "<td>${item}</td>" "$HTML_REPORT"; then
        return 1
    fi

    # Replace only the line that contains <td>ITEM</td>
    sed -i "/<td>${item//\//\\/}<\/td>/c\\
${new_row}
" "$HTML_REPORT"

    return 0
}

#############################################
# Unified Report Writer (CSV / HTML / XML)
#############################################

add_report() {
    local item="$1"
    local result="$2"
    local detail="$3"

    prepare_dirs

    #
    # CSV: remove old entry, then append
    #
    if [ -f "$CSV_REPORT" ]; then
        grep -v "^${item}," "$CSV_REPORT" > "${CSV_REPORT}.tmp"
        mv "${CSV_REPORT}.tmp" "$CSV_REPORT"
    fi
    echo "${item},${result},${detail}" >> "$CSV_REPORT"

    #
    # HTML: replace existing row or append (run_all only)
    #
    local row_class=""
    if [ "$result" = "PASS" ]; then
        row_class="class='pass-row'"
    elif [ "$result" = "FAIL" ]; then
        row_class="class='fail-row'"
    fi

    row="<tr $row_class><td>${item}</td><td>${result}</td><td><pre>${detail}</pre></td></tr>"

    if html_replace_row "$item" "$row"; then
        # replaced successfully
        :
    else
        # only allow append in run_all
        if [ -z "$TARGET" ]; then
        	echo "$row" >> "$HTML_REPORT"
        else
        	log "WARN: ${item} not found in existing HTML report, skip append (single mode)"
        fi
    fi
    
    html_refresh_summary

    #
    # XML: remove old node, then append new one
    #
    xml_remove_item "$item"
    echo "  <TestItem Key=\"${item}\">${detail}</TestItem>" >> "$XML_REPORT"
}



#############################################
# Logging Utilities
#############################################

log() {
    echo "[`date '+%H:%M:%S'`] $1"
}


#############################################
# dmesg Utilities
#############################################

clear_dmesg_buffer() {
    dmesg -c >/dev/null 2>&1
}


capture_dmesg_to_log() {
    local tag="$1"
    prepare_dirs
    dmesg > "$LOG_PATH/dmesg_${tag}.log"
}


#############################################
# Helper Utilities
#############################################

check_fun_status() {
    [ $? -ne 0 ] && return 1
    return 0
}
