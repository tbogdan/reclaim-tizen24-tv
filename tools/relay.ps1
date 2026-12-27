param(
  [int]$ListenPort = 26199,
  [Parameter(Mandatory=$true)][string]$TvIp,
  [int]$TvPort = 26101,
  [Parameter(Mandatory=$true)][string]$SourceIp
)
# Tiny TCP relay: sdb connects to 127.0.0.1:ListenPort; outgoing connection uses SourceIp
# (must be the "Host PC IP" configured in the TV's Developer Mode).
$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $ListenPort)
$listener.Start()
Write-Output ("relay listening on 127.0.0.1:" + $ListenPort + " -> " + $TvIp + ":" + $TvPort + " (source " + $SourceIp + ")")
while ($true) {
  $client = $listener.AcceptTcpClient()
  try {
    $endpoint = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Parse($SourceIp), 0)
    $out = New-Object System.Net.Sockets.TcpClient($endpoint)
    $out.Connect($TvIp, $TvPort)
    $a = $client.GetStream()
    $b = $out.GetStream()
    $t1 = $a.CopyToAsync($b)
    $t2 = $b.CopyToAsync($a)
    while (-not ($t1.IsCompleted -and $t2.IsCompleted)) { Start-Sleep -Milliseconds 20 }
    try { $out.Close() } catch { }
  } catch { }
  try { $client.Close() } catch { }
}
