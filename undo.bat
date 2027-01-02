@echo off
rem reclaim-tizen24-tv / undo.bat  (Windows 10/11)
rem Restore / undo for the changes made by install.bat on Samsung UE32K5502
rem (Tizen 2.4, 16_HAWKM_FHD, software version 1260 / T-HKMFKDEUC-1260.1, see README.md)
rem Every undo step is optional and asks first. Backups live in /opt/backup/tv-root-kit/.
setlocal EnableExtensions EnableDelayedExpansion

title reclaim-tizen24-tv undo
set "KIT=%~dp0"
if "%KIT:~-1%"=="\" set "KIT=%KIT:~0,-1%"
set "PAYLOAD=%KIT%\payload"
set "STAGES=%PAYLOAD%\stages"
set "TMP=%TEMP%\reclaim-tizen24-tv-undo"
if not exist "%TMP%" mkdir "%TMP%"
set "SDB="
set "SERIAL="
set "DEV_IP="
set "PY="
set "RELAY_PID="
rem time limits in seconds for one sdb call: short calls, pushes, stages (same as install.sh)
set "T_SHORT=30"
set "T_PUSH=300"
set "T_STAGE=900"
if defined RKIT_T_SHORT set "T_SHORT=%RKIT_T_SHORT%"
if defined RKIT_T_PUSH set "T_PUSH=%RKIT_T_PUSH%"
if defined RKIT_T_STAGE set "T_STAGE=%RKIT_T_STAGE%"
if exist "%TMP%\failed.txt" del /q "%TMP%\failed.txt"

echo ==============================================================
echo  reclaim-tizen24-tv - UNDO / RESTORE
echo  Samsung UE32K5502 (Tizen 2.4, 16_HAWKM_FHD, software version 1260)
echo  tested on: UE32K5502AKXXH / T-HKMFKDEUC-1260.1 (Windows 11 Pro, 2026-12-28)
echo ==============================================================

rem ---------- dependencies ----------
where curl.exe >nul 2>&1
if errorlevel 1 echo   ^^! curl.exe not found - TV API check is skipped, sdb connection still tried
if defined SDB_BIN if exist "%SDB_BIN%" set "SDB=%SDB_BIN%"
if not defined SDB for /f "delims=" %%i in ('where sdb.exe 2^>nul') do if not defined SDB set "SDB=%%i"
if not defined SDB if exist "%USERPROFILE%\tizen-studio\tools\sdb.exe" set "SDB=%USERPROFILE%\tizen-studio\tools\sdb.exe"
if not defined SDB (
  echo.
  echo sdb.exe ^(Tizen Smart Development Bridge^) not found.
  echo sdb.exe comes with the Tizen Studio CLI ^(web-cli, ~295 MB^); the kit uses only the sdb.exe binary from it.
  echo Or set SDB_BIN=C:\path\to\sdb.exe.
  set "ANS="
  set /p "ANS=Download the Tizen Studio CLI for Windows from download.tizen.org to get sdb.exe? [y/N]: "
  if /i "!ANS!"=="y" (
     echo Downloading web-cli ^(this can take a while^)...
     curl.exe --fail -L -o "%TMP%\web-cli.exe" "https://download.tizen.org/sdk/Installer/tizen-studio_6.1/web-cli_Tizen_Studio_6.1_windows-64.exe"
     if errorlevel 1 echo [WARN] download failed
     if exist "%TMP%\web-cli.exe" (
       echo Running the Tizen Studio CLI installer. Install it to %USERPROFILE%\tizen-studio
       start /wait "" "%TMP%\web-cli.exe" --accept-license "%USERPROFILE%\tizen-studio"
       if exist "%USERPROFILE%\tizen-studio\tools\sdb.exe" set "SDB=%USERPROFILE%\tizen-studio\tools\sdb.exe"
     )
  )
)
if not defined SDB (
  echo [ERROR] sdb.exe is required. Put sdb.exe in PATH / %USERPROFILE%\tizen-studio, download the Tizen Studio CLI ^(for sdb.exe only^) or set SDB_BIN=C:\path\to\sdb.exe and re-run.
  goto :fail
)
echo   OK sdb: %SDB%

