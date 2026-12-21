@echo off
setlocal EnableDelayedExpansion

:MAIN_LOOP

:: ========================================================
:: Kernel Test Suite - Deployment
:: ========================================================
echo.
echo ============================================
echo   Kernel Test Suite - Deployment
echo ============================================
echo.

set SUITE_DIR=/data/local/tmp/kernel-test-suite
set EXEC_DIR=/data/local/tmp


:: ========================================================
:: Wait for Android device
:: ========================================================
echo [0] Waiting for device...

:WAIT_FOR_DEVICE
adb get-state 1>nul 2>nul

if %ERRORLEVEL% neq 0 (
    echo     - Device not ready, retrying...
    timeout /t 1 >nul
    goto WAIT_FOR_DEVICE
)

for /f %%s in ('adb get-state') do set DEV_STATE=%%s

if "%DEV_STATE%"=="device" (
    echo     - Device detected!
) else (
    echo     - Device state: %DEV_STATE%, retrying...
    timeout /t 1 >nul
    goto WAIT_FOR_DEVICE
)


:: ========================================================
:: Cleanup previous logs and reports on device
:: ========================================================
echo [1] Remove temporary log/report files...
adb shell "find %SUITE_DIR% -maxdepth 1 -type f -name 'log*' -delete"
adb shell "find %SUITE_DIR% -maxdepth 1 -type f -name 'report*' -delete"


:: ========================================================
:: Prepare device environment
:: ========================================================
echo [2] adb root...
adb root

echo Creating directory...
adb shell mkdir -p %SUITE_DIR%


:: ========================================================
:: Deploy scripts and configuration files
:: ========================================================
echo [3] Pushing scripts and configs...
for %%f in (*.sh *.conf) do (
    echo    Pushing %%f ...
    adb push "%%f" %SUITE_DIR% >nul
)
echo [3.1] Pushing memory test tools
for %%f in (memtester stressapptest modetest) do (
    echo    Pushing %%f ...
    adb push "%%f" %EXEC_DIR% >nul
)


