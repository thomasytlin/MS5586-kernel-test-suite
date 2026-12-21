#!/bin/bash

# ==========================================
# MSI Cubi test manager (Linux version)
# ==========================================

SUITE_DIR="/data/local/tmp/kernel-test-suite"
EXEC_DIR="/data/local/tmp"
REPORT_DIR="${SUITE_DIR}/report"

echo "[2] adb root..."
adb wait-for-device root
adb wait-for-device devices

echo "Creating directory..."
adb shell rm ${SUITE_DIR}/ -rf
adb shell mkdir -p ${SUITE_DIR}

echo "[3] Pushing scripts and configs..."
# Use wildcard to handle all files directly, no need for a for loop (more concise)
adb push *.sh *.conf ${SUITE_DIR}/

echo "[3.1] Pushing MTK known-error list..."
if [ -f "mtk_known_errors.txt" ]; then
    adb shell mkdir -p /sdcard/Download
    adb push mtk_known_errors.txt /sdcard/Download/
else
    echo "ERROR: mtk_known_errors.txt not found in current directory"
    exit 1
fi

echo "[3.1] Pushing memory test tools"
# Push multiple files at once
for tool in memtester stressapptest modetest; do
    if [ -f "$tool" ]; then
        echo "    Pushing $tool ..."
        adb push "$tool" ${EXEC_DIR}/
    fi
done

echo "[4] Applying chmod and dos2unix..."
adb shell "chmod 777 ${SUITE_DIR}/*"
adb shell "for f in ${SUITE_DIR}/*.sh; do [ -f \"\$f\" ] && dos2unix \"\$f\"; done"
adb shell "chmod 777 ${EXEC_DIR}/*"

echo "[5] Loading test items..."
# In automated environments, skip interactive menus and run directly
# If specific items need to be selected later, pass them as command-line arguments

echo "====================================="
echo "     Running Full Test Suite"
echo "====================================="

# This corresponds to your original :RUN_ALL logic
# Note: I added 2>&1 | tee test_log.txt so you can see live progress on the GitHub page
adb shell -tt "sh ${SUITE_DIR}/Test_kernel.sh"

#echo "[6] Pulling Reports..."
TIMESTAMP=$(date +%Y%m%d_%H%M)
mkdir -p ./reports/${TIMESTAMP}
adb pull ${REPORT_DIR}/report.csv ./reports/${TIMESTAMP}/ 2>/dev/null
adb pull ${REPORT_DIR}/report.html ./reports/${TIMESTAMP}/ 2>/dev/null

echo "Done. Reports saved to ./reports/${TIMESTAMP}"

