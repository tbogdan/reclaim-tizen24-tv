# Behavior tests for install.bat / undo.bat with a fake sdb.exe and a fake TV API. No TV, no real sdb.
# Run:  powershell -NoProfile -ExecutionPolicy Bypass -File tests\win\run.ps1
# Needs free TCP ports 8001 and 26199.
$ErrorActionPreference = 'Stop'
$kit = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$work = Join-Path $env:TEMP ('kit-wintest-' + $PID)
New-Item -ItemType Directory -Force $work | Out-Null
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
& $csc /nologo "/out:$work\sdb.exe" (Join-Path $PSScriptRoot 'fake-sdb.cs')
if ($LASTEXITCODE -ne 0) { throw 'could not compile the fake sdb' }

$env:FAKE_MODEL_FILE = "$work\model.txt"; $env:FAKE_API_FILE = "$work\api.json"
$api = Start-Job {
  $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 8001)
  $l.Start()
  $json = '{"device":{"model":"@MODEL@","modelName":"UE32K5502","developerMode":"1","developerIP":"127.0.0.1","countryCode":"DE"}}'
  while ($true) {
    if (-not $l.Pending()) { Start-Sleep -Milliseconds 50; continue }
    $c = $l.AcceptTcpClient(); $s = $c.GetStream()
    $buf = New-Object byte[] 4096; [void]$s.Read($buf, 0, $buf.Length)
    $model = if (Test-Path $env:FAKE_MODEL_FILE) { [IO.File]::ReadAllText($env:FAKE_MODEL_FILE) } else { '16_HAWKM_FHD' }
    $body = if (Test-Path $env:FAKE_API_FILE) { [IO.File]::ReadAllText($env:FAKE_API_FILE) } else { $json.Replace('@MODEL@', $model) }
    $r = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: application/json`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n$body")
    $s.Write($r, 0, $r.Length); $c.Close()
  }
}
Start-Sleep -Seconds 3

$env:SDB_BIN = "$work\sdb.exe"; $env:TV_IP = '127.0.0.1'; $env:PC_IP = '127.0.0.1'; $env:FAKE_DIR = $work
$script:bad = 0; $script:whileRunning = $null

function Listening { [bool]([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq 26199 }) }

function Run($name, $bat, $answers, $vars, $model, $apiJson) {
  Write-Host "== $name"
  Remove-Item "$work\calls.log", "$work\pushed-*", "$work\hang.pid", "$work\model.txt", "$work\api.json" -ErrorAction SilentlyContinue
  $env:FAKE_FAIL_STAGES = ''; $env:FAKE_APPVER = ''; $env:FAKE_NO_DIRECT = ''; $env:FAKE_FAIL_PUSH = ''; $env:FAKE_HANG = ''
  $env:RKIT_T_SHORT = ''; $env:RKIT_T_STAGE = ''
  if ($model) { [IO.File]::WriteAllText("$work\model.txt", $model) }
  if ($apiJson) { [IO.File]::WriteAllText("$work\api.json", $apiJson) }
  foreach ($k in $vars.Keys) { Set-Item "env:$k" $vars[$k] }
  Set-Content -Path "$work\answers.txt" -Value $answers -Encoding ASCII
  # /s makes cmd strip only the outer quotes; WaitForExit waits for cmd alone, not for a leaked relay
  $line = "`"$kit\$bat`" < `"$work\answers.txt`" > `"$work\out.txt`" 2>&1"
  $p = Start-Process cmd.exe -ArgumentList "/s /c `"$line`"" -NoNewWindow -PassThru
  $null = $p.Handle
  if ($script:whileRunning) { & $script:whileRunning $p }
  $p.WaitForExit()
  $script:code = $p.ExitCode
  # a process that outlives a killed script can still have the file open
  $f = New-Object IO.StreamReader([IO.File]::Open("$work\out.txt", 'Open', 'Read', 'ReadWrite'))
  $script:out = $f.ReadToEnd(); $f.Close()
  $script:calls = if (Test-Path "$work\calls.log") { @(Get-Content "$work\calls.log") } else { @() }
}
function Check($what, $ok) {
  if ($ok) { Write-Host "  ok   $what" } else { $script:bad++; Write-Host "  FAIL $what (exit $script:code, output: $work\out-$script:bad.txt)"; Copy-Item "$work\out.txt" "$work\out-$script:bad.txt" -Force }
}
function Out($t) { $script:out.Contains($t) }
# the pushed stage is backup-common.sh plus the stage file, byte for byte, under the stage's own name
function Joined($n) {
  $want = [IO.File]::ReadAllText("$kit\payload\stages\backup-common.sh") + [IO.File]::ReadAllText("$kit\payload\stages\$n")
  (Test-Path "$work\pushed-$n") -and ([IO.File]::ReadAllText("$work\pushed-$n") -ceq $want) -and -not $want.Contains("`r")
}
function Params($t) { (Test-Path "$work\pushed-kit-params.sh") -and ([IO.File]::ReadAllText("$work\pushed-kit-params.sh") -ceq $t) }
function HungCallGone { (Test-Path "$work\hang.pid") -and -not (Get-Process -Id ([IO.File]::ReadAllText("$work\hang.pid")) -ErrorAction SilentlyContinue) }
function PushedCa { [bool]($script:calls | Where-Object { $_.EndsWith(' /tmp/kit-ca-certificate.crt') }) }
function Called($t) { $script:calls -contains $t }

