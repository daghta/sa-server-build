# ---------------------------------------------------------------------------
#  run-17802.ps1  -  run GameServer-shop.exe on the runner and send the revo
#  login packet (17802) to it, then print what came back.
#
#  Everything is printed to the job summary: whether the process stayed up,
#  whether the port opened, the reply in hex, and the server's own stdout.
# ---------------------------------------------------------------------------
$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Note($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

$run = 'run'
New-Item -ItemType Directory -Force -Path $run | Out-Null
Copy-Item 'dist\GameServer-shop.exe' (Join-Path $run 'GameServer.exe') -Force
Note ('exe: ' + (Get-Item (Join-Path $run 'GameServer.exe')).Length + ' bytes')

foreach ($f in @('Table.ini', 'Shop.ini')) {
  $src = Join-Path 'srvcfg' $f
  if (Test-Path $src) { Copy-Item $src (Join-Path $run $f) -Force; Note ('copied ' + $f) }
  else { Note ('MISSING srvcfg\' + $f) }
}

# Config.ini points at the SQL Express instance on this runner. If the SQL step
# did not come up, the server will say so itself and we report that as is.
$cfg = @'
[SERVER]
IP=127.0.0.1
Port=12000
GamehiLogin=1
NetmarbleLogin=1
RankTick=60
ChannelCount=1
ChannelMaxUser00=200
DB_ConnCount=4
DB_Conn=Provider=SQLOLEDB;Data Source=.\SQLEXPRESS;Initial Catalog=SA2009;Integrated Security=SSPI;
RECORD_FAIL_PATH=.\log
CHATTING_PATH=.\log
'@
Set-Content -Path (Join-Path $run 'Config.ini') -Value $cfg -Encoding ascii
Note 'Config.ini written (DB_Conn -> .\SQLEXPRESS, Integrated Security)'

$out = Join-Path $run 'stdout.txt'
$err = Join-Path $run 'stderr.txt'
$p = Start-Process -FilePath (Join-Path $run 'GameServer.exe') -WorkingDirectory (Resolve-Path $run).Path -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -WindowStyle Hidden
Note ('started pid ' + $p.Id)

Start-Sleep -Seconds 2
$alive2 = -not $p.HasExited
Note ('alive after 2s: ' + $alive2)

$listen = (netstat -ano | Select-String ':12000')
if ($listen) { foreach ($l in $listen) { Note ('port: ' + ($l.Line -replace '\s+', ' ')) } }
else { Note 'port: nothing listening on 12000' }

# the revo login packet: [len=128][id=17802][+0x04 17 byte hwid][zeros to 128]
$buf = New-Object byte[] 128
$buf[0] = 128
$buf[1] = 0
$buf[2] = 0x8A
$buf[3] = 0x45
$hwid = [System.Text.Encoding]::ASCII.GetBytes('TESTHWID000000001')
[Array]::Copy($hwid, 0, $buf, 4, [Math]::Min($hwid.Length, 17))
Note ('sending 128 bytes, id 17802, hwid TESTHWID000000001')

try {
  $c = New-Object System.Net.Sockets.TcpClient
  $iar = $c.BeginConnect('127.0.0.1', 12000, $null, $null)
  if (-not $iar.AsyncWaitHandle.WaitOne(3000)) { throw 'connect timed out' }
  $c.EndConnect($iar)
  Note 'connected'
  $st = $c.GetStream()
  $st.Write($buf, 0, 128)
  $st.Flush()
  Note 'packet sent'
  $c.ReceiveTimeout = 8000
  $rb = New-Object byte[] 256
  $n = 0
  try { $n = $st.Read($rb, 0, 256) } catch { Note ('read failed: ' + $_.Exception.Message) }
  Note ('reply bytes: ' + $n)
  if ($n -gt 0) {
    $take = [Math]::Min($n, 16)
    $hex = ($rb[0..($take - 1)] | ForEach-Object { $_.ToString('X2') }) -join ' '
    Note ('reply hex (first ' + $take + '): ' + $hex)
    if ($n -ge 4) {
      $len = [BitConverter]::ToInt16($rb, 0)
      $cmd = [BitConverter]::ToInt16($rb, 2)
      Note ('reply header: len=' + $len + ' id=' + $cmd)
      if ($n -ge 5) { Note ('reply +4 (result byte): ' + $rb[4]) }
      if ($n -ge 12) { Note ('reply +8 (index dword): ' + [BitConverter]::ToInt32($rb, 8)) }
    }
  } else { Note 'no reply' }
  $c.Close()
} catch { Note ('client error: ' + $_.Exception.Message) }

Start-Sleep -Seconds 6
$alive8 = -not $p.HasExited
Note ('alive after ~10s: ' + $alive8)
if ($p.HasExited) { Note ('exit code: ' + $p.ExitCode) }

Start-Sleep -Seconds 8
Note ('alive after ~18s: ' + (-not $p.HasExited))
if ($p.HasExited) { Note ('exit code: ' + $p.ExitCode) }

Note '--- server stdout ---'
if (Test-Path $out) { Get-Content $out -Tail 60 | ForEach-Object { Note ('| ' + $_) } } else { Note '(no stdout file)' }
Note '--- server stderr ---'
if (Test-Path $err) { Get-Content $err -Tail 40 | ForEach-Object { Note ('| ' + $_) } } else { Note '(no stderr file)' }

if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force; Note 'server stopped' }
else { Note 'server had already exited' }