rem ---------- IPs (detect local IPs + prefill) ----------
if defined PC_IP goto :have_pc_ip
echo.
echo Local IPv4 addresses on this computer:
powershell -NoProfile -Command "(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue).IPAddress" 2>nul
set "DET_PC_IP="
for /f "usebackq delims=" %%i in (`powershell -NoProfile -Command "$r=Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue; $best=$null; foreach($x in $r){ if($best -eq $null -or $x.RouteMetric -lt $best.RouteMetric){$best=$x} }; if($best){ $a=Get-NetIPAddress -InterfaceIndex $best.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue; foreach($y in $a){ if($y.IPAddress -notlike '169.254.*'){ Write-Output $y.IPAddress; break } } }"`) do set "DET_PC_IP=%%i"
set /p "PC_IP=Computer IP (this PC, on the same LAN as the TV) [%DET_PC_IP%]: "
if not defined PC_IP set "PC_IP=%DET_PC_IP%"
if not defined PC_IP set "PC_IP=192.168.1.50"
:have_pc_ip
if defined TV_IP goto :have_tv_ip
set /p "TV_IP=TV IP address [192.168.1.100]: "
if not defined TV_IP set "TV_IP=192.168.1.100"
:have_tv_ip
echo   OK computer IP: %PC_IP% ; TV IP: %TV_IP%

rem ---------- TV API (optional info) ----------
rem the TV is not trusted: one line of plain text per value, digits (and dots) for developerMode and developerIP
echo.
echo == Checking TV at http://%TV_IP%:8001/api/v2/
if exist "%TMP%\api.txt" del /q "%TMP%\api.txt"
where curl.exe >nul 2>&1
if not errorlevel 1 (
  powershell -NoProfile -Command "try { $d=(Invoke-RestMethod -UseBasicParsing -TimeoutSec 6 'http://%TV_IP%:8001/api/v2/').device; $m=[string]$d.developerMode; if ($m -notmatch '^[0-9]+\z') { $m='' }; $i=[string]$d.developerIP; if ($i -notmatch '^[0-9.]+\z') { $i='' }; ('MODEL='+$d.model),('MODNAME='+$d.modelName),('DEVMODE='+$m),('DEV_IP='+$i),('COUNTRY='+$d.countryCode) | ForEach-Object { $_ -replace '[^ -~]','' } } catch { }" < nul > "%TMP%\api.txt" 2>nul
)
for /f "usebackq tokens=1,* delims==" %%a in ("%TMP%\api.txt") do for %%n in (MODEL MODNAME DEVMODE DEV_IP COUNTRY) do if "%%a"=="%%n" set "%%n=%%b"
if defined MODEL (
  echo   OK TV API reachable
  echo   TV: modelName=!MODNAME! model=!MODEL! country=!COUNTRY! developerMode=!DEVMODE! developerIP=!DEV_IP!
  if not defined DEV_IP echo   ^^! the TV sent no usable developerIP
) else (
  echo   ^^! TV API did not answer - trying sdb directly
)

rem ---------- sdb connection ----------
echo.
echo == Connecting sdb
call :sdb "%TMP%\conn.txt" %T_SHORT% "sdb connect" connect %TV_IP%:26101
if "!SDB_RC!"=="124" >> "%TMP%\conn.txt" echo failed: time limit
findstr /i /c:"failed" "%TMP%\conn.txt" >nul
if errorlevel 1 set "SERIAL=%TV_IP%:26101"
if not defined SERIAL (
  rem Also accept a relay the user already started on 127.0.0.1:26199 (e.g. on another machine).
  call :try_relay
  if not errorlevel 1 set "SERIAL=127.0.0.1:26199"
)
if not defined SERIAL if defined DEV_IP (
  echo   ^^! direct connection failed ^(TV only accepts connections from Host PC IP = %DEV_IP%^)
  powershell -NoProfile -Command "(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue).IPAddress" < nul > "%TMP%\ips.txt" 2>nul
  findstr /x /c:"%DEV_IP%" "%TMP%\ips.txt" >nul
  if not errorlevel 1 (
    call :start_relay
    call :try_relay
    if not errorlevel 1 set "SERIAL=127.0.0.1:26199"
  ) else (
    echo   ^^! This PC does not have the address %DEV_IP% yet ^(the TV expects it as source address^).
    echo   ^^! Add it from an Administrator prompt: netsh interface ipv4 add address "Ethernet" %DEV_IP% 255.255.255.0
  )
)
if not defined SERIAL (
  echo   ^^! The TV only accepts connections whose source address equals developerIP=%DEV_IP%.
  echo   ^^! If %DEV_IP% is an alias on this PC, add a static route on the router: 192.168.250.0/24 -^> this computer's LAN IP.
  echo   ^^! Add the alias / route ^(README.md section 3^) or set Developer Mode -^> Host PC IP = this computer, then unplug the TV from the mains and plug it in again.
  echo [ERROR] Cannot connect via sdb. Check the TV is on, Developer Mode is ON, and port 26101 is reachable.
  goto :fail
)
echo   OK sdb serial: %SERIAL%

