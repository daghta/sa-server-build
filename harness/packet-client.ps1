<#
  packet-client.ps1 - the packet-level instrument.

  Connects to GameServer.exe over TCP, sends the bytes you give it, and prints
  every byte that comes back in hex, as text, and decoded as the server's
  [length][packet id] header. Nothing is assumed about the protocol: whatever
  the server answers is printed as it arrived.

  Steps come from a file (-StepsFile) or inline (-Steps, separated by ';').
  One step per line, '#' starts a comment:

    send <hex>             send these bytes, plus the 0x10 0x10 trailer.
                           Spaces, commas and 0x are ignored. -NoCheckSum
                           sends the bytes exactly as written.
    sendraw <hex>          send exactly these bytes, no trailer.
    sendpad <total> <hex>  send <total> bytes: the hex at the front, zeros after.
    read <n>               read up to <n> bytes, waiting for them until the timeout.
    readall <ms>           read until the server has been quiet for <ms>.
    sleep <ms>             wait.
    preauth <port> <text>  separate short connection: send <text> + LF, print the reply.
    sendlogin <ip> <userNo> [memo]
                           build the cmd-100 CQ_Login (35 bytes) and send it.
    open3 / close3         own a third socket; send3, read3, readall3 target it.
    bind2 <ip>             bind the second socket's local address before open2,
                           so the server sees a different source address for it.
    open                   connect (the script opens the socket at the start).
    close                  close the socket.

  {PORT} and {PORT2} are replaced with -Port and -Port+2, {USER_NO} with
  $env:REVO_USER_NO.

  Every line is also appended to the job summary and to -TranscriptPath.
#>
param(
  [int]    $Port = 12000,
  [string] $Server = '127.0.0.1',
  [string] $StepsFile = '',
  [string] $Steps = '',
  [int]    $ConnectTimeoutMs = 3000,
  [int]    $ReadTimeoutMs = 8000,
  [int]    $MaxHexBytes = 64,
  [switch] $NoSummary,
  [switch] $NoCheckSum,
  [string] $TranscriptPath = ''
)

$ErrorActionPreference = 'Continue'
$script:lines = New-Object System.Collections.Generic.List[string]
# the console and the job summary get the first -MaxHexBytes bytes of a packet;
# the transcript file keeps every byte, because that is the record to compare.
$script:full = New-Object System.Collections.Generic.List[string]

function Say([string] $m) {
  Write-Host $m
  $script:lines.Add($m) | Out-Null
  if ($env:GITHUB_STEP_SUMMARY -and -not $NoSummary) { $m | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8 }
}

function ToHex([byte[]] $b) { return (($b | ForEach-Object { $_.ToString('x2') }) -join ' ') }

function ToAscii([byte[]] $b) {
  $sb = New-Object System.Text.StringBuilder
  foreach ($x in $b) {
    if ($x -ge 32 -and $x -le 126) { [void] $sb.Append([char]$x) } else { [void] $sb.Append('.') }
  }
  return $sb.ToString()
}

