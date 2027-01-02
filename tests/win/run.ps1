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

$api = Start-Job {
  $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 8001)
  $l.Start()
  $body = '{"device":{"model":"16_HAWKM_FHD","modelName":"UE32K5502","developerMode":"1","developerIP":"127.0.0.1","countryCode":"RO"}}'
  while ($true) {
    if (-not $l.Pending()) { Start-Sleep -Milliseconds 50; continue }
    $c = $l.AcceptTcpClient(); $s = $c.GetStream()
    $buf = New-Object byte[] 4096; [void]$s.Read($buf, 0, $buf.Length)
    $r = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: application/json`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n$body")
    $s.Write($r, 0, $r.Length); $c.Close()
  }
}
Start-Sleep -Seconds 3

$env:SDB_BIN = "$work\sdb.exe"; $env:TV_IP = '127.0.0.1'; $env:PC_IP = '127.0.0.1'; $env:FAKE_DIR = $work
$script:bad = 0

function Listening { [bool]([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq 26199 }) }

function Run($name, $bat, $answers, $vars) {
  Write-Host "== $name"
  Remove-Item "$work\calls.log", "$work\pushed-*" -ErrorAction SilentlyContinue
  $env:FAKE_FAIL_STAGES = ''; $env:FAKE_APPVER = ''; $env:FAKE_NO_DIRECT = ''; $env:FAKE_FAIL_PUSH = ''
  foreach ($k in $vars.Keys) { Set-Item "env:$k" $vars[$k] }
  Set-Content -Path "$work\answers.txt" -Value $answers -Encoding ASCII
  # /s makes cmd strip only the outer quotes; WaitForExit waits for cmd alone, not for a leaked relay
  $line = "`"$kit\$bat`" < `"$work\answers.txt`" > `"$work\out.txt`" 2>&1"
  $p = Start-Process cmd.exe -ArgumentList "/s /c `"$line`"" -NoNewWindow -PassThru
  $null = $p.Handle; $p.WaitForExit()
  $script:code = $p.ExitCode
  $script:out = [IO.File]::ReadAllText("$work\out.txt")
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

Stop-Job $api; Remove-Job $api
if ($script:bad) { Write-Host "$($script:bad) check(s) failed. Files kept in $work"; exit 1 }
Write-Host 'All Windows checks passed.'
Remove-Item -Recurse -Force $work
exit 0
