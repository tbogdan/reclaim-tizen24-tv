@echo off
rem reclaim-tizen24-tv / install.bat  (Windows 10/11)
rem Root + patches + optional apps for Samsung UE32K5502 (Tizen 2.4, 16_HAWKM_FHD, software version 1260 / T-HKMFKDEUC-1260.1)
rem Tested ONLY on: UE32K5502AKXXH / T-HKMFKDEUC-1260.1 (macOS and Windows 11 Pro).
rem Every patch is optional and applied only after you answer the question about it.
setlocal EnableExtensions EnableDelayedExpansion

title reclaim-tizen24-tv
set "KIT=%~dp0"
if "%KIT:~-1%"=="\" set "KIT=%KIT:~0,-1%"
set "PAYLOAD=%KIT%\payload"
set "STAGES=%PAYLOAD%\stages"
set "TMP=%TEMP%\reclaim-tizen24-tv"
if not exist "%TMP%" mkdir "%TMP%"
set "SDB="
set "SERIAL="
set "DEV_IP="
set "MODEL="
set "DEVMODE="
set "PY="
rem pinned app versions (same as install.sh and payload\sql)
set "APP_STREMIOK_VER=2.5.1"
set "APP_MEDIA_VER=1.0"
set "APP_INET_VER=1.2.0"
set "RELAY_PID="
rem time limits in seconds for one sdb call: short calls, pushes, stages (same as install.sh)
set "T_SHORT=30"
set "T_PUSH=300"
set "T_STAGE=900"
if defined RKIT_T_SHORT set "T_SHORT=%RKIT_T_SHORT%"
if defined RKIT_T_PUSH set "T_PUSH=%RKIT_T_PUSH%"
if defined RKIT_T_STAGE set "T_STAGE=%RKIT_T_STAGE%"
if exist "%TMP%\failed.txt" del /q "%TMP%\failed.txt"
if exist "%TMP%\payload.tgz" del /q "%TMP%\payload.tgz"
if exist "%TMP%\kit-params.sh" del /q "%TMP%\kit-params.sh"

echo ==============================================================
echo  reclaim-tizen24-tv - Samsung UE32K5502 (Tizen 2.4, 16_HAWKM_FHD)
echo  tested on: UE32K5502AKXXH / software version 1260 (T-HKMFKDEUC-1260.1)
echo  Windows script tested on Windows 11 Pro (2026-12-28); macOS is the reference platform
echo ==============================================================

