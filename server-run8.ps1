$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server run 8 start (MSOLEDBSQL, 60s stability + port check)'

try {
  Say '## download'
  $ProgressPreference = 'SilentlyContinue'
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-server.zip' -OutFile 'srv.zip' -MaximumRedirection 5
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-databases.zip' -OutFile 'db.zip' -MaximumRedirection 5
  Expand-Archive -Path 'srv.zip' -DestinationPath 'server' -Force
  Expand-Archive -Path 'db.zip' -DestinationPath 'db' -Force
  Say 'OK: download'
} catch { Say 'FAILED: download'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## localdb'
  $ldb = 'C:\Program Files\Microsoft SQL Server\150\Tools\Binn\SqlLocalDB.exe'
  & $ldb create MSSQLLocalDB 2>&1 | Out-Null
  & $ldb start MSSQLLocalDB 2>&1 | Out-Null
  Start-Sleep -Seconds 6
  $instance = '(localdb)\MSSQLLocalDB'
  Say ('instance: ' + $instance)
  Say 'OK: localdb'
} catch { Say 'FAILED: localdb'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## databases'
  sqlcmd -S $instance -E -b -i 'db\schema.sql' 2>&1 | Select-Object -Last 2 | ForEach-Object { Say $_ }
  Say ('schema rc=' + $LASTEXITCODE)
  sqlcmd -S $instance -E -d LOW_DB -b -i 'db\clan3.sql' 2>&1 | Select-Object -Last 1 | ForEach-Object { Say $_ }
  Say ('clan3 rc=' + $LASTEXITCODE)
  sqlcmd -S $instance -E -d LOW_DB -b -i 'db\seed-admin.sql' 2>&1 | Select-Object -Last 1 | ForEach-Object { Say $_ }
  Say ('seed rc=' + $LASTEXITCODE)
  Say 'OK: databases'
} catch { Say 'FAILED: databases'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## config'
  $cfg = 'server\Config.ini'
  $conn = "Provider=MSOLEDBSQL;Data Source=$instance;Initial Catalog=LOW_DB;Integrated Security=SSPI;Connect Timeout=5"
  $t = [System.IO.File]::ReadAllText($cfg)
  $t = [regex]::Replace($t, '(?m)^DB_Conn\s*=.*$', ('DB_Conn = ' + $conn))
  [System.IO.File]::WriteAllText($cfg, $t, (New-Object System.Text.UTF8Encoding($false)))
  Say '```'
  Get-Content $cfg | ForEach-Object { Say $_ }
  Say '```'
  Say 'OK: config'
} catch { Say 'FAILED: config'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## run 60s'
  $log = 'server-msoledbsql60.log'
  $exe = Join-Path (Get-Location) 'server\GameServerDebug.exe'
  $proc = Start-Process -FilePath $exe -WorkingDirectory (Join-Path (Get-Location) 'server') -PassThru -RedirectStandardOutput $log -RedirectStandardError 'server-msoledbsql60.err' -WindowStyle Hidden
  $connected = $false
  for ($i = 1; $i -le 12; $i++) {
    Start-Sleep -Seconds 5
    $proc.Refresh()
    if ($proc.HasExited) { Say ("t=$($i*5)s alive=False exit=" + $proc.ExitCode); break }
    $ports = @()
    try { $ports = (Get-NetTCPConnection -OwningProcess $proc.Id -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty LocalPort | Sort-Object) } catch { }
    Say ("t=$($i*5)s alive=True listening=[" + ($ports -join ',') + "]")
    if (-not $connected -and ($ports -contains 12000)) {
      try {
        $c = New-Object System.Net.Sockets.TcpClient
        $c.Connect('127.0.0.1', 12000)
        $connected = $c.Connected
        $c.Close()
      } catch { $connected = $false }
      Say ('tcp connect 12000: ' + $connected)
    }
  }
  Say '--- full server log'
  if (Test-Path $log) { Get-Content $log | ForEach-Object { Say $_ } }
  if (Test-Path 'server-msoledbsql60.err') { $e = Get-Content 'server-msoledbsql60.err'; if ($e) { Say '--- stderr'; $e | ForEach-Object { Say $_ } } }
  $proc.Refresh()
  if (-not $proc.HasExited) { Say 'still alive at 60s -> stopping'; try { Stop-Process -Id $proc.Id -Force } catch { } } else { Say ('exited with ' + $proc.ExitCode) }
  Say 'OK: run 60s'
} catch { Say 'FAILED: run 60s'; Say ('error: ' + $_.Exception.Message); exit 1 }
