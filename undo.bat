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

echo ==============================================================
echo  reclaim-tizen24-tv - UNDO / RESTORE
echo  Samsung UE32K5502 (Tizen 2.4, 16_HAWKM_FHD, software version 1260)
echo  tested on: UE32K5502AKXXH / T-HKMFKDEUC-1260.1 (Windows 11 Pro, 2026-12-28)
echo ==============================================================

rem ---------- dependencies ----------
where curl.exe >nul 2>&1
if errorlevel 1 echo   ! curl.exe not found - TV API check is skipped, sdb connection still tried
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
echo.
echo == Checking TV at http://%TV_IP%:8001/api/v2/
if exist "%TMP%\api.txt" del /q "%TMP%\api.txt"
where curl.exe >nul 2>&1
if not errorlevel 1 (
  powershell -NoProfile -Command "try { $d=(Invoke-RestMethod -UseBasicParsing -TimeoutSec 6 'http://%TV_IP%:8001/api/v2/').device; Write-Output ('MODEL='+$d.model); Write-Output ('MODNAME='+$d.modelName); Write-Output ('DEVMODE='+$d.developerMode); Write-Output ('DEV_IP='+$d.developerIP); Write-Output ('COUNTRY='+$d.countryCode) } catch { }" > "%TMP%\api.txt" 2>nul
)
for /f "usebackq tokens=1,* delims==" %%a in ("%TMP%\api.txt") do set "%%a=%%b"
if defined MODEL (
  echo   OK TV API reachable
  echo   TV: modelName=%MODNAME% model=%MODEL% country=%COUNTRY% developerMode=%DEVMODE% developerIP=%DEV_IP%
) else (
  echo   ! TV API did not answer - trying sdb directly
)