# install.bat questions: TC, panel, trust, popups, StremioK, media, inet, [trust for apps], extended debloat, [boot hook], debloat
$panel = 'n','y','n','n','n','n','n','n','n'
$app = 'n','n','n','n','y','n','n','y','n','n','n'
# undo.bat: nine questions
$undo = 'y','n','n','n','n','n','n','n','n'

Run 'all steps pass' 'install.bat' $panel @{}
Check 'exit 0' ($code -eq 0); Check 'Done' (Out '== Done.'); Check 'panel stage ran' (Called 'stage 03-panel.sh')
Check '00-id output printed once' ([regex]::Matches($out, 'uid=0\(root\)').Count -eq 1)
Check 'stages have the shared functions' ((Joined '00-id.sh') -and (Joined '03-panel.sh') -and (Joined '09-cleanup.sh'))
Run 'one stage fails' 'install.bat' $panel @{ FAKE_FAIL_STAGES = '03-panel.sh' }
Check 'exit 1' ($code -eq 1); Check 'no plain Done' (-not (Out '== Done.')); Check 'listed' (Out '- panel patch')
Run 'verification and cleanup fail' 'install.bat' $panel @{ FAKE_FAIL_STAGES = '08-verify.sh,09-cleanup.sh' }
Check 'exit 1' ($code -eq 1); Check 'verification listed' (Out '- verification'); Check 'cleanup listed' (Out '- cleanup (TV temp files)')
Run 'payload extract fails' 'install.bat' $panel @{ FAKE_FAIL_STAGES = '01-extract.sh' }
Check 'exit 1' ($code -eq 1); Check 'message' (Out 'payload extract failed'); Check 'nothing patched' (-not (Called 'stage 03-panel.sh'))
foreach ($f in '/tmp/kit-payload.tgz', '/tmp/kit-params.sh') {
  Run "push of $f fails" 'install.bat' $panel @{ FAKE_FAIL_PUSH = $f }
  Check 'exit 1' ($code -eq 1); Check 'error line' (Out '[ERROR] push'); Check 'nothing patched' (-not (Called 'stage 03-panel.sh'))
}
$tmp = Join-Path $env:TEMP 'reclaim-tizen24-tv'
New-Item -ItemType Directory -Force $tmp | Out-Null
foreach ($f in 'payload.tgz', 'kit-params.sh') { Set-Content -Path (Join-Path $tmp $f) -Value 'old' }
Run 'files from an earlier run are deleted' 'install.bat' @('n','n','n','n','n','n','n','n','n','n','n') @{}
Check 'old payload.tgz gone' (-not (Test-Path (Join-Path $tmp 'payload.tgz'))); Check 'old kit-params.sh gone' (-not (Test-Path (Join-Path $tmp 'kit-params.sh')))
Run 'other app version, answer No' 'install.bat' ($app + 'n') @{ FAKE_APPVER = '2.6.0' }
Check 'asks with both versions' ((Out '! StremioK version 2.6.0 is on the TV') -and (Out 'installs version 2.5.1')); Check 'skipped line' (Out '! StremioK skipped: the installed app is left as it is'); Check 'not installed' (-not (Called 'stage app-stage.sh'))
Check 'not downloaded' (-not (Out 'Downloading')); Check 'exit 0' ($code -eq 0)
Run 'unreadable app version, default No' 'install.bat' @('n','n','n','n','y','n','n','y','n','n','n','') @{ FAKE_APPVER = 'unknown' }
Check 'asks' (Out 'could not be read'); Check 'not installed' (-not (Called 'stage app-stage.sh')); Check 'exit 0' ($code -eq 0)
Run 'version check fails' 'install.bat' $app @{ FAKE_FAIL_STAGES = 'app-ver.sh' }
Check 'exit 1' ($code -eq 1); Check 'listed' (Out '- app: StremioK'); Check 'not installed' (-not (Called 'stage app-stage.sh'))

