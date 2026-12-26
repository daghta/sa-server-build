param(
  [int] $Port = 12000,
  [string] $UserNo = ''
)

$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

function ToHex([byte[]] $b) { return (($b | ForEach-Object { $_.ToString('x2') }) -join '') }

function Send-Bytes($stream, [byte[]] $b, [string] $what) {
  Say ($what + ' out ' + $b.Length + ' bytes: ' + (ToHex $b))
  $stream.Write($b, 0, $b.Length)
  $stream.Flush()
}

function Read-Exact($stream, [int] $n, [string] $what) {
  $buf = New-Object byte[] $n
  $got = 0
  $deadline = (Get-Date).AddSeconds(8)
  while ($got -lt $n -and (Get-Date) -lt $deadline) {
    if ($stream.DataAvailable) {
      $r = $stream.Read($buf, $got, $n - $got)
      if ($r -le 0) { break }
      $got += $r
    } else {
      Start-Sleep -Milliseconds 100
    }
  }
  if ($got -eq 0) { Say ($what + ' in: NOTHING (timeout)'); return $null }
  $part = New-Object byte[] $got
  [Array]::Copy($buf, $part, $got)
  Say ($what + ' in ' + $got + ' bytes: ' + (ToHex $part))
  return $part
}

try {
  $pre = New-Object System.Net.Sockets.TcpClient
  $pre.Connect('127.0.0.1', $Port + 2)
  $ps = $pre.GetStream()
  $line = [System.Text.Encoding]::ASCII.GetBytes("PREAUTH $UserNo selftest`n")
  Say ('PREAUTH out: PREAUTH ' + $UserNo + ' selftest')
  $ps.Write($line, 0, $line.Length)
  $ps.Flush()
  Start-Sleep -Milliseconds 500
  $rb = New-Object byte[] 128
  $rn = 0
  if ($ps.DataAvailable) { $rn = $ps.Read($rb, 0, 128) }
  if ($rn -gt 0) { Say ('PREAUTH in: ' + [System.Text.Encoding]::ASCII.GetString($rb, 0, $rn).Trim()) }
  else { Say 'PREAUTH in: NOTHING (timeout)' }
  $pre.Close()
} catch { Say ('PREAUTH FAILED: ' + $_.Exception.Message) }

try {
  $c = New-Object System.Net.Sockets.TcpClient
  $c.Connect('127.0.0.1', $Port)
  $s = $c.GetStream()
  $s.ReadTimeout = 8000
  Say ('connected to 127.0.0.1:' + $Port)

  Send-Bytes $s ([byte[]]@(0x04,0x00,0x6F,0x00)) '111'
  $r112 = Read-Exact $s 36 '112'

  $b113 = New-Object byte[] 388
  $b113[0] = 0x84; $b113[1] = 0x01; $b113[2] = 0x71; $b113[3] = 0x00
  Send-Bytes $s $b113 '113'
  $r101 = Read-Exact $s 16 '101'

  $b687 = New-Object byte[] 52
  $b687[0] = 0x34; $b687[1] = 0x00; $b687[2] = 0xAF; $b687[3] = 0x02
  Send-Bytes $s $b687 '687'

  Start-Sleep -Milliseconds 800
  $all = @()
  while ($s.DataAvailable) {
    $tmp = New-Object byte[] 512
    $n = $s.Read($tmp, 0, 512)
    if ($n -le 0) { break }
    $all += $tmp[0..($n-1)]
  }
  if ($all.Count -gt 0) { Say ('channel packets in ' + $all.Count + ' bytes: ' + (ToHex ([byte[]]$all))) }
  else { Say 'channel packets in: NOTHING (timeout)' }

  $c.Close()
} catch { Say ('HANDSHAKE FAILED: ' + $_.Exception.Message) }