function Show-Packet([string] $dir, [byte[]] $b, [switch] $raw) {
  if ($null -eq $b -or $b.Length -eq 0) { Say ($dir + ': nothing'); return }
  Say ($dir + ' ' + $b.Length + ' bytes')

  $shown = $b
  $cut = $false
  if ($b.Length -gt $MaxHexBytes) {
    $shown = New-Object byte[] $MaxHexBytes
    [Array]::Copy($b, 0, $shown, 0, $MaxHexBytes)
    $cut = $true
  }
  $more = ''
  if ($cut) { $more = ' ... (' + ($b.Length - $MaxHexBytes) + ' more bytes, full hex in the transcript)' }
  Say ('  hex: ' + (ToHex $shown) + $more)
  Say ('  txt: ' + (ToAscii $shown) + $(if ($cut) { ' ...' } else { '' }))
  $script:full.Add(($dir + ' ' + $b.Length + ' bytes'))
  $script:full.Add('  hex: ' + (ToHex $b))
  $script:full.Add('  txt: ' + (ToAscii $b))

  if ($raw) { return }
  if ($b.Length -ge 4) {
    $len = [BitConverter]::ToUInt16($b, 0)
    $id = [BitConverter]::ToUInt16($b, 2)
    $note = ''
    # the length field counts the packet without the 2-byte 0x10 0x10 trailer,
    # so a declared length of size-2 is correct, not a mismatch
    $trailer = ($b.Length -ge 2 -and $b[$b.Length - 2] -eq 0x10 -and $b[$b.Length - 1] -eq 0x10)
    if ($trailer -and $len -eq ($b.Length - 2)) {
      $note = ' (+2 trailer)'
    } elseif ($len -ne $b.Length) {
      $note = '  <-- MISMATCH: the header says ' + $len + ', the packet has ' + $b.Length
    }
    Say ('  hdr: len=' + $len + ' id=' + $id + ' (0x' + $id.ToString('x4') + ')' + $note)
    $script:full.Add('  hdr: len=' + $len + ' id=' + $id + ' (0x' + $id.ToString('x4') + ')' + $note)
  } elseif ($b.Length -ge 2) {
    Say ('  hdr: len=' + [BitConverter]::ToUInt16($b, 0) + ' (too short for a packet id)')
  }
  if ($b.Length -ge 5) {
    $tail = @()
    for ($i = 4; $i -lt [Math]::Min($b.Length, 12); $i++) { $tail += ('+' + $i + '=' + $b[$i].ToString('x2')) }
    Say ('  body: ' + ($tail -join ' '))
    $script:full.Add('  body: ' + ($tail -join ' '))
  }
}

function Put-Ascii([byte[]] $buf, [int] $off, [string] $s, [int] $max) {
  $b = [System.Text.Encoding]::ASCII.GetBytes($s)
  $n = [Math]::Min($b.Length, $max)
  if ($n -gt 0) { [Array]::Copy($b, 0, $buf, $off, $n) }
}

function Add-CheckSum([byte[]] $b) {
  # every packet on this wire carries a 2-byte trailer of 0x10 0x10
  # (Jolyo/NJean/Session/PacketCheckSum.h, CheckSumType TwoByteZoroOne), and the
  # length field counts the packet without the trailer. Without it the receiver
  # keeps waiting for bytes that never come and nothing is ever dispatched.
  if ($NoCheckSum) { return ,$b }
  $out = New-Object byte[] ($b.Length + 2)
  [Array]::Copy($b, 0, $out, 0, $b.Length)
  $out[$b.Length] = 0x10
  $out[$b.Length + 1] = 0x10
  return ,$out
}

function Show-Stream([byte[]] $b, [string] $dir) {
  # one read can carry several packets: walk the stream frame by frame so each
  # packet is printed on its own with its own header
  if ($null -eq $b -or $b.Length -eq 0) { Say ($dir + ': nothing'); return }
  $off = 0
  $n = 0
  while ($off + 4 -le $b.Length) {
    $len = [BitConverter]::ToUInt16($b, $off)
    $total = $len + 2
    if ($len -lt 4 -or ($off + $total) -gt $b.Length) {
      Say ($dir + ': ' + ($b.Length - $off) + ' trailing bytes that are not a whole packet')
      $rest = New-Object byte[] ($b.Length - $off)
      [Array]::Copy($b, $off, $rest, 0, $rest.Length)
      Show-Packet ($dir + ' (raw)') $rest
      return
    }
    $n++
    $frame = New-Object byte[] $total
    [Array]::Copy($b, $off, $frame, 0, $total)
    Show-Packet ($dir + ' packet ' + $n) $frame
    $off += $total
  }
  if ($off -lt $b.Length) {
    Say ($dir + ': ' + ($b.Length - $off) + ' trailing bytes after the last packet')
  }
}

function Parse-Hex([string] $s) {
  $h = ($s -replace '0x', '' -replace '0X', '' -replace '[^0-9a-fA-F]', '')
  if ($h.Length -eq 0) { return ,([byte[]]@()) }
  if ($h.Length % 2 -ne 0) { throw ('odd number of hex digits: ' + $s) }
  $out = New-Object byte[] ($h.Length / 2)
  for ($i = 0; $i -lt $out.Length; $i++) { $out[$i] = [Convert]::ToByte($h.Substring($i * 2, 2), 16) }
  return ,$out
}