# time limits: the hung sdb call is ended, the script goes on, and the output says which step it was
foreach ($b in 'install.bat', 'undo.bat') {
  $st = if ($b -eq 'install.bat') { '03-panel.sh' } else { '23-undo-boothook.sh' }
  $ans = if ($b -eq 'install.bat') { $panel } else { $undo }
  Run "$b, a stage hangs" $b $ans @{ FAKE_HANG = $st; RKIT_T_STAGE = '4' }
  Check 'exit 1' ($code -eq 1); Check 'says what timed out' (Out "! timed out after 4 s: stage $st (it may still be running on the TV)")
  Check 'later stages ran' (Called 'stage 09-cleanup.sh'); Check 'sdb ended' (HungCallGone)
  Run "$b, connect hangs" $b $ans @{ FAKE_HANG = 'connect'; RKIT_T_SHORT = '5' }
  Check 'exit 0' ($code -eq 0); Check 'says what timed out' (Out '! timed out after 5 s: sdb connect'); Check 'not taken for a connection, relay used' (Out 'OK sdb serial: 127.0.0.1:26199')
  Check 'sdb ended' (HungCallGone); Start-Sleep 2; Check 'relay stopped' (-not (Listening))
}

# install.bat with T&C: the questions as above without trust, then the country
$tc = 'y','n','n','n','n','n','n','n','n'
Run 'default country' 'install.bat' ($tc + '') @{}
Check 'exit 0' ($code -eq 0); Check 'shows the country of the TV' (Out 'TV country code (from /api/v2): DE'); Check 'params' (Params "COUNTRY=DE`nMODEL=16_HAWKM_FHD`n")
Run 'other country' 'install.bat' ($tc + 'RO') @{}
Check 'exit 0' ($code -eq 0); Check 'params' (Params "COUNTRY=RO`nMODEL=16_HAWKM_FHD`n")
Run 'country in lower case' 'install.bat' ($tc + 'ro') @{}
Check 'exit 1' ($code -eq 1); Check 'message' (Out 'Invalid ISO country code: ro')
Run 'params without T&C' 'install.bat' $panel @{}
Check 'params' (Params "COUNTRY=`nMODEL=16_HAWKM_FHD`n")
foreach ($m in 'X; touch ran', 'X$(touch ran)', 'X`touch ran`', "X' touch ran '", 'X & echo RAN-ON-PC', 'X Y') {
  Run "model $m" 'install.bat' (@('y') + $panel) @{} $m
  Check 'exit 0' ($code -eq 0); Check 'not in the params' (Params "COUNTRY=`nMODEL=`n"); Check 'says so' (Out '! the model name from the TV has unexpected characters')
  Check 'did not run on this PC' (-not ($out -match '(?m)^RAN-ON-PC'))
}

# values from the TV API are data: none runs on this PC or sets another variable (the values below are JSON text)
function Api($name, $mode, $ip) { '{"device":{"model":"16_HAWKM_FHD","modelName":"' + $name + '","developerMode":"' + $mode + '","developerIP":"' + $ip + '","countryCode":"DE"}}' }
function NotRun { -not ($script:out -match '(?m)^RAN-ON-PC') }
foreach ($b in 'install.bat', 'undo.bat') {
  $ans = if ($b -eq 'install.bat') { $panel } else { $undo }
  Run "$b, command in developerIP" $b $ans @{ FAKE_NO_DIRECT = '1' } $null (Api 'UE32K5502' '1' '127.0.0.1 & echo RAN-ON-PC')
  Check 'exit 1' ($code -eq 1); Check 'did not run on this PC' (NotRun); Check 'says so' (Out '! the TV sent no usable developerIP'); Check 'no relay' (-not (Listening))
  # the second value closes the quotes of: if not "..."=="1"
  foreach ($m in '1 & echo RAN-ON-PC', '0\"==\"1\" echo RAN-ON-PC& rem \"') {
    Run "$b, command in developerMode: $m" $b $ans @{} $null (Api 'UE32K5502' $m '127.0.0.1')
    Check 'did not run on this PC' (NotRun)
    # only install.bat needs developerMode 1
    if ($b -eq 'install.bat') { Check 'exit 1' ($code -eq 1); Check 'taken as off' (Out 'Developer Mode is OFF') } else { Check 'exit 0' ($code -eq 0) }
  }
  foreach ($nl in '\n', '\r\n', '\r') {
    Run "$b, line break $nl and SDB= in a value" $b $ans @{} $null (Api "UE32K5502${nl}SDB=C:\\none\\x.exe" '1' '127.0.0.1')
    Check 'exit 0' ($code -eq 0); Check 'the real sdb is used' (Called 'stage 00-id.sh')
  }
}

