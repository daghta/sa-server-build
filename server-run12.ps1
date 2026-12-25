$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server run 12 start (original then ours, using each command.txt line)'

try {
  Say '## download'
  $ProgressPreference = 'SilentlyContinue'
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-server.zip' -OutFile 'srv.zip' -MaximumRedirection 5
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-databases.zip' -OutFile 'db.zip' -MaximumRedirection 5
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-client.zip' -OutFile 'orig.zip' -MaximumRedirection 5
  Say ('orig.zip bytes: ' + (Get-Item 'orig.zip').Length)
  Invoke-WebRequest -Uri 'https://github.com/daghta/sa-server-build/releases/download/v3-revo-record/client-full-1.zip' -OutFile 'ours.zip' -MaximumRedirection 5
  Say ('ours.zip bytes: ' + (Get-Item 'ours.zip').Length)
  Expand-Archive -Path 'srv.zip' -DestinationPath 'server' -Force
  Expand-Archive -Path 'db.zip' -DestinationPath 'db' -Force
  Expand-Archive -Path 'orig.zip' -DestinationPath 'client-orig' -Force
  Expand-Archive -Path 'ours.zip' -DestinationPath 'client-ours' -Force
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

$rows = @()
foreach ($which in @(@('original', 'client-orig'), @('ours', 'client-ours'))) {
  $label = $which[0]
  $dir = $which[1]
  try {
    Say ('## client: ' + $label)
    $c = Get-ChildItem $dir -Recurse -Filter 'SuddenAttack.exe' | Select-Object -First 1
    if (-not $c) { throw ('SuddenAttack.exe not found under ' + $dir) }
    $cdir = $c.DirectoryName
    Say ('exe: ' + $c.FullName + '  (' + $c.Length + ' bytes)')
    $dll = Get-ChildItem $cdir -Filter 'CShell.dll' | Select-Object -First 1
    if ($dll) { Say ('CShell.dll: ' + $dll.Length + ' bytes, ' + $dll.LastWriteTime) } else { Say 'CShell.dll not found next to the exe' }
    foreach ($p in @((Join-Path $cdir 'error.log'), (Join-Path $cdir 'Game\error.log'))) {
      if (Test-Path $p) { Remove-Item $p -Force; Say ('deleted ' + $p) } else { Say ('absent ' + $p) }
    }
    $cmdFile = Join-Path $cdir 'command.txt'
    if (Test-Path $cmdFile) { $args = (Get-Content $cmdFile -First 1).Trim() } else { $args = '-rez engine.rez -rez Game -windowtitle "SA_DEBUG" +windowed 1 +errorlog 1 +UserID "ID1" +UseF12 1 +skiptitle 1 +ServerIP "127.0.0.1" +ServerPort 12000' }
    Say ('args: ' + $args)
    $cp = Start-Process -FilePath $c.FullName -ArgumentList $args -WorkingDirectory $cdir -PassThru
    Start-Sleep -Seconds 20
    $cp.Refresh()
    $h20 = $cp.MainWindowHandle; $a20 = (-not $cp.HasExited)
    Say ('t=20s alive=' + $a20 + ' MainWindowHandle=' + $h20)
    Start-Sleep -Seconds 25
    $cp.Refresh()
    $h45 = $cp.MainWindowHandle; $a45 = (-not $cp.HasExited)
    Say ('t=45s alive=' + $a45 + ' MainWindowHandle=' + $h45)
    $logText = ''
    foreach ($p in @((Join-Path $cdir 'error.log'), (Join-Path $cdir 'Game\error.log'))) {
      Say ('--- ' + $p)
      if (Test-Path $p) { $lines = Get-Content $p; Say ('size: ' + (Get-Item $p).Length + ' lines: ' + $lines.Count); $lines | Select-Object -Last 200 | ForEach-Object { Say $_ }; $logText += ($lines -join "`n") } else { Say 'absent' }
    }
    $reached = ''
    foreach ($k in @('SWITCH TO SCREEN', 'ScreenMain', 'LOGIN', 'LoginRequest', 'Connect 127.0.0.1')) {
      if ($logText -match [regex]::Escape($k)) { $reached += ($k + ' ') }
    }
    $rows += [pscustomobject]@{ client = $label; handle = ('' + $h45); reached = ($reached.Trim()); crashed = ('' + (-not $a45)) }
    if (-not $cp.HasExited) { try { Stop-Process -Id $cp.Id -Force } catch { } }
    Say ('OK: client ' + $label)
  } catch { Say ('FAILED: client ' + $label); Say ('error: ' + $_.Exception.Message) }
}

Say '## table'
Say '```'
Say ('client      handle  log says reached                crashed')
foreach ($r in $rows) { Say (('{0,-11} {1,-7} {2,-29} {3}' -f $r.client, $r.handle, $r.reached, $r.crashed)) }
Say '```'

try {
  Say '## server log after both clients'
  if (Test-Path 'server.log') { Get-Content 'server.log' | Select-Object -Last 60 | ForEach-Object { Say $_ } }
  if (Test-Path 'server.err') { $e = Get-Content 'server.err'; if ($e) { Say '--- server stderr'; $e | Select-Object -Last 20 | ForEach-Object { Say $_ } } }
} catch { Say ('server log read failed: ' + $_.Exception.Message) }