function Connect-Server([System.Net.Sockets.TcpClient] $c) {
  $iar = $c.BeginConnect($Server, $Port, $null, $null)
  if (-not $iar.AsyncWaitHandle.WaitOne($ConnectTimeoutMs)) { throw ('connect to ' + $Server + ':' + $Port + ' timed out after ' + $ConnectTimeoutMs + ' ms') }
  $c.EndConnect($iar)
  Say ('connected to ' + $Server + ':' + $Port)
}

function Read-Exact($stream, [int] $n, [string] $what) {
  $buf = New-Object byte[] $n
  $got = 0
  $deadline = (Get-Date).AddMilliseconds($ReadTimeoutMs)
  while ($got -lt $n -and (Get-Date) -lt $deadline) {
    try {
      if ($stream.DataAvailable) {
        $r = $stream.Read($buf, $got, $n - $got)
        if ($r -le 0) { break }
        $got += $r
      } else { Start-Sleep -Milliseconds 50 }
    } catch { Say ($what + ' read threw: ' + $_.Exception.Message); break }
  }
  if ($got -eq 0) { Say ($what + ': nothing came back (' + $ReadTimeoutMs + ' ms)'); return $null }
  if ($got -lt $n) { Say ($what + ': wanted ' + $n + ', got ' + $got + ' before the timeout') }
  $part = New-Object byte[] $got
  [Array]::Copy($buf, $part, $got)
  return ,$part
}

function Read-All($stream, [int] $quietMs, [string] $what) {
  $all = New-Object System.Collections.Generic.List[byte]
  $deadline = (Get-Date).AddMilliseconds($ReadTimeoutMs)
  $lastData = Get-Date
  while ((Get-Date) -lt $deadline) {
    if ($stream.DataAvailable) {
      $tmp = New-Object byte[] 4096
      $r = $stream.Read($tmp, 0, 4096)
      if ($r -le 0) { break }
      for ($i = 0; $i -lt $r; $i++) { $all.Add($tmp[$i]) }
      $lastData = Get-Date
    } else {
      Start-Sleep -Milliseconds 50
      if ($all.Count -gt 0 -and ((Get-Date) - $lastData).TotalMilliseconds -ge $quietMs) { break }
    }
  }
  if ($all.Count -eq 0) { return $null }
  return ,($all.ToArray())
}

# ---------------------------------------------------------------- steps
$stepLines = @()
if ($StepsFile) {
  if (-not (Test-Path $StepsFile)) { Say ('STOP: steps file not found: ' + $StepsFile); exit 2 }
  Say ('steps file: ' + $StepsFile)
  $stepLines = @(Get-Content -Path $StepsFile)
} elseif ($Steps) {
  Say 'steps: inline'
  $stepLines = @($Steps -split ';')
} else {
  Say 'STOP: no steps (-StepsFile or -Steps)'
  exit 2
}

Say '--- transcript ---'
$client = $null
$stream = $null
$client2 = $null
$client3 = $null
$stream2 = $null
$stream3 = $null
$failed = $false
$socketDead = $false

