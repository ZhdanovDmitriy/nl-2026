param([string]$Server = '127.0.0.1', [int]$Port = 5001)
$client = New-Object Net.Sockets.TcpClient($Server, $Port)
$stream = $client.GetStream()
$reader = New-Object IO.StreamReader($stream)
$writer = New-Object IO.StreamWriter($stream)
$writer.AutoFlush = $true

foreach ($point in '2 2', '5 5', '0 0', '-1 -1') {
    $writer.WriteLine($point)
    '{0} -> {1}' -f $point, $reader.ReadLine()
}

$writer.WriteLine('QUIT')
$client.Close()