echo.
echo == Root shell
if not exist "%PAYLOAD%\rkit-run.awk" (
  echo [ERROR] payload\rkit-run.awk missing
  goto :fail
)
call :sdb nul %T_PUSH% "push /tmp/rkit-run.awk" -s %SERIAL% push "%PAYLOAD%\rkit-run.awk" /tmp/rkit-run.awk
call :stage 00-id.sh
findstr /c:"uid=0(root)" "%TMP%\rk_out.txt" >nul
if errorlevel 1 (
  echo [ERROR] No root via bridge ^(id ^^!= uid=0^)
  goto :fail
)
echo   OK root shell ^(uid=0^) via vd_appinstall bridge

rem ---------- questions BEFORE anything is restored ----------
echo.
echo == What should be undone? ^(answer y only for what you want reverted^)
set "DO_BOOT="
set "DO_APPS="
set "DO_DEBL="
set "DO_FS="
set "DO_TRUST="
set "DO_PANEL="
set "DO_TC="
set "DO_DB="
set "DO_DEL="
call :ask "1) Boot hook: restore the original /opt/etc/parseinfo.sh (recommended first - stops re-applying fixes at boot)?"
if not errorlevel 1 set "DO_BOOT=1"
call :ask "2) webappservice.db: restore the snapshot from the trust step and clear kit app rows?"
if not errorlevel 1 set "DO_DB=1"
call :ask "3) Kit-installed apps: uninstall StremioK01, Tzn24MedPl and InetSpd001 (their app settings are lost)?"
if not errorlevel 1 set "DO_APPS=1"
call :ask "4) Debloat: resume save_error_log, stop/remove the debloat watcher (removed bloat apps won't be restored)?"
if not errorlevel 1 set "DO_DEBL=1"
call :ask "5) Firstscreen popups: restore the original files (the boot popups come back)?"
if not errorlevel 1 set "DO_FS=1"
call :ask "6) Trust store + CA update: unmount, restore the OS CA bundle, remove added CApath links and /opt/certfix (kept while the boot hook is installed)?"
if not errorlevel 1 set "DO_TRUST=1"
call :ask "7) Apps panel: restore the original panel files (the panel bug comes back)?"
if not errorlevel 1 set "DO_PANEL=1"
call :ask "8) Terms ^& Conditions: restore the HDC database + vconf from backup (only if the kit created backups)?"
if not errorlevel 1 set "DO_TC=1"
call :ask "9) Delete kit leftovers /opt/certfix and /opt/backup/tv-root-kit at the end (all backups lost)?"
if not errorlevel 1 set "DO_DEL=1"