try {
  $client = New-Object System.Net.Sockets.TcpClient
  $client.NoDelay = $true
  Connect-Server $client
  $stream = $client.GetStream()
  $stream.ReadTimeout = $ReadTimeoutMs
  $socketDead = $false

  foreach ($raw in $stepLines) {
    $line = ([string]$raw).Trim()
    if (-not $line) { continue }
    if ($line.StartsWith('#')) { continue }
    $line = $line -replace '\{PORT2\}', [string]($Port + 2)
    $line = $line -replace '\{PORT\}', [string]$Port
    $line = $line -replace '\{USER_NO\}', [string]$env:REVO_USER_NO
    $line = $line -replace '\{USER_NO2\}', [string]$env:REVO_USER_NO2
    $line = $line -replace '\{USER_NO3\}', [string]$env:REVO_USER_NO3
    $parts = $line -split '\s+', 2
    $verb = $parts[0].ToLower()
    $rest = ''
    if ($parts.Length -gt 1) { $rest = $parts[1].Trim() }
    Say ('> ' + $line)

    # ---- second socket -------------------------------------------------
    # Two players are needed to prove the lobby rows, the invite and the
    # chat echo: one connection cannot see what the server sends the other.
    # open2/close2 own the second socket; send2, sendpad2, sendlogin2,
    # read2 and readall2 run the same code against it.
    $second = $false
    $third = $false
    if ($verb -eq 'bind2') {
      # bind the second socket's local address before it connects: a source
      # address the server sees as different from the first socket's is how a
      # client behind another NAT or tunnel looks to the server
      $script:local2 = $rest.Trim()
      Say ('second socket will bind ' + $script:local2)
      continue
    }
    if ($verb -eq 'open2') {
      if ($client2 -and $client2.Connected) { $client2.Close() }
      if ($script:local2) {
        $ep2 = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Parse($script:local2), 0)
        $client2 = New-Object System.Net.Sockets.TcpClient($ep2)
      } else {
        $client2 = New-Object System.Net.Sockets.TcpClient
      }
      $client2.NoDelay = $true
      Connect-Server $client2
      $stream2 = $client2.GetStream()
      $stream2.ReadTimeout = $ReadTimeoutMs
      Say 'second socket open'
      continue
    }
    if ($verb -eq 'close2') {
      if ($client2) { $client2.Close(); Say 'second socket closed' }
      $client2 = $null
      $stream2 = $null
      continue
    }
    if ($verb -eq 'open3') {
      if ($client3 -and $client3.Connected) { $client3.Close() }
      $client3 = New-Object System.Net.Sockets.TcpClient
      $client3.NoDelay = $true
      Connect-Server $client3
      $stream3 = $client3.GetStream()
      $stream3.ReadTimeout = $ReadTimeoutMs
      Say 'third socket open'
      continue
    }
    if ($verb -eq 'close3') {
      if ($client3) { $client3.Close(); Say 'third socket closed' }
      $client3 = $null
      $stream3 = $null
      continue
    }
    if ($verb -match '^(send|sendpad|sendlogin|read|readall)2$') {
      $second = $true
      $verb = $verb.Substring(0, $verb.Length - 1)
    } elseif ($verb -match '^(send|sendpad|sendlogin|read|readall)3$') {
      $third = $true
      $verb = $verb.Substring(0, $verb.Length - 1)
    }
    $s = $stream
    if ($second) {
      if ($null -eq $stream2) { Say '  skipped: the second socket is not open (use open2)'; continue }
      $s = $stream2
    }
    if ($third) {
      if ($null -eq $stream3) { Say '  skipped: the third socket is not open (use open3)'; continue }
      $s = $stream3
    }
    # every line the second socket sends or receives is tagged, so the transcript
    # shows which connection a frame arrived on: out2 / in2 packet N
    $tag = ''
    if ($second) { $tag = '2' }
    if ($third) { $tag = '3' }

    $needsSocket = @('send', 'sendpad', 'sendlogin', 'read', 'readall')
    if (-not $second -and -not $third -and $socketDead -and ($needsSocket -contains $verb)) {
      Say '  skipped: the socket is closed (the next open reconnects)'
      continue
    }

    try {
    switch ($verb) {
      'send' {
        $bytes = Add-CheckSum (Parse-Hex $rest)
        Show-Packet ('out' + $tag) $bytes
        $s.Write($bytes, 0, $bytes.Length)
        $s.Flush()
      }
      'sendraw' {
        # exactly the bytes written, no trailer: to show what the trailer changes
        $bytes = Parse-Hex $rest
        Show-Packet ('out' + $tag) $bytes
        $s.Write($bytes, 0, $bytes.Length)
        $s.Flush()
      }
      'sendpad' {
        $p2 = $rest -split '\s+', 2
        $total = [int]$p2[0]
        $prefix = @()
        if ($p2.Length -gt 1) { $prefix = Parse-Hex $p2[1] }
        if ($prefix.Length -gt $total) { throw ('sendpad: prefix is longer than the ' + $total + ' byte packet') }
        $bytes = New-Object byte[] $total
        [Array]::Copy($prefix, 0, $bytes, 0, $prefix.Length)
        $bytes = Add-CheckSum $bytes
        Show-Packet ('out' + $tag) $bytes
        $s.Write($bytes, 0, $bytes.Length)
        $s.Flush()
      }
      'sendlogin' {
        # the login request this build answers: cmd 100, CQ_Login from
        # Share/Packet/Login.h. sizeof is 635, but Set() trims it to
        # 4 + IP[17] + userNo[13] + memo(1 for an empty one) = 35 bytes.
        # Any other command in the Init state makes the server close the socket.
        $a = $rest -split '\s+'
        if ($a.Length -lt 2) { throw 'sendlogin needs: <ip> <userNo> [memo]' }
        $ip = $a[0]; $userNo = $a[1]
        $memo = ''
        if ($a.Length -ge 3) { $memo = $a[2] }
        $memoBytes = [System.Text.Encoding]::ASCII.GetBytes($memo)
        $total = 4 + 17 + 13 + $memoBytes.Length + 1
        $bytes = New-Object byte[] $total
        $bytes[0] = [byte]($total -band 0xFF); $bytes[1] = [byte](($total -shr 8) -band 0xFF)
        $bytes[2] = 100; $bytes[3] = 0
        Put-Ascii $bytes 4  $ip 16
        Put-Ascii $bytes 21 $userNo 12
        if ($memoBytes.Length -gt 0) { [Array]::Copy($memoBytes, 0, $bytes, 34, $memoBytes.Length) }
        $bytes = Add-CheckSum $bytes
        Show-Packet ('out' + $tag) $bytes
        $s.Write($bytes, 0, $bytes.Length)
        $s.Flush()
      }
      'read' {
        $n = [int]$rest
        $got = Read-Exact $s $n 'in'
        if ($null -ne $got) { Show-Stream $got ('in' + $tag) } else { Say ('in' + $tag + ': nothing') }
      }
      'readall' {
        $ms = 800
        if ($rest) { $ms = [int]$rest }
        $got = Read-All $s $ms 'in'
        if ($null -ne $got) { Show-Stream $got ('in' + $tag) } else { Say ('in' + $tag + ': nothing') }
      }
      'sleep' {
        $ms = 500
        if ($rest) { $ms = [int]$rest }
        Say ('  (waiting ' + $ms + ' ms)')
        Start-Sleep -Milliseconds $ms
      }
      'open' {
        if ($client -and $client.Connected) { $client.Close() }
        $client = New-Object System.Net.Sockets.TcpClient
        $client.NoDelay = $true
        Connect-Server $client
        $stream = $client.GetStream()
        $stream.ReadTimeout = $ReadTimeoutMs
        $socketDead = $false
      }
      'close' {
        if ($client) { $client.Close(); Say 'socket closed' }
        $client = $null
        $stream = $null
        $socketDead = $true
      }
      'preauth' {
        $p2 = $rest -split '\s+', 2
        $pport = [int]$p2[0]
        $text = ''
        if ($p2.Length -gt 1) { $text = $p2[1] }
        $pc = New-Object System.Net.Sockets.TcpClient
        try {
          $iar = $pc.BeginConnect($Server, $pport, $null, $null)
          if (-not $iar.AsyncWaitHandle.WaitOne($ConnectTimeoutMs)) { throw 'connect timed out' }
          $pc.EndConnect($iar)
          $ps = $pc.GetStream()
          $line2 = [System.Text.Encoding]::ASCII.GetBytes($text + "`n")
          Show-Packet ('preauth out') $line2 -raw
          $ps.Write($line2, 0, $line2.Length)
          $ps.Flush()
          Start-Sleep -Milliseconds 500
          $got = Read-All $ps 300 'preauth in'
          if ($null -ne $got) { Show-Packet 'preauth in' $got -raw } else { Say 'preauth in: nothing' }
          $pc.Close()
        } catch { Say ('preauth on ' + $pport + ' failed: ' + $_.Exception.Message) }
        finally { try { $pc.Close() } catch { } }
      }
      default { Say ('unknown step: ' + $verb) }
    }
    } catch {
      Say ('  STEP FAILED: ' + $_.Exception.Message)
      $socketDead = $true
    }
  }
} catch {
  $failed = $true
  Say ('CLIENT ERROR: ' + $_.Exception.Message)
} finally {
  if ($client) { try { $client.Close() } catch { } }
  if ($client2) { try { $client2.Close() } catch { } }
}

Say '--- end of transcript ---'
if ($TranscriptPath) {
  $dir = Split-Path -Parent $TranscriptPath
  if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  $script:full | Set-Content -Path $TranscriptPath -Encoding utf8
  Write-Host ('transcript written to ' + $TranscriptPath)
}
if ($failed) { exit 1 }
exit 0
