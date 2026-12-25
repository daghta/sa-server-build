$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server run 9 start (seed the ServerStatus row, then start with MSOLEDBSQL)'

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
  Say '## seed the server row'
  $q = @'
USE LOW_DB;
IF NOT EXISTS (SELECT 1 FROM ServerStatus WHERE ServerIP='127.0.0.1' AND ServerPort=12000)
  INSERT INTO ServerStatus(ServerID,ServerIP,ServerPort,ServerName,MaxNum,OpenStatus,UserNum,Regdate)
  VALUES('0001','127.0.0.1',12000,N'SA01',128,0,0,GETDATE());
SELECT ServerID,ServerIP,ServerPort,ServerName,MaxNum,OpenStatus FROM ServerStatus;
'@
  $q | Out-File -FilePath 'seed-server.sql' -Encoding ascii
  sqlcmd -S $instance -E -d LOW_DB -b -i 'seed-server.sql' 2>&1 | ForEach-Object { Say $_ }
  Say ('seed-server rc=' + $LASTEXITCODE)
  Say 'OK: seed the server row'
} catch { Say 'FAILED: seed the server row'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## call SP_GS_GM_ServerStatus_R directly'
  $q = @'
USE LOW_DB;
DECLARE @id CHAR(4), @nm NVARCHAR(20), @rtn INT;
EXEC SP_GS_GM_ServerStatus_R '127.0.0.1', 12000, @id OUT, @nm OUT, @rtn OUT;
SELECT 'sp_rtn' = @rtn, 'server_id' = @id, 'server_name' = @nm;
'@
  $q | Out-File -FilePath 'sp-check.sql' -Encoding ascii
  sqlcmd -S $instance -E -d LOW_DB -i 'sp-check.sql' 2>&1 | ForEach-Object { Say $_ }
  Say ('sp-check rc=' + $LASTEXITCODE)
  Say 'OK: call SP_GS_GM_ServerStatus_R directly'
} catch { Say 'FAILED: call SP_GS_GM_ServerStatus_R directly'; Say ('error: ' + $_.Exception.Message) }

try {
  Say '## run 30s'
  $cfg = 'server\Config.ini'
  $conn = "Provider=MSOLEDBSQL;Data Source=$instance;Initial Catalog=LOW_DB;Integrated Security=SSPI;Connect Timeout=5"
  $t = [System.IO.File]::ReadAllText($cfg)
  $t = [regex]::Replace($t, '(?m)^DB_Conn\s*=.*$', ('DB_Conn = ' + $conn))
  [System.IO.File]::WriteAllText($cfg, $t, (New-Object System.Text.UTF8Encoding($false)))
  $log = 'server-run9.log'
  $exe = Join-Path (Get-Location) 'server\GameServerDebug.exe'
  $proc = Start-Process -FilePath $exe -WorkingDirectory (Join-Path (Get-Location) 'server') -PassThru -RedirectStandardOutput $log -RedirectStandardError 'server-run9.err' -WindowStyle Hidden
  for ($i = 1; $i -le 6; $i++) {
    Start-Sleep -Seconds 5
    $proc.Refresh()
    if ($proc.HasExited) { Say ("t=$($i*5)s alive=False exit=" + $proc.ExitCode); break }
    $ports = @()
    try { $ports = (Get-NetTCPConnection -OwningProcess $proc.Id -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty LocalPort | Sort-Object) } catch { }
    Say ("t=$($i*5)s alive=True listening=[" + ($ports -join ',') + "]")
  }
  Say '--- full server log'
  if (Test-Path $log) { Get-Content $log | ForEach-Object { Say $_ } }
  if (Test-Path 'server-run9.err') { $e = Get-Content 'server-run9.err'; if ($e) { Say '--- stderr'; $e | ForEach-Object { Say $_ } } }
  $proc.Refresh()
  if (-not $proc.HasExited) { try { Stop-Process -Id $proc.Id -Force } catch { } ; Say 'stopped after 30s' }
  Say 'OK: run 30s'
} catch { Say 'FAILED: run 30s'; Say ('error: ' + $_.Exception.Message); exit 1 }
