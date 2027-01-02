# Run sdb with a time limit, for the :sdb subroutine of install.bat and undo.bat.
# Arguments: output file (used only by the caller), limit in seconds, step name, then the sdb arguments.
# The sdb path is in the environment variable SDB. sdb writes directly to the output of this script.
# The exit code is that of sdb, or 124 when the limit ended it (the same as in install.sh).
# No param() block: PowerShell would take "-s" as one of its own parameters.
$ErrorActionPreference = 'Stop'
$info = New-Object System.Diagnostics.ProcessStartInfo
$info.FileName = $env:SDB
$info.Arguments = ($args[3..($args.Count - 1)] | ForEach-Object { '"' + $_ + '"' }) -join ' '
$info.UseShellExecute = $false
$p = [System.Diagnostics.Process]::Start($info)
if ($p.WaitForExit(1000 * [int]$args[1])) { exit $p.ExitCode }
try { $p.Kill() } catch { }
exit 124
