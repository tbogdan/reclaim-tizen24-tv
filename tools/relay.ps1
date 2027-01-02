param(
  [int]$ListenPort = 26199,
  [Parameter(Mandatory=$true)][string]$TvIp,
  [int]$TvPort = 26101,
  [Parameter(Mandatory=$true)][string]$SourceIp,
  [int]$ParentId = 0
)
# Tiny TCP relay: sdb connects to 127.0.0.1:ListenPort; outgoing connection uses SourceIp
# (must be the "Host PC IP" configured in the TV's Developer Mode).
# With -ParentId (set by install.bat and undo.bat) the relay stops when that process ends, for example
# because its window was closed. Without it, the relay runs until it is stopped.
$parent = $null
if ($ParentId) {
  $parent = Get-Process -Id $ParentId -ErrorAction SilentlyContinue
  if (-not $parent) { exit 1 }
  $null = $parent.Handle # an open handle: the process id cannot be given to another process
}
function Exit-WithParent { if ($parent -and $parent.HasExited) { exit 0 } }
$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $ListenPort)
$listener.Start()
Write-Output ("relay listening on 127.0.0.1:" + $ListenPort + " -> " + $TvIp + ":" + $TvPort + " (source " + $SourceIp + ")")
while ($true) {
  while (-not $listener.Pending()) { Exit-WithParent; Start-Sleep -Milliseconds 50 }
  $client = $listener.AcceptTcpClient()
  try {
    $endpoint = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Parse($SourceIp), 0)
    $out = New-Object System.Net.Sockets.TcpClient($endpoint)
    $out.Connect($TvIp, $TvPort)
    $a = $client.GetStream()
    $b = $out.GetStream()
    $t1 = $a.CopyToAsync($b)
    $t2 = $b.CopyToAsync($a)
    while (-not ($t1.IsCompleted -and $t2.IsCompleted)) { Exit-WithParent; Start-Sleep -Milliseconds 20 }
    try { $out.Close() } catch { }
  } catch { }
  try { $client.Close() } catch { }
}
