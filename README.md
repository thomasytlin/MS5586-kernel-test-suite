# 📘 Kernel Test Suite
📌 Current Version: v1.0

A lightweight automated test framework for Android BSP bring-up and factory validation.
Provides DMESG / Wi-Fi / Ethernet / Bluetooth / Button / Fan / RTC / PowerSource / HDMI Bridge / LEDs / Power Monitor / DDR / USB / EEPROM / EMMC / SOC testing with:

- Windows BAT automation (run_suite.bat)
- Linux shell launcher (run-test.sh)
- Modular shell-based test framework
- CSV / HTML / XML reporting
- dmesg capture per test item
- STOP_ON_FAIL support
- Configurable test manifest and test policy

---

## 📁 Directory Structure

    Kernel-Test-Suite/
    ├── run_suite.bat              # Windows-side launcher (UI + workflow)
    ├── run-test.sh                # Linux-side deployment and launcher
    ├── item.conf                  # Test manifest (test list / enable / mode / reboot)
    ├── test_config.conf           # Test policy (paths / thresholds / nodes)
    │
    ├── dmesgtest.sh               # dmesg capture / log collection
    ├── wifitest.sh                # WiFi test
    ├── bttest.sh                  # Bluetooth test
    ├── ethtest.sh                 # Ethernet test
    ├── buttontest.sh              # Button test
    ├── fantest.sh                 # Fan PWM test
    ├── rtctest.sh                 # RTC persistence test
    ├── powersourcetest.sh         # Power source test
    ├── hdmibridgetest.sh          # HDMI bridge test
    ├── led.sh                     # LED validation test
    ├── ina219.sh                  # Power monitor test (INA219)
    ├── ddrtest.sh                 # DDR memory test
    ├── usbtest.sh                 # USB connectivity test
    ├── eepromtest.sh              # EEPROM test
    ├── emmctest.sh                # eMMC test
    ├── cputest.sh                 # Optional SoC / CPU test
    │
    ├── Test_kernel.sh             # Test runner (orchestration / flow control)
    ├── test_common.sh             # Shared runtime and report engine
    ├── memtester                  # Memory stress tool
    ├── stressapptest              # Stress app tool
    ├── modetest                   # Display mode test tool
    │
    └── output/
         │
         └── <timestamp>/   
    	       ├── log/            # dmesg logs
    	       └── report/         # CSV / HTML / XML outputs

---

## ⚙️ Execution Flow

### Windows-side (run_suite.bat)

    User selects test item
    → Push scripts and configs to device
    → Apply chmod and dos2unix
    → Load item.conf
    → Execute Full / Single / Retest flow
    → Pull log/ and report/ to output/<timestamp>/
    → Return to MAIN MENU

### Linux-side (run-test.sh)

    Wait for Android device
    → adb root
    → Push scripts, configs and tools to device
    → Apply chmod and dos2unix
    → Execute 'Test_kernel.sh' remotely
    → Pull reports to local ./reports/<timestamp>/

### Device-side (Test_kernel.sh)

    Load item.conf
    → Initialize CSV / HTML / XML reports
    → Execute enabled test modules
    → Capture dmesg per test
    → Collect PASS / FAIL result
    → Finalize reports

---

## 🧱 Framework Responsibility Model

### Framework responsibilities (Test_kernel.sh / test_common.sh)

- Test execution flow control
- Run mode handling (Full / Single / Retest)
- Report lifecycle and consistency
- Reboot handling and retest orchestration

### Test module responsibilities (*_test.sh)

- Hardware verification logic
- Node and path validation
- Call add_report() with result and remark
- Exit with proper code (0 = PASS, non-zero = FAIL)

Test modules must not decide global flow or report structure.

---

## 👤 Ownership and Responsibility Mapping

Framework / Runner / Report Engine  
Owner: Fred

WiFi  
Owner: Fred

Bluetooth  
Owner: Fred

Ethernet  
Owner: Fred

Button  
Owner: Ting  
Note: Framework integration assistance by Fred

RTC  
Owner: Annie  
Note: Framework integration assistance by Fred

PowerSource  
Owner: Annie

HDMI Bridge  
Owner: Annie

Fan PWM  
Owner: jiaxunguo  
Note: Framework integration assistance by Fred

DMESG  
Owner: Thomas

LEDs  
Owner: Thomas

PowerMonitor
Owner: Thomas

DDR
Owner: Mike

SOC
Owner: Mike

USB
Owner: Mike

EEPROM
Owner: Mike

EMMC
Owner: Mike

