$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server run 10 start (server + client together, read error.log)'

try {
  Say '## download'
  $ProgressPreference = 'SilentlyContinue'
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-server.zip' -OutFile 'srv.zip' -MaximumRedirection 5
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-databases.zip' -OutFile 'db.zip' -MaximumRedirection 5
  Invoke-WebRequest -Uri 'https://github.com/daghta/sa-server-build/releases/download/v3-revo-record/client-full-1.zip' -OutFile 'client.zip' -MaximumRedirection 5
  Say ('client.zip bytes: ' + (Get-Item 'client.zip').Length)
  Expand-Archive -Path 'srv.zip' -DestinationPath 'server' -Force
  Expand-Archive -Path 'db.zip' -DestinationPath 'db' -Force
  Expand-Archive -Path 'client.zip' -DestinationPath 'client' -Force
  Say 'OK: download'
} catch { Say 'FAILED: download'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## localdb + databases + server row'
  $ldb = 'C:\Program Files\Microsoft SQL Server\150\Tools\Binn\SqlLocalDB.exe'
  & $ldb create MSSQLLocalDB 2>&1 | Out-Null
  & $ldb start MSSQLLocalDB 2>&1 | Out-Null
  Start-Sleep -Seconds 6
  $instance = '(localdb)\MSSQLLocalDB'
  sqlcmd -S $instance -E -b -i 'db\schema.sql' 2>&1 | Out-Null
  Say ('schema rc=' + $LASTEXITCODE)
  sqlcmd -S $instance -E -d LOW_DB -b -i 'db\clan3.sql' 2>&1 | Out-Null
  Say ('clan3 rc=' + $LASTEXITCODE)
  sqlcmd -S $instance -E -d LOW_DB -b -i 'db\seed-admin.sql' 2>&1 | Out-Null
  Say ('seed rc=' + $LASTEXITCODE)
  $q = @'
USE LOW_DB;
IF NOT EXISTS (SELECT 1 FROM ServerStatus WHERE ServerIP='127.0.0.1' AND ServerPort=12000)
  INSERT INTO ServerStatus(ServerID,ServerIP,ServerPort,ServerName,MaxNum,OpenStatus,UserNum,Regdate)
  VALUES('0001','127.0.0.1',12000,N'SA01',128,0,0,GETDATE());
SELECT ServerID,ServerIP,ServerPort,ServerName FROM ServerStatus;
'@
  $q | Out-File -FilePath 'seed-server.sql' -Encoding ascii
  sqlcmd -S $instance -E -d LOW_DB -b -i 'seed-server.sql' 2>&1 | ForEach-Object { Say $_ }
  Say 'OK: localdb + databases + server row'
} catch { Say 'FAILED: localdb + databases + server row'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## start the server'
  $cfg = 'server\Config.ini'
  $conn = "Provider=MSOLEDBSQL;Data Source=$instance;Initial Catalog=LOW_DB;Integrated Security=SSPI;Connect Timeout=5"
  $t = [System.IO.File]::ReadAllText($cfg)
  $t = [regex]::Replace($t, '(?m)^DB_Conn\s*=.*$', ('DB_Conn = ' + $conn))
  $t = [regex]::Replace($t, '(?m)^IP\s*=\s*[0-9.]+', 'IP = 127.0.0.1')
  [System.IO.File]::WriteAllText($cfg, $t, (New-Object System.Text.UTF8Encoding($false)))
  $exe = Join-Path (Get-Location) 'server\GameServerDebug.exe'
  $sp = Start-Process -FilePath $exe -WorkingDirectory (Join-Path (Get-Location) 'server') -PassThru -RedirectStandardOutput 'server.log' -RedirectStandardError 'server.err' -WindowStyle Hidden
  Start-Sleep -Seconds 12
  $sp.Refresh()
  Say ('server alive: ' + (-not $sp.HasExited))
  $ports = @(); try { $ports = (Get-NetTCPConnection -OwningProcess $sp.Id -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty LocalPort | Sort-Object) } catch { }
  Say ('server listening: [' + ($ports -join ',') + ']')
  Say 'OK: start the server'
} catch { Say 'FAILED: start the server'; Say ('error: ' + $_.Exception.Message); exit 1 }

$exePath = $null
try {
  Say '## prepare the client'
  $c = Get-ChildItem client -Recurse -Filter 'SuddenAttack.exe' | Select-Object -First 1
  if (-not $c) { throw 'SuddenAttack.exe not found in the client zip' }
  $exePath = $c.FullName
  Say ('client exe: ' + $exePath)
  $cdir = $c.DirectoryName
  Get-ChildItem $cdir | Select-Object -First 25 | ForEach-Object { Say ('  ' + $_.Name) }
  $cmd = Get-ChildItem client -Recurse -Filter 'command.txt' | Select-Object -First 1
  if ($cmd) { Say '--- command.txt'; Get-Content $cmd.FullName | ForEach-Object { Say $_ } } else { Say 'no command.txt in the client zip' }
  foreach ($p in @((Join-Path $cdir 'error.log'), (Join-Path $cdir 'Game\error.log'))) {
    if (Test-Path $p) { Remove-Item $p -Force; Say ('deleted ' + $p) } else { Say ('absent ' + $p) }
  }
  Say 'OK: prepare the client'
} catch { Say 'FAILED: prepare the client'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## run the client 45s'
  $cdir = Split-Path $exePath
  $args = '+ServerIP "127.0.0.1" +ServerPort 12000 +errorlog 1'
  Say ('args: ' + $args)
  $cp = Start-Process -FilePath $exePath -ArgumentList $args -WorkingDirectory $cdir -PassThru
  Start-Sleep -Seconds 20
  $cp.Refresh()
  Say ('t=20s alive=' + (-not $cp.HasExited) + ' MainWindowHandle=' + $cp.MainWindowHandle)
  Start-Sleep -Seconds 25
  $cp.Refresh()
  Say ('t=45s alive=' + (-not $cp.HasExited) + ' MainWindowHandle=' + $cp.MainWindowHandle)
  foreach ($p in @((Join-Path $cdir 'error.log'), (Join-Path $cdir 'Game\error.log'))) {
    Say ('--- ' + $p)
    if (Test-Path $p) { Say ('size: ' + (Get-Item $p).Length); Get-Content $p | ForEach-Object { Say $_ } } else { Say 'absent' }
  }
  try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
    $bmp.Save((Join-Path $env:GITHUB_WORKSPACE 'desktop.png'), [System.Drawing.Imaging.ImageFormat]::Png)
    Say 'desktop.png saved (a runner has no real desktop, it may be blank)'
  } catch { Say ('screenshot failed: ' + $_.Exception.Message) }
  if (-not $cp.HasExited) { try { Stop-Process -Id $cp.Id -Force } catch { } }
  Say 'OK: run the client 45s'
} catch { Say 'FAILED: run the client 45s'; Say ('error: ' + $_.Exception.Message) }

try {
  Say '## server log after the client run'
  if (Test-Path 'server.log') { Get-Content 'server.log' | ForEach-Object { Say $_ } } else { Say 'server.log absent' }
  if (Test-Path 'server.err') { $e = Get-Content 'server.err'; if ($e) { Say '--- server stderr'; $e | ForEach-Object { Say $_ } } }
  $sp = Get-Process -Name 'GameServerDebug' -ErrorAction SilentlyContinue
  Say ('server still alive: ' + [bool]$sp)
} catch { Say ('server log read failed: ' + $_.Exception.Message) }