:: ========================================================
:: Apply permissions and line ending conversion
:: ========================================================
echo [4] Applying chmod and dos2unix...
adb shell chmod 777 %SUITE_DIR%/*
adb shell "for f in %SUITE_DIR%/*; do dos2unix $f >/dev/null 2>&1; done"
adb shell chmod 777 %EXEC_DIR%/*

:: ========================================================
:: Load test list from item.conf (on device)
:: ========================================================
echo [5] Loading test items...
set idx=1

for /f "usebackq delims=" %%L in (`adb shell "cat %SUITE_DIR%/item.conf"`) do (

    set "line=%%L"
    set "trim=!line!"

    :: -------- Trim leading spaces --------
    :trim_front
    if "!trim!"=="" set skip=1 & goto after_trim
    if "!trim:~0,1!"==" " set "trim=!trim:~1!" & goto trim_front

    :: -------- Trim trailing spaces --------
    :trim_end
    if "!trim!"=="" set skip=1 & goto after_trim
    if "!trim:~-1!"==" " set "trim=!trim:~0,-1!" & goto trim_end

    set skip=0

    :after_trim
    if "!skip!"=="1" (
        set skip=0
    ) else (

        :: Ignore comment lines
        if "!trim:~0,1!"=="#" (
            set skip=1
        )

        if "!skip!"=="0" (
            for /f "tokens=1,2,3" %%A in ("!trim!") do (
                set "A=%%A"
                set "B=%%B"
                set "C=%%C"
            )

            echo "!B!" | findstr ".sh" >nul
            if errorlevel 1 (
                REM Not a valid script entry
            ) else (
                echo Found item: !A!  (!B!)
                set "item!idx!.name=!A!"
                set "item!idx!.script=!B!"
                set "item!idx!.enable=!C!"
                set /a idx+=1
            )
        )
    )
)

set /a ITEM_COUNT=idx-1
echo.


:: ========================================================
:: Test Selection Menu
:: ========================================================
echo ============================================
echo   Select Test Option
echo ============================================
echo.

echo   1) FULL Verification (reboot and re-test)
echo   2) QUICK All Tests (single pass)

set ITEM_START_INDEX=2

set menuIndex=3
for /L %%I in (%ITEM_START_INDEX%,1,%ITEM_COUNT%) do (
    call set "NAME=%%item%%I.name%%"
    call cmd /V:ON /C "echo   !menuIndex!) !NAME!"
    set /a menuIndex+=1
)

echo.
set /p choice="Enter choice: "



:: ========================================================
:: Execute selected test(s)
:: ========================================================
if "%choice%"=="1" (
    set RUN_MODE=FULL
    goto RUN_FULL
)

if "%choice%"=="2" (
    set RUN_MODE=QUICK
    goto RUN_ALL
)

:: Convert menu index to item index
set /a ITEM_INDEX=%choice%-1

if %ITEM_INDEX% LEQ 0 goto INVALID
if %ITEM_INDEX% GTR %ITEM_COUNT% goto INVALID

goto RUN_SINGLE


:RUN_ALL
echo.
echo =====================================
echo     Running Full Test Suite
echo =====================================
adb shell -tt sh "%SUITE_DIR%/Test_kernel.sh"
goto END

:RUN_FULL
echo.
echo =====================================
echo     FULL Verification - Phase 1
echo =====================================
adb shell -tt sh "%SUITE_DIR%/Test_kernel.sh"

echo.
echo =====================================
echo     Rebooting device...
echo =====================================
adb reboot

REM ------------------------------------------------
REM Wait device online
REM ------------------------------------------------
:WAIT_DEVICE_ONLINE
adb get-state 1>nul 2>nul
if %ERRORLEVEL% neq 0 (
    timeout /t 1 >nul
    goto WAIT_DEVICE_ONLINE
)

echo     - Device reboot completed!

REM ------------------------------------------------
REM Phase 2: Re-test NeedReboot=1 items
REM ------------------------------------------------
echo.
echo =====================================
echo     FULL Verification - Phase 2
echo     (Re-test NeedReboot items)
echo =====================================
timeout /t 15 >nul
adb root
timeout /t 15 >nul
adb shell -tt sh "%SUITE_DIR%/Test_kernel.sh" REBOOT_ONLY

goto END


:RUN_SINGLE
echo.
echo =====================================
echo     Running Single Test Item
echo =====================================

call set NAME=%%item%ITEM_INDEX%.name%%
call set SCRIPT=%%item%ITEM_INDEX%.script%%

echo [Test] %NAME%  (%SCRIPT%)
adb shell -tt sh "%SUITE_DIR%/%SCRIPT%"
goto END


:INVALID
echo Invalid choice.
goto END


:: ========================================================
:: Collect logs and reports
:: ========================================================
:END
set OUTPUT=output
set LOG_FOLDER=log
set REPORT_FOLDER=report
set DEVICE_PATH=/data/local/tmp/kernel-test-suite

:: Generate timestamp
set YYYY=%DATE:~0,4%
set MM=%DATE:~5,2%
set DD=%DATE:~8,2%

set HH=%TIME:~0,2%
set MN=%TIME:~3,2%
set SS=%TIME:~6,2%

if "%HH:~0,1%"==" " set HH=0%HH:~1,1%

set TIMESTAMP=%YYYY%-%MM%-%DD%_%HH%-%MN%-%SS%
set SAVE_PATH=%OUTPUT%\%TIMESTAMP%

if not exist "%OUTPUT%" mkdir "%OUTPUT%"
if not exist "%SAVE_PATH%" mkdir "%SAVE_PATH%"

adb pull "%DEVICE_PATH%/%LOG_FOLDER%" "%SAVE_PATH%\%LOG_FOLDER%"
adb pull "%DEVICE_PATH%/%REPORT_FOLDER%" "%SAVE_PATH%\%REPORT_FOLDER%"


:: ========================================================
:: Finish and loop
:: ========================================================
echo.
echo Done.
pause
goto MAIN_LOOP
exit /b
