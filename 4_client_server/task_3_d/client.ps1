param([string]$Server = '127.0.0.1', [int]$Port = 5003)
$udp = New-Object Net.Sockets.UdpClient
$udp.Client.ReceiveTimeout = 3000
$target = New-Object Net.IPEndPoint([Net.IPAddress]::Parse($Server), $Port)

foreach ($colors in 'brown black red gold', 'red red orange silver', 'pink black red gold') {
    $bytes = [Text.Encoding]::ASCII.GetBytes($colors)
    $udp.Send($bytes, $bytes.Length, $target) | Out-Null
    $from = New-Object Net.IPEndPoint([Net.IPAddress]::Any, 0)
    $reply = $udp.Receive([ref]$from)
    '{0} -> {1}' -f $colors, [Text.Encoding]::ASCII.GetString($reply)
}

$udp.Close()