rem ---------- undo steps (reverse order of install; each stage verifies the state) ----------
if not defined DO_BOOT goto :skip_boot
echo.
echo == Undo boot hook
call :stage 23-undo-boothook.sh "boot hook"
:skip_boot
if not defined DO_DB goto :skip_db
echo.
echo == Restore webappservice.db
call :stage 25-undo-webappservice-db.sh "webappservice.db"
:skip_db
if not defined DO_APPS goto :skip_apps
echo.
echo == Uninstall kit apps
call :stage 24-undo-optional-apps.sh "apps"
:skip_apps
if not defined DO_DEBL goto :skip_debl
echo.
echo == Resume save_error_log
call :stage 19-undo-debloat.sh "debloat"
:skip_debl
if not defined DO_FS goto :skip_fs
echo.
echo == Restore firstscreen files
call :stage 22-undo-firstscreen.sh "firstscreen"
:skip_fs
rem the kit bundle is the reference that stages 21 and 26 check the CA backup against
if defined DO_DEL goto :push_ca
if not defined DO_TRUST goto :skip_trust
:push_ca
call :sdb nul %T_PUSH% "push /tmp/kit-ca-certificate.crt" -s %SERIAL% push "%PAYLOAD%\certfix\ca-certificate.crt" /tmp/kit-ca-certificate.crt
if not defined DO_TRUST goto :skip_trust
echo.
echo == Remove trust store + CA
call :stage 21-undo-trust.sh "trust"
:skip_trust
if not defined DO_PANEL goto :skip_panel
echo.
echo == Restore Apps panel files
call :stage 20-undo-apps-panel.sh "panel"
:skip_panel
if not defined DO_TC goto :skip_tc
echo.
echo == Restore Terms ^& Conditions database + vconf
call :stage 18-undo-tc.sh "T and C"
:skip_tc
if not defined DO_DEL goto :skip_del
echo.
echo == Delete kit leftovers
rem a failed restore still needs the backups
if exist "%TMP%\failed.txt" goto :keep_backups
call :stage 26-undo-delete-kit.sh "delete kit"
goto :skip_del
:keep_backups
echo   ^^! Skipped: a restore failed, so the backups in /opt/backup/tv-root-kit were kept. Run the undo again.
call :note_fail "delete kit"
:skip_del

echo.
echo == Current state ^(read-only^)
call :stage 08-verify.sh "verification"

echo.
echo == Cleanup ^(TV temp files^)
call :stage 09-cleanup.sh "cleanup (TV temp files)"

echo.
if exist "%TMP%\failed.txt" (echo == Finished with errors.) else echo == Done.
echo   - Restored files come from /opt/backup/tv-root-kit/ ^(on the TV^).
echo   - Unplug the TV from the mains, wait 10 seconds and plug it in, so services reload the restored files. Standby ^(KEY_POWER^) is not enough.
echo   - Undoing a fix brings its original TV problem back ^(T^&C screen / Apps panel / boot popups^). You can re-run install.bat at any time.
call :cleanup
if not exist "%TMP%\failed.txt" exit /b 0
echo.
echo These steps failed:
type "%TMP%\failed.txt"
exit /b 1

rem ================= subroutines =================
:ask
rem %~1 = question; returns errorlevel 0 for yes
set "ANS="
set /p "ANS=%~1 [y/N]: "
if /i "!ANS!"=="y" exit /b 0
if /i "!ANS!"=="yes" exit /b 0
exit /b 1

:try_relay
rem returns errorlevel 0 only when a real push over 127.0.0.1:26199 succeeds (detects stale entries)
> "%TMP%\relay-probe.txt" echo ping
call :sdb "%TMP%\devices.txt" %T_SHORT% "sdb devices" devices
findstr /r /c:"^127\.0\.0\.1:26199.*device" "%TMP%\devices.txt" >nul
if not errorlevel 1 (
  call :sdb nul %T_SHORT% "sdb relay probe" -s 127.0.0.1:26199 push "%TMP%\relay-probe.txt" /tmp/rkit-probe.txt
  if not errorlevel 1 exit /b 0
)
call :sdb nul %T_SHORT% "sdb disconnect" disconnect 127.0.0.1:26199
call :sdb nul %T_SHORT% "sdb connect" connect 127.0.0.1:26199
ping -n 2 127.0.0.1 >nul
call :sdb "%TMP%\devices.txt" %T_SHORT% "sdb devices" devices
findstr /r /c:"^127\.0\.0\.1:26199.*device" "%TMP%\devices.txt" >nul
if not errorlevel 1 (
  call :sdb nul %T_SHORT% "sdb relay probe" -s 127.0.0.1:26199 push "%TMP%\relay-probe.txt" /tmp/rkit-probe.txt
  if not errorlevel 1 exit /b 0
)
exit /b 1