rem ---------- sdb connection ----------
echo.
echo == Connecting sdb
"%SDB%" connect %TV_IP%:26101 > "%TMP%\conn.txt" 2>&1
findstr /i /c:"failed" "%TMP%\conn.txt" >nul
if errorlevel 1 set "SERIAL=%TV_IP%:26101"
if not defined SERIAL (
  rem Also accept a relay the user already started on 127.0.0.1:26199 (e.g. on another machine).
  call :try_relay
  if not errorlevel 1 set "SERIAL=127.0.0.1:26199"
)
if not defined SERIAL if defined DEV_IP (
  echo   ! direct connection failed ^(TV only accepts connections from Host PC IP = %DEV_IP%^)
  powershell -NoProfile -Command "(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue).IPAddress" > "%TMP%\ips.txt" 2>nul
  findstr /x /c:"%DEV_IP%" "%TMP%\ips.txt" >nul
  if not errorlevel 1 (
    start "" /b powershell -NoProfile -ExecutionPolicy Bypass -File "%KIT%\tools\relay.ps1" -ListenPort 26199 -TvIp %TV_IP% -TvPort 26101 -SourceIp %DEV_IP%
    timeout /t 2 /nobreak >nul
    call :try_relay
    if not errorlevel 1 set "SERIAL=127.0.0.1:26199"
  ) else (
    echo   ! This PC does not have the address %DEV_IP% yet ^(the TV expects it as source address^).
    echo   ! Add it from an Administrator prompt: netsh interface ipv4 add address "Ethernet" %DEV_IP% 255.255.255.0
  )
)
if not defined SERIAL (
  echo   ! The TV only accepts connections whose source address equals developerIP=%DEV_IP%.
  echo   ! If %DEV_IP% is an alias on this PC, add a static route on the router: 192.168.250.0/24 -^> this computer's LAN IP.
  echo   ! Add the alias / route ^(README.md section 3^) or set Developer Mode -^> Host PC IP = this computer and restart the TV.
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
"%SDB%" -s %SERIAL% push "%PAYLOAD%\rkit-run.awk" /tmp/rkit-run.awk < nul >nul 2>&1
call :stage 00-id.sh
type "%TMP%\rk_out.txt"
findstr /c:"uid=0(root)" "%TMP%\rk_out.txt" >nul
if errorlevel 1 (
  echo [ERROR] No root via bridge ^(id != uid=0^)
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
call :ask "6) Trust store + CA update: unmount, restore the OS CA bundle, remove added CApath links and /opt/certfix?"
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
call :stage 23-undo-boothook.sh
:skip_boot
if not defined DO_DB goto :skip_db
echo.
echo == Restore webappservice.db
call :stage 25-undo-webappservice-db.sh
:skip_db
if not defined DO_APPS goto :skip_apps
echo.
echo == Uninstall kit apps
call :stage 24-undo-optional-apps.sh
:skip_apps
if not defined DO_DEBL goto :skip_debl
echo.
echo == Resume save_error_log
call :stage 19-undo-debloat.sh
:skip_debl
if not defined DO_FS goto :skip_fs
echo.
echo == Restore firstscreen files
call :stage 22-undo-firstscreen.sh
:skip_fs
if not defined DO_TRUST goto :skip_trust
echo.
echo == Remove trust store + CA
call :stage 21-undo-trust.sh
:skip_trust
if not defined DO_PANEL goto :skip_panel
echo.
echo == Restore Apps panel files
call :stage 20-undo-apps-panel.sh
:skip_panel
if not defined DO_TC goto :skip_tc
echo.
echo == Restore Terms ^& Conditions database + vconf
call :stage 18-undo-tc.sh
:skip_tc
if not defined DO_DEL goto :skip_del
echo.
echo == Delete kit leftovers
call :stage 26-undo-delete-kit.sh
:skip_del

echo.
echo == Current state ^(read-only^)
call :stage 08-verify.sh

echo.
echo == Cleanup ^(TV temp files^)
call :stage 09-cleanup.sh

echo.
echo == Done.
echo   - Restored files come from /opt/backup/tv-root-kit/ ^(on the TV^).
echo   - Restart the TV ^(remote KEY_POWER -^> Wake-on-LAN, or power cycle^) so services reload the restored files.
echo   - Undoing a fix brings its original TV problem back ^(T^&C screen / Apps panel / boot popups^). You can re-run install.bat at any time.
exit /b 0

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
"%SDB%" devices 2>nul | findstr /r /c:"^127\.0\.0\.1:26199.*device" >nul
if not errorlevel 1 (
  "%SDB%" -s 127.0.0.1:26199 push "%TMP%\relay-probe.txt" /tmp/rkit-probe.txt < nul >nul 2>&1
  if not errorlevel 1 exit /b 0
)
"%SDB%" disconnect 127.0.0.1:26199 >nul 2>&1
"%SDB%" connect 127.0.0.1:26199 >nul 2>&1
timeout /t 1 /nobreak >nul
"%SDB%" devices 2>nul | findstr /r /c:"^127\.0\.0\.1:26199.*device" >nul
if not errorlevel 1 (
  "%SDB%" -s 127.0.0.1:26199 push "%TMP%\relay-probe.txt" /tmp/rkit-probe.txt < nul >nul 2>&1
  if not errorlevel 1 exit /b 0
)
exit /b 1

:stage
rem %1 = stage script name in payload\stages (runs as root on the TV via the awk bridge)
"%SDB%" -s %SERIAL% push "%STAGES%\%~1" /tmp/rkit-stage.sh < nul >nul 2>&1
"%SDB%" -s %SERIAL% shell "0;vd_appinstall a a;awk${IFS}-f${IFS}/tmp/rkit-run.awk" < nul > "%TMP%\rk_out.txt" 2>&1
type "%TMP%\rk_out.txt"
findstr /b /c:"RKIT_RC=0" "%TMP%\rk_out.txt" >nul
if errorlevel 1 echo   ! stage %~1 returned non-zero
goto :eof

:abort
echo Aborted.
exit /b 1

:fail
echo.
echo FAILED.
exit /b 1