rem ---------- 0. dependencies ----------
where curl.exe >nul 2>&1
if errorlevel 1 (
  echo [ERROR] curl.exe not found. Install curl ^(Windows 10 1803+ includes it^), then re-run.
  goto :fail
)
if defined SDB_BIN if exist "%SDB_BIN%" set "SDB=%SDB_BIN%"
if not defined SDB for /f "delims=" %%i in ('where sdb.exe 2^>nul') do if not defined SDB set "SDB=%%i"
if not defined SDB if exist "%USERPROFILE%\tizen-studio\tools\sdb.exe" set "SDB=%USERPROFILE%\tizen-studio\tools\sdb.exe"
if not defined SDB (
  echo.
  echo sdb.exe ^(Tizen Smart Development Bridge^) not found.
  echo sdb.exe comes with the Tizen Studio CLI ^(web-cli, ~295 MB^); the kit uses only the sdb.exe binary from it
  echo ^(signing is done by the kit's own script, no Tizen Studio needed^). Or set SDB_BIN=C:\path\to\sdb.exe.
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

rem ---------- 1. TV API ----------
rem the TV is not trusted: one line of plain text per value, digits (and dots) for developerMode and developerIP
echo.
echo == 1. Checking TV at http://%TV_IP%:8001/api/v2/
if exist "%TMP%\api.txt" del /q "%TMP%\api.txt"
powershell -NoProfile -Command "try { $d=(Invoke-RestMethod -UseBasicParsing -TimeoutSec 6 'http://%TV_IP%:8001/api/v2/').device; $m=[string]$d.developerMode; if ($m -notmatch '^[0-9]+\z') { $m='' }; $i=[string]$d.developerIP; if ($i -notmatch '^[0-9.]+\z') { $i='' }; ('MODEL='+$d.model),('MODNAME='+$d.modelName),('DEVMODE='+$m),('DEV_IP='+$i),('COUNTRY='+$d.countryCode) | ForEach-Object { $_ -replace '[^ -~]','' } } catch { }" < nul > "%TMP%\api.txt" 2>nul
for /f "usebackq tokens=1,* delims==" %%a in ("%TMP%\api.txt") do for %%n in (MODEL MODNAME DEVMODE DEV_IP COUNTRY) do if "%%a"=="%%n" set "%%n=%%b"
if not defined MODEL (
  echo [ERROR] No response from http://%TV_IP%:8001/api/v2/ - is the TV on? same network? correct IP?
  goto :fail
)
echo   OK TV API reachable
echo   TV: modelName=!MODNAME! model=!MODEL! country=!COUNTRY! developerMode=!DEVMODE! developerIP=!DEV_IP!
if not defined DEV_IP echo   ^^! the TV sent no usable developerIP
if not "!MODEL!"=="16_HAWKM_FHD" (
  echo   ^^! WARNING: untested model/firmware: !MODEL! ^(the kit was tested only on UE32K5502 / 16_HAWKM_FHD / T-HKMFKDEUC-1260.1^).
  echo   ^^! Each step verifies the TV's files first ^(MD5^) and skips itself when they differ, so nothing is overwritten blindly.
  set "ANS="
  set /p "ANS=Continue anyway with this untested model? [y/N]: "
  if /i not "!ANS!"=="y" goto :abort
)
if not "%DEVMODE%"=="1" (
  echo.
  echo   Developer Mode is OFF on the TV. Two ways to enable it ^(README.md section 3^):
  echo     A^) Service menu ^(Hyper UART^) - how the test TV was enabled, works even if Apps is blocked:
  echo        - TV in standby, remote: INFO -^> MENU -^> MUTE -^> POWER ^(alt: MUTE -^> 1 -^> 8 -^> 2 -^> POWER^)
  echo        - Control -^> Sub Option -^> Hyper UART = AT-HUB 1 ^(our TV; the TV stores HyperUART number 6 -^> developerIP 192.168.250.6^)
  echo          Other Hyper UART choices ^(numbers 1..10^) are expected to work the same way ^(only AT-HUB 1 was tested; it stores number 6^)
  echo        - the TV sets developerIP 192.168.250.N and starts sdbd; give this PC that address ^(+ router static route 192.168.250.0/24 -^> %PC_IP%^), run again
  echo     B^) Standard: Apps -^> 1-2-3-4-5 -^> Developer Mode ON -^> Host PC IP = this computer -^> unplug the TV from the mains and plug it in again
  goto :fail
)
echo   OK developerMode=1