Run 'own relay is stopped' 'install.bat' $panel @{ FAKE_NO_DIRECT = '1' }
Check 'used the relay' (Out 'OK sdb serial: 127.0.0.1:26199'); Check 'exit 0' ($code -eq 0); Start-Sleep 2
Check 'relay stopped' (-not (Listening)); Check 'disconnect is last' ($calls[-1] -eq 'disconnect 127.0.0.1:26199')
Run 'own relay, failed run' 'install.bat' $panel @{ FAKE_NO_DIRECT = '1'; FAKE_FAIL_STAGES = '03-panel.sh' }
Start-Sleep 2; Check 'exit 1' ($code -eq 1); Check 'relay stopped' (-not (Listening))

$mine = Start-Process powershell -PassThru -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$kit\tools\relay.ps1`" -ListenPort 26199 -TvIp 127.0.0.1 -TvPort 26101 -SourceIp 127.0.0.1"
Start-Sleep 3
Run 'relay started by the user stays' 'install.bat' $panel @{ FAKE_NO_DIRECT = '1' }
Check 'exit 0' ($code -eq 0); Check 'still listening' (Listening); Check 'no disconnect' (-not (Called 'disconnect 127.0.0.1:26199'))
Stop-Process -Id $mine.Id -Force

Run 'undo passes' 'undo.bat' $undo @{}
Check 'exit 0' ($code -eq 0); Check 'Done' (Out '== Done.')
Check '00-id output printed once' ([regex]::Matches($out, 'uid=0\(root\)').Count -eq 1)
Check 'stage has the shared functions' (Joined '23-undo-boothook.sh'); Check 'no CA file pushed' (-not (PushedCa))
Check 'question 6 text' (Out 'remove added CApath links and /opt/certfix (kept while the boot hook is installed)?')
Run 'undo stage fails' 'undo.bat' $undo @{ FAKE_FAIL_STAGES = '23-undo-boothook.sh' }
Check 'exit 1' ($code -eq 1); Check 'listed' (Out '- boot hook')
$undoDel = 'y','n','n','n','n','n','n','n','y'
Run 'undo with delete passes' 'undo.bat' $undoDel @{}
Check 'exit 0' ($code -eq 0); Check 'delete stage ran' (Called 'stage 26-undo-delete-kit.sh')
Check 'delete stage has the shared functions' (Joined '26-undo-delete-kit.sh'); Check 'CA file pushed for delete' (PushedCa)
Run 'undo trust' 'undo.bat' @('n','n','n','n','n','y','n','n','n') @{}
Check 'exit 0' ($code -eq 0); Check 'trust stage has the shared functions' (Joined '21-undo-trust.sh'); Check 'CA file pushed for trust' (PushedCa)
Run 'failed restore keeps the backups' 'undo.bat' $undoDel @{ FAKE_FAIL_STAGES = '23-undo-boothook.sh' }
Check 'exit 1' ($code -eq 1); Check 'delete stage not run' (-not (Called 'stage 26-undo-delete-kit.sh'))
Check 'says why' (Out '! Skipped: a restore failed'); Check 'listed' (Out '- delete kit')
Run 'undo with own relay' 'undo.bat' $undo @{ FAKE_NO_DIRECT = '1' }
Start-Sleep 2; Check 'exit 0' ($code -eq 0); Check 'relay stopped' (-not (Listening))

# the window is closed or the script is killed: its relay stops too
foreach ($b in 'install.bat', 'undo.bat') {
  $st = if ($b -eq 'install.bat') { '03-panel.sh' } else { '23-undo-boothook.sh' }
  $script:sawRelay = $false
  $script:whileRunning = {
    param($p)
    for ($i = 0; $i -lt 120 -and -not (Test-Path "$work\hang.pid"); $i++) { Start-Sleep -Milliseconds 500 }
    $script:sawRelay = Listening
    Stop-Process -Id $p.Id -Force
  }
  Run "$b is killed" $b $(if ($b -eq 'install.bat') { $panel } else { $undo }) @{ FAKE_NO_DIRECT = '1'; FAKE_HANG = $st; RKIT_T_STAGE = '20' }
  $script:whileRunning = $null
  Start-Sleep 3; Check 'the relay was running' $sawRelay; Check 'relay stopped' (-not (Listening))
  Start-Sleep 20; Check 'sdb ended' (HungCallGone) # its time limit still works without the script
}

Stop-Job $api; Remove-Job $api
if ($script:bad) { Write-Host "$($script:bad) check(s) failed. Files kept in $work"; exit 1 }
Write-Host 'All Windows checks passed.'
Remove-Item -Recurse -Force $work
exit 0