Responsibility rule:
- Module owner is responsible for test logic correctness
- Framework owner is responsible for execution flow and report consistency

---

## 🧩 item.conf Format

    <Name> <Script> <EnableFlag> <VerifyMode> <NeedReboot>

EnableFlag  
    1 = run  
    0 = skip

VerifyMode  
    AUTO_VERIFY      Script decides PASS / FAIL automatically  
    MANUAL_VERIFY    Operator confirmation required

NeedReboot  
    0 = no reboot required  
    1 = reboot required (e.g. RTC persistence test)

Example

    DMESG          dmesgtest.sh         1 AUTO_VERIFY   0
    WiFi           wifitest.sh          1 AUTO_VERIFY   0
    Bluetooth      bttest.sh            1 AUTO_VERIFY   0
    Ethernet       ethtest.sh           1 AUTO_VERIFY   0
    RTC            rtctest.sh           1 AUTO_VERIFY   0
    PowerSource    powersourcetest.sh   0 AUTO_VERIFY   0
    HDMIBridge     hdmibridgetest.sh    1 AUTO_VERIFY   0
    LEDs           led.sh               1 AUTO_VERIFY   0
    PowerMonitor   ina219.sh            1 AUTO_VERIFY   0
    DDR            ddrtest.sh           1 AUTO_VERIFY   0
    SOC            cputest.sh           0 AUTO_VERIFY   0
    USB            usbtest.sh           1 AUTO_VERIFY   0
    EEPROM         eepromtest.sh        1 AUTO_VERIFY   0
    EMMC           emmctest.sh          1 AUTO_VERIFY   0
    Button         buttontest.sh        1 AUTO_VERIFY   0
    Fan            fantest.sh           1 MANUAL_VERIFY 0

---

## 🧪 Test Modules Overview

DMESG
- Per-test dmesg capture
- Log collection and archiving

WiFi / Bluetooth / Ethernet
- Device detection
- Interface validation
- MAC address check
- Connectivity or scan verification

Power Monitor
- Sysfs node validation
- Voltage/current/power readings
- Device-specific verification

Button
- Multiple input event support
- Background monitoring
- Timeout handling
- Operator-friendly prompt

Fan PWM
- PWM level switching
- RPM or response validation
- AUTO verification

RTC
- Two-stage persistence test
- Pre-reboot baseline capture
- Post-reboot verification

DDR
- Verifies total memory via /proc/meminfo and current operating frequency via mtk-dvfsrc-devfreq
- Writes and verifies data patterns to detect physical bit failures
- Conducts heavy load testing on memory and I/O to ensure system stability under pressure

USB
- Check /sys/bus/usb/devices/3-1:1.0 is available
- Check /sys/bus/usb/devices/4-1:1.0 is available

EEPROM
- Board-level interface validation
- Storage health and data readback checks
- Optional configuration integrity verification

EMMC
- Checks the read-only/write-protect status in /sys/block/
- Performs simple dd read/write operations to verify that the storage medium is accessible and performing within expected ranges

LED
- LED light toggling between red and white

HDMI
- Check monitor status
- Check the connection status of the HDMI port
- Check if HDMI supports 5k resolution
- Show the connected display device's EDID
- Check if the wave file can playback
- Check if any CEC communication

SOC
- Testing the SoC nodes and verifying file content

PowerSource
- Determine physical circuit connection status by reading SoC GPIO (General Purpose Input/Output) voltage levels
---

## 📄 Report System

CSV (source of truth)

    WiFi_PCIe,PASS,WIFI=01:00.0
    WiFi_MAC,PASS,1c:bc:ec:xx:xx:xx
    Eth_Link,PASS,Link Up
    Button(/dev/input/event1),PASS,
    Fan,PASS,
    RTC,PASS,Time advanced after reboot
    FINAL,PASS,

HTML
- Section-based layout
- PASS / FAIL color coding
- Summary table

XML

    <TestItem Key="WiFi_MAC">1c:bc:ec:xx:xx:xx</TestItem>

---

## ➕ Adding a New Test Item

Create new test module mytest.sh  
Use shared APIs log() and add_report()  
Register test in item.conf

    MyTest mytest.sh 1 AUTO_VERIFY 0

---

## 🛠 Troubleshooting

Script not executable  
Handled automatically by run_suite.bat

WiFi / Ethernet FAIL  
Verify node paths and policy in test_config.conf

Button always FAIL  
Check input event mapping

Report mismatch or duplicate entry  
Framework responsibility, verify run mode and report path

---

## 📜 Version History

v1.0 Initial release