rem ---------- 2. sdb connection ----------
echo.
echo == 2. Connecting sdb
call :sdb "%TMP%\conn.txt" %T_SHORT% "sdb connect" connect %TV_IP%:26101
if "!SDB_RC!"=="124" >> "%TMP%\conn.txt" echo failed: time limit
findstr /i /c:"failed" "%TMP%\conn.txt" >nul
if errorlevel 1 set "SERIAL=%TV_IP%:26101"
if not defined SERIAL (
  rem Also accept a relay the user already started on 127.0.0.1:26199 (e.g. on another machine).
  call :try_relay
  if not errorlevel 1 set "SERIAL=127.0.0.1:26199"
)
if not defined SERIAL (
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
    echo   ^^! ^(the kit itself does not need Administrator rights; only that one-time alias does^)
  )
)
if not defined SERIAL (
  echo   ^^! The TV only accepts connections whose source address equals developerIP=%DEV_IP%.
  echo   ^^! If %DEV_IP% is an alias on this PC, add a static route on the router: 192.168.250.0/24 ^(or %DEV_IP%/32^) -^> this computer's LAN IP.
  echo [ERROR] Cannot connect via sdb. Set Developer Mode -^> Host PC IP ^(to this PC's IP^), unplug the TV from the mains and plug it in again, or check port 26101.
  goto :fail
)
echo   OK sdb serial: %SERIAL%

echo.
echo == 3. Root shell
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

rem ---------- questions BEFORE anything is patched ----------
echo.
echo == 4. What should be patched? ^(answer y only for the problems you actually see on the TV^)
set "DO_TC="
set "DO_PANEL="
set "DO_TRUST="
set "DO_FS="
set "DO_BOOT="
set "DO_DEBL="
set "DO_EXTDEBL="
set "DO_STREMIOK="
set "DO_MEDIA="
set "DO_INET="
call :ask "Terms & Conditions: is the TV stuck on the Terms & Conditions screen (error 2014506-1)? Patch the T&C database?"
if not errorlevel 1 set "DO_TC=1"
call :ask "Apps panel: does it stay on loading / show no apps / remote keys do nothing? Patch the Apps panel?"
if not errorlevel 1 set "DO_PANEL=1"
call :ask "Certificate errors: installing apps fails with 'invalid certification' or 118/120, or apps fail HTTPS? Apply the certificate trust store + CA update?"
if not errorlevel 1 set "DO_TRUST=1"
call :ask "Startup popups: do one or two 'cannot connect to Samsung' popups appear at boot? Suppress them?"
if not errorlevel 1 set "DO_FS=1"
call :ask "Install StremioK (Stremio client)? (downloads the upstream package, verifies sha256, re-signs it locally and installs it)"
if not errorlevel 1 set "DO_STREMIOK=1"
call :ask "Install Tizen 2.4 Media Player (local/USB player)? (downloads the upstream package, verifies sha256, re-signs it locally and installs it)"
if not errorlevel 1 set "DO_MEDIA=1"
call :ask "Install inet-speed (internet speed / DNS test)? (downloads the upstream package, verifies sha256, re-signs it locally and installs it)"
if not errorlevel 1 set "DO_INET=1"
if defined DO_STREMIOK goto :q_trust_for_apps
if defined DO_MEDIA goto :q_trust_for_apps
if defined DO_INET goto :q_trust_for_apps
goto :q_after_apps
:q_trust_for_apps
if defined DO_TRUST goto :q_after_apps
echo   ^^! Installing apps needs the certificate trust fix: it adds the kit's own root certificate to the TV ^(the apps are signed locally with it^).
call :ask "Apply the certificate trust store + CA update now (required for apps)?"
if not errorlevel 1 set "DO_TRUST=1"
if errorlevel 1 (
  echo   ^^! apps skipped: they need the certificate trust fix
  set "DO_STREMIOK="
  set "DO_MEDIA="
  set "DO_INET="
)
:q_after_apps
call :ask "Extended debloat watcher: also stop telemetry/auto-update/logging services and drop the YouTube/Netflix boot preloads (~250 MB RAM; runs ~170 s each boot; needs the boot hook)?"
if not errorlevel 1 set "DO_EXTDEBL=1"
if defined DO_TRUST goto :q_boot
if defined DO_FS goto :q_boot
if defined DO_EXTDEBL goto :q_boot
goto :q_debloat
:q_boot
call :ask "Keep those fixes after every reboot (boot hook in /opt/etc/parseinfo.sh)?"
if not errorlevel 1 set "DO_BOOT=1"
if defined DO_EXTDEBL if not defined DO_BOOT echo   ^^! Extended debloat will run once now; choose the boot hook when re-running to keep it active after reboot.
:q_debloat
call :ask "Debloat & cleanup / speedup: remove the leftover FreeMyTVio test app (if any) and stop the save_error_log CPU hog?"
if not errorlevel 1 set "DO_DEBL=1"

rem ---------- country (only when T&C are patched) ----------
set "API_CC=!COUNTRY!"
set "COUNTRY="
set "NEED_PAYLOAD="
if defined DO_TC goto :ask_country
goto :after_country
:ask_country
echo.
echo == 5. Country for Terms ^& Conditions
set "DEF_CC=!API_CC!"
if not defined API_CC set "API_CC=unknown"
if not defined DEF_CC set "DEF_CC=RO"
echo TV country code ^(from /api/v2^): !API_CC!
set /p "COUNTRY=ISO alpha-2 country code for Terms & Conditions / region [!DEF_CC!]: "
if not defined COUNTRY set "COUNTRY=!DEF_CC!"
powershell -NoProfile -Command "if (-not ((Get-Content -LiteralPath '%PAYLOAD%\iso-codes.txt') -ccontains $env:COUNTRY)) { exit 1 }" < nul 2>nul
if errorlevel 1 (
  echo [ERROR] Invalid ISO country code: !COUNTRY!
  goto :fail
)
echo   OK country: %COUNTRY%
:after_country
if defined DO_TC set "NEED_PAYLOAD=1"
if defined DO_PANEL set "NEED_PAYLOAD=1"
if defined DO_TRUST set "NEED_PAYLOAD=1"
if defined DO_FS set "NEED_PAYLOAD=1"
if defined DO_BOOT set "NEED_PAYLOAD=1"
if defined DO_EXTDEBL set "NEED_PAYLOAD=1"
if defined DO_STREMIOK set "NEED_PAYLOAD=1"
if defined DO_MEDIA set "NEED_PAYLOAD=1"
if defined DO_INET set "NEED_PAYLOAD=1"

if not defined NEED_PAYLOAD goto :after_payload
rem ---------- payload ----------
echo.
echo == 6. Uploading payload to the TV
where tar.exe >nul 2>&1
if errorlevel 1 (
  echo [ERROR] tar.exe not found ^(Windows 10 1803+ includes it^).
  goto :fail
)
pushd "%PAYLOAD%"
tar.exe --exclude=.DS_Store --exclude=._* -czf "%TMP%\payload.tgz" .
set "TAR_RC=!errorlevel!"
popd
if not "!TAR_RC!"=="0" (
  echo [ERROR] tar payload failed
  goto :fail
)
call :sdb nul %T_PUSH% "push /tmp/kit-payload.tgz" -s %SERIAL% push "%TMP%\payload.tgz" /tmp/kit-payload.tgz
if errorlevel 1 (
  echo [ERROR] push payload failed
  goto :fail
)
call :stage 01-extract.sh "payload extract"
if errorlevel 1 (
  echo [ERROR] payload extract failed on the TV; nothing was patched
  goto :fail
)
rem the TV runs kit-params.sh as shell code: only plain model names go into it
powershell -NoProfile -Command "$m = $env:MODEL; if ($m -cnotmatch '^[A-Za-z0-9_.-]+\z') { $m = '' }; [IO.File]::WriteAllText($env:TMP + '\kit-params.sh', ('COUNTRY=' + $env:COUNTRY + [char]10 + 'MODEL=' + $m + [char]10)); if (-not $m) { exit 3 }" < nul
if errorlevel 3 echo   ^^! the model name from the TV has unexpected characters; the TV's own value is used
if not exist "%TMP%\kit-params.sh" (
  echo [ERROR] could not write kit-params.sh
  goto :fail
)
call :sdb nul %T_PUSH% "push /tmp/kit-params.sh" -s %SERIAL% push "%TMP%\kit-params.sh" /tmp/kit-params.sh
if errorlevel 1 (
  echo [ERROR] push params failed
  goto :fail
)
:after_payload

rem ---------- selected steps ----------
if not defined DO_TC goto :skip_tc
echo.
echo == 7. Terms ^& Conditions ^(HDC DB + vconf^)
call :stage 02-tc.sh "T and C"
:skip_tc
if not defined DO_PANEL goto :skip_panel
echo.
echo == 8. Apps panel patch
call :stage 03-panel.sh "panel patch"
:skip_panel
if not defined DO_TRUST goto :skip_trust
echo.
echo == 9. Certificate trust store + CA update ^(OS + browser CA bundles, add-only^)
call :stage 04-trust.sh "trust store + CA"
:skip_trust
if not defined DO_FS goto :skip_fs
echo.
echo == 10. Startup popup suppression
call :stage 05-firstscreen.sh "firstscreen popups"
:skip_fs
if not defined DO_BOOT goto :skip_boot
echo.
echo == 11. Boot hook ^(persist after reboot^)
call :stage 06-boothook.sh "boot hook"
:skip_boot

rem ---------- optional apps ----------
if not defined DO_STREMIOK goto :skip_app1
call :install_app "StremioK" "https://github.com/Apps2Samsung/tizen-community-packages/releases/download/community-1341/StremioK.wgt" "0c65585d4f33c24c2ab3d86f070b62373aad2cd0642b13430a52767653c618d2" ws_StremioK01.sql 10-app-StremioK01.sh "%APP_STREMIOK_VER%"
:skip_app1
if not defined DO_MEDIA goto :skip_app2
call :install_app "Tizen 2.4 Media Player" "https://github.com/Apps2Samsung/tizen-community-packages/releases/download/community-1314/Tizen24MediaPlayer.wgt" "38998474261ed63ef1aee7176fca261c25487bab1afdea2914bb0ec3edceee4b" ws_Tzn24MedPl.sql 11-app-Tzn24MedPl.sh "%APP_MEDIA_VER%"
:skip_app2
if not defined DO_INET goto :skip_app3
call :install_app "inet-speed" "https://github.com/Apps2Samsung/tizen-community-packages/releases/download/community-1266/inet-speed-old-tizen.wgt" "4a39687fcf57f417e3e259d41f5975b09e16102346f26ef173015a2c16d1e463" ws_InetSpd001.sql 12-app-InetSpd001.sh "%APP_INET_VER%"
:skip_app3

if not defined DO_DEBL goto :skip_debl
echo.
echo == 12. Debloat ^& speedup
call :stage 07-debloat.sh "debloat"
:skip_debl
if not defined DO_EXTDEBL goto :skip_extdebl
echo.
echo == 12b. Extended debloat watcher
call :stage 07b-debloat-extended.sh "extended debloat"
:skip_extdebl

rem ---------- final verification ----------
echo.
echo == Final verification ^(read-only^)
call :stage 08-verify.sh "verification"

echo.
echo == Cleanup ^(TV temp files^)
call :stage 09-cleanup.sh "cleanup (TV temp files)"

echo.
if exist "%TMP%\failed.txt" (echo == Finished with errors.) else echo == Done.
echo   - The TV can stay with Developer Mode ON ^(needed for sdb/root^).
echo   - On every boot ^(if the boot hook was installed^), boot-fix.sh ^(via /opt/etc/parseinfo.sh^) re-applies the mounts, deletes the journals, stops save_error_log and starts the debloat watcher if installed.
echo   - To restart the TV ^(the boot hook runs again^), unplug it from the mains, wait 10 seconds and plug it in. The remote power key ^(KEY_POWER^) only switches standby on and off. `systemctl reboot` turns the TV off and it does not start again by itself.
echo   - Backup/restore of modified files: /opt/backup/tv-root-kit/ ^(on the TV^). Details: README.md
echo   - To undo: run undo.bat ^(Windows^) or undo.sh ^(macOS/Linux^).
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

:install_app
rem %1 label, %2 url, %3 sha256, %4 sql file, %5 stage script, %6 pinned version
echo.
echo == App: %~1
rem ask before a different installed version is replaced
type "%STAGES%\%~5" > "%TMP%\app-ver.sh"
type "%STAGES%\app-version.sh" >> "%TMP%\app-ver.sh"
call :stage_file "%TMP%\app-ver.sh" "version check %~5"
if errorlevel 1 goto :app_noread
set "APPVER="
powershell -NoProfile -Command "$m = Select-String -LiteralPath ($env:TMP + '\rk_out.txt') -Pattern '^KIT_APPVER=(\S+)'; if ($m) { $m[-1].Matches[0].Groups[1].Value }" < nul > "%TMP%\app.ver"
set /p APPVER=<"%TMP%\app.ver"
if not defined APPVER goto :app_noread
if "!APPVER!"=="absent" goto :app_download
if "!APPVER!"=="%~6" goto :app_download
if "!APPVER!"=="unknown" (
  echo   ^^! %~1 is already on the TV, but its version could not be read. This kit installs version %~6.
) else (
  echo   ^^! %~1 version !APPVER! is on the TV. This kit installs version %~6.
)
call :ask "Replace the installed app?"
if not errorlevel 1 goto :app_download
echo   ^^! %~1 skipped: the installed app is left as it is
exit /b 0
:app_noread
echo   ^^! could not read the installed version of %~1 - not installed
goto :app_fail
:app_download
echo   Downloading the upstream package ^(pinned release URL^)...
curl.exe --fail -L -s -S -o "%TMP%\app.wgt" "%~2"
if errorlevel 1 (
  echo   ^^! download failed
  goto :app_fail
)
powershell -NoProfile -Command "(Get-FileHash -Algorithm SHA256 -LiteralPath '%TMP%\app.wgt').Hash.ToLower()" < nul > "%TMP%\app.sha" 2>nul
set "GOT="
set /p GOT=<"%TMP%\app.sha"
if /i not "!GOT!"=="%~3" (
  echo   ^^! SHA-256 mismatch ^(got !GOT!^) - NOT installing
  goto :app_fail
)
echo   OK upstream package downloaded, sha256 verified
if not defined PY (
  for /f "delims=" %%i in ('where python 2^>nul') do (
    echo %%i | findstr /i /c:"\WindowsApps\" >nul
    if errorlevel 1 if not defined PY set "PY=%%i"
  )
)
if not defined PY (
  where py >nul 2>&1
  if not errorlevel 1 set "PY=py -3"
)
if not defined PY (
  echo   ^^! python3 not found - needed to sign the app; install Python 3 and re-run
  goto :app_fail
)
echo   The upstream package is unsigned; signing it locally with the kit's certificate ^(SHA-256^)...
%PY% "%KIT%\tools\sign-wgt.py" --wgt "%TMP%\app.wgt" --out "%TMP%\signed.wgt"
if errorlevel 1 (
  echo   ^^! signing failed - not installed
  goto :app_fail
)
echo   OK signed
call :sdb nul %T_PUSH% "push /tmp/kit-app.wgt" -s %SERIAL% push "%TMP%\signed.wgt" /tmp/kit-app.wgt
if errorlevel 1 goto :app_fail
call :sdb nul %T_PUSH% "push /tmp/kit-app.sql" -s %SERIAL% push "%PAYLOAD%\sql\%~4" /tmp/kit-app.sql
if errorlevel 1 goto :app_fail
type "%STAGES%\%~5" > "%TMP%\app-stage.sh"
type "%STAGES%\app-install-common.sh" >> "%TMP%\app-stage.sh"
call :stage_file "%TMP%\app-stage.sh" "%~5"
if errorlevel 1 goto :app_fail
exit /b 0
:app_fail
call :note_fail "app: %~1"
exit /b 1

:abort
call :cleanup
echo Aborted.
exit /b 1

:fail
call :cleanup
echo.
echo FAILED.
exit /b 1
