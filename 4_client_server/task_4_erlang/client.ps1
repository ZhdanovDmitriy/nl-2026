param([string]$Server = '127.0.0.1', [int]$Port = 5004)
$client = New-Object Net.Sockets.TcpClient($Server, $Port)
$stream = $client.GetStream()
$reader = New-Object IO.StreamReader($stream)
$writer = New-Object IO.StreamWriter($stream)
$writer.AutoFlush = $true

$first = $reader.ReadLine()
"Sentence: $first"
$writer.WriteLine($first.Substring(9))
"Result:   $($reader.ReadLine())"

$second = $reader.ReadLine()
"Sentence: $second"
$writer.WriteLine('too short')
"Result:   $($reader.ReadLine())"

$third = $reader.ReadLine()
"Sentence: $third"
$writer.WriteLine('QUIT')
"Summary:  $($reader.ReadLine())"

$client.Close()