:stage
rem %1 = stage script name in payload\stages (runs as root on the TV via the awk bridge), %2 = name in the failure list
set "STEP=%~2"
if not defined STEP set "STEP=%~1"
call :stage_file "%STAGES%\%~1" "%~1"
if not errorlevel 1 exit /b 0
call :note_fail "%STEP%"
exit /b 1

:stage_file
rem %1 = local stage file to push as /tmp/rkit-stage.sh, %2 = stage label; errorlevel 1 when it failed
rem every stage gets the shared backup functions in front; the file keeps the stage's own name
if not exist "%TMP%\joined" mkdir "%TMP%\joined"
type "%STAGES%\backup-common.sh" > "%TMP%\joined\%~nx1"
if errorlevel 1 goto :stage_noprep
type "%~1" >> "%TMP%\joined\%~nx1"
if errorlevel 1 goto :stage_noprep
call :sdb nul %T_PUSH% "push /tmp/rkit-stage.sh" -s %SERIAL% push "%TMP%\joined\%~nx1" /tmp/rkit-stage.sh
if errorlevel 1 (
  echo   ^^! sdb push failed: %~2
  exit /b 1
)
call :sdb "%TMP%\rk_out.txt" %T_STAGE% "stage %~2 (it may still be running on the TV)" -s %SERIAL% shell "0;vd_appinstall a a;awk${IFS}-f${IFS}/tmp/rkit-run.awk"
type "%TMP%\rk_out.txt"
findstr /b /c:"RKIT_RC=0" "%TMP%\rk_out.txt" >nul
if not errorlevel 1 exit /b 0
echo   ^^! stage %~2 returned non-zero
exit /b 1
:stage_noprep
echo   ^^! could not prepare stage %~2
exit /b 1

:sdb
rem %1 = output file or nul, %2 = time limit in seconds, %3 = step name, the rest = sdb arguments
rem errorlevel is the exit code of sdb, or 124 when the time limit ended it
powershell -NoProfile -ExecutionPolicy Bypass -File "%KIT%\tools\sdb-limit.ps1" %* < nul > "%~1" 2>&1
set "SDB_RC=!errorlevel!"
if "!SDB_RC!"=="124" echo   ^^! timed out after %~2 s: %~3
exit /b !SDB_RC!

:note_fail
rem %1 = name of a failed step, listed at the end
>> "%TMP%\failed.txt" echo     - %~1
exit /b 0

:start_relay
rem Start tools\relay.ps1 and remember its process id, so that only this relay is stopped at the end
rem -ParentId is this cmd.exe (the parent of the powershell below): the relay also stops when the window is closed
set "KIT_RELAY=%KIT%\tools\relay.ps1"
if exist "%TMP%\relay.pid" del /q "%TMP%\relay.pid"
powershell -NoProfile -Command "$a = '-NoProfile -ExecutionPolicy Bypass -File ' + [char]34 + $env:KIT_RELAY + [char]34 + ' -ListenPort 26199 -TvIp ' + $env:TV_IP + ' -TvPort 26101 -SourceIp ' + $env:DEV_IP + ' -ParentId ' + [int](Get-CimInstance Win32_Process -Filter ('ProcessId=' + $PID)).ParentProcessId; $p = Start-Process powershell -ArgumentList $a -NoNewWindow -PassThru; [IO.File]::WriteAllText($env:TMP + '\relay.pid', [string]$p.Id)" < nul
if exist "%TMP%\relay.pid" set /p RELAY_PID=<"%TMP%\relay.pid"
ping -n 3 127.0.0.1 >nul
exit /b 0

:cleanup
rem Stop the relay only when this script started it; a relay the user started stays
if not defined RELAY_PID exit /b 0
powershell -NoProfile -Command "if (Get-Process -Id %RELAY_PID% -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }" < nul
if errorlevel 1 exit /b 0
call :sdb nul %T_SHORT% "sdb disconnect" disconnect 127.0.0.1:26199
taskkill /PID %RELAY_PID% /F >nul 2>&1
set "RELAY_PID="
exit /b 0

:abort
call :cleanup
echo Aborted.
exit /b 1

:fail
call :cleanup
echo.
echo FAILED.
exit /b 1
