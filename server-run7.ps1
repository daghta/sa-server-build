$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server run 7 start (provider sweep on LocalDB)'

# ---------------------------------------------------------------- download
try {
  Say '## download'
  $ProgressPreference = 'SilentlyContinue'
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-server.zip' -OutFile 'srv.zip' -MaximumRedirection 5
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-databases.zip' -OutFile 'db.zip' -MaximumRedirection 5
  Expand-Archive -Path 'srv.zip' -DestinationPath 'server' -Force
  Expand-Archive -Path 'db.zip' -DestinationPath 'db' -Force
  Say 'OK: download'
} catch {
  Say 'FAILED: download'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ---------------------------------------------------------------- localdb
try {
  Say '## localdb'
  $ldb = 'C:\Program Files\Microsoft SQL Server\150\Tools\Binn\SqlLocalDB.exe'
  & $ldb create MSSQLLocalDB 2>&1 | ForEach-Object { Say $_ }
  & $ldb start MSSQLLocalDB 2>&1 | ForEach-Object { Say $_ }
  Start-Sleep -Seconds 6
  $instance = '(localdb)\MSSQLLocalDB'
  Say ('instance: ' + $instance)
  Say 'OK: localdb'
} catch {
  Say 'FAILED: localdb'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ---------------------------------------------------------------- databases
try {
  Say '## databases'
  sqlcmd -S $instance -E -b -i 'db\schema.sql' 2>&1 | Select-Object -Last 6 | ForEach-Object { Say $_ }
  Say ('schema rc=' + $LASTEXITCODE)
  sqlcmd -S $instance -E -d LOW_DB -b -i 'db\clan3.sql' 2>&1 | Select-Object -Last 4 | ForEach-Object { Say $_ }
  Say ('clan3 rc=' + $LASTEXITCODE)
  sqlcmd -S $instance -E -d LOW_DB -b -i 'db\seed-admin.sql' 2>&1 | Select-Object -Last 4 | ForEach-Object { Say $_ }
  Say ('seed rc=' + $LASTEXITCODE)
  $t = sqlcmd -S $instance -E -d LOW_DB -b -Q "SELECT COUNT(*) FROM sys.tables" -h -1 2>&1
  Say ('tables in LOW_DB: ' + (($t -join ' ').Trim()))
  Say 'OK: databases'
} catch {
  Say 'FAILED: databases'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ---------------------------------------------------------------- provider sweep
Say '## provider sweep'
$providers = @(
  @('SQLNCLI11',  "Provider=SQLNCLI11;Data Source=$instance;Initial Catalog=LOW_DB;Integrated Security=SSPI;Connect Timeout=5"),
  @('MSOLEDBSQL', "Provider=MSOLEDBSQL;Data Source=$instance;Initial Catalog=LOW_DB;Integrated Security=SSPI;Connect Timeout=5"),
  @('SQLNCLI',    "Provider=SQLNCLI;Data Source=$instance;Initial Catalog=LOW_DB;Integrated Security=SSPI;Connect Timeout=5"),
  @('sqloledb',   "Provider=sqloledb;Data Source=$instance;Initial Catalog=LOW_DB;Integrated Security=SSPI")
)
Say '| provider | alive 15s | listening 12000 | exit code |'
Say '|---|---|---|---|'
$winner = $null
foreach ($p in $providers) {
  $cfg = 'server\Config.ini'
  $t = [System.IO.File]::ReadAllText($cfg)
  $t = [regex]::Replace($t, '(?m)^DB_Conn\s*=.*$', ('DB_Conn = ' + $p[1]))
  $t = [regex]::Replace($t, '(?m)^IP\s*=\s*[0-9.]+', 'IP = 127.0.0.1')
  [System.IO.File]::WriteAllText($cfg, $t, (New-Object System.Text.UTF8Encoding($false)))
  $log = "server-$($p[0]).log"
  $errf = "server-$($p[0]).err"
  $exe = Join-Path (Get-Location) 'server\GameServerDebug.exe'
  $proc = Start-Process -FilePath $exe -WorkingDirectory (Join-Path (Get-Location) 'server') -PassThru -RedirectStandardOutput $log -RedirectStandardError $errf -WindowStyle Hidden
  $alive = $false; $listen = $false; $code = ''
  for ($i = 1; $i -le 3; $i++) {
    Start-Sleep -Seconds 5
    $proc.Refresh()
    if ($proc.HasExited) { $code = $proc.ExitCode; break }
    $alive = $true
  }
  if (-not $proc.HasExited) {
    $ls = Get-NetTCPConnection -LocalPort 12000 -State Listen -ErrorAction SilentlyContinue
    $listen = [bool]$ls
    if ($listen) { $winner = $p[0] }
    try { Stop-Process -Id $proc.Id -Force } catch { }
  }
  Say ('| ' + $p[0] + ' | ' + $alive + ' | ' + $listen + ' | ' + $code + ' |')
  Say ('--- ' + $log)
  if (Test-Path $log) { Get-Content $log -Tail 12 | ForEach-Object { Say $_ } }
  if (Test-Path $errf) { $e = Get-Content $errf -Tail 5; if ($e) { Say ('stderr: ' + ($e -join ' | ')) } }
}
Say ''
if ($winner) { Say ('WINNER PROVIDER: ' + $winner) } else { Say 'no provider kept the server alive and listening' }
Say 'OK: provider sweep'
