$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server run 4 start'

# ---------------------------------------------------------------- download
try {
  Say '## download'
  $ProgressPreference = 'SilentlyContinue'
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-server.zip' -OutFile 'srv.zip' -MaximumRedirection 5
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-databases.zip' -OutFile 'db.zip' -MaximumRedirection 5
  Expand-Archive -Path 'srv.zip' -DestinationPath 'server' -Force
  Expand-Archive -Path 'db.zip' -DestinationPath 'db' -Force
  Say ('server files: ' + (Get-ChildItem 'server' -Recurse -File | Measure-Object).Count)
  Say 'OK: download'
} catch {
  Say 'FAILED: download'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ---------------------------------------------------------------- sql server
$instance = $null
try {
  Say '## sql server'
  $svc = Get-Service -Name 'MSSQL$SQLEXPRESS' -ErrorAction SilentlyContinue
  if (-not $svc) {
    Say 'not installed yet, running the official silent installer'
    $exe = Join-Path $env:RUNNER_TEMP 'SQL2022-SSEI-Expr.exe'
    Invoke-WebRequest -Uri 'https://go.microsoft.com/fwlink/?linkid=2216019&clcid=0x409&culture=en-us&country=us' -OutFile $exe -MaximumRedirection 8
    Say ('installer: ' + (Get-Item $exe).Length + ' bytes')
    $setupLog = Join-Path (Get-Location) 'sqlsetup.log'
    $args = @('/ACTION=Install','/QS','/IACCEPTSQLSERVERLICENSETERMS','/SECURITYMODE=SQL','/SAPWD=SaPass123!','/INSTANCENAME=SQLEXPRESS','/FEATURES=SQLEngine','/SQLSVCACCOUNT=NT AUTHORITY\NETWORK SERVICE','/SQLSYSADMINACCOUNTS=BUILTIN\Administrators','/MEDIATYPE=Core','/QUIET','/HIDEPROGRESSBAR')
    $p = Start-Process -FilePath $exe -ArgumentList $args -PassThru -RedirectStandardOutput $setupLog -RedirectStandardError ($setupLog + '.err')
    for ($i = 0; $i -lt 40; $i++) {
      Start-Sleep -Seconds 20
      $svc = Get-Service -Name 'MSSQL$SQLEXPRESS' -ErrorAction SilentlyContinue
      if ($svc) { Say ('service appeared after ' + ($i * 20) + 's: ' + $svc.Status); break }
      if ($p.HasExited -and $i -gt 2) { Say ('installer exited rc=' + $p.ExitCode); break }
    }
  }
  if (-not $svc) {
    Say 'sql express did not install, will fall back to LocalDB'
    Say '--- sqlsetup.log tail'
    if (Test-Path 'sqlsetup.log') { Get-Content 'sqlsetup.log' -Tail 25 | ForEach-Object { Say $_ } }
  } else {
    if ($svc.Status -ne 'Running') { Start-Service 'MSSQL$SQLEXPRESS'; Start-Sleep -Seconds 15 }
    $instance = '.\SQLEXPRESS'
    Say ('instance: ' + $instance + ' status=' + (Get-Service 'MSSQL$SQLEXPRESS').Status)
  }
  Say 'OK: sql server'
} catch {
  Say 'FAILED: sql server'
  Say ('error: ' + $_.Exception.Message)
}

# ---------------------------------------------------------------- localdb fallback
if (-not $instance) {
  try {
    Say '## localdb'
    $ldb = 'C:\Program Files\Microsoft SQL Server\150\Tools\Binn\SqlLocalDB.exe'
    if (-not (Test-Path $ldb)) { throw 'SqlLocalDB.exe not found' }
    & $ldb create MSSQLLocalDB 2>&1 | ForEach-Object { Say $_ }
    & $ldb start MSSQLLocalDB 2>&1 | ForEach-Object { Say $_ }
    Start-Sleep -Seconds 8
    $instance = '(localdb)\MSSQLLocalDB'
    Say ('instance: ' + $instance)
    Say 'OK: localdb'
  } catch {
    Say 'FAILED: localdb'
    Say ('error: ' + $_.Exception.Message)
    exit 1
  }
}

# ---------------------------------------------------------------- databases
try {
  Say ('## databases on ' + $instance)
  sqlcmd -S $instance -E -b -i 'db\schema.sql' 2>&1 | Select-Object -Last 20 | ForEach-Object { Say $_ }
  $rc1 = $LASTEXITCODE
  Say ('schema rc=' + $rc1)
  if ($rc1 -ne 0) { throw 'schema.sql failed' }
  sqlcmd -S $instance -E -d LOW_DB -b -i 'db\clan3.sql' 2>&1 | Select-Object -Last 12 | ForEach-Object { Say $_ }
  $rc2 = $LASTEXITCODE
  Say ('clan3 rc=' + $rc2)
  if ($rc2 -ne 0) { throw 'clan3.sql failed' }
  sqlcmd -S $instance -E -d LOW_DB -b -i 'db\seed-admin.sql' 2>&1 | Select-Object -Last 12 | ForEach-Object { Say $_ }
  $rc3 = $LASTEXITCODE
  Say ('seed rc=' + $rc3)
  if ($rc3 -ne 0) { throw 'seed-admin.sql failed' }
  $t = sqlcmd -S $instance -E -d LOW_DB -b -Q "SELECT COUNT(*) FROM sys.tables" -h -1 2>&1
  Say ('tables in LOW_DB: ' + (($t -join ' ').Trim()))
  Say 'OK: databases'
} catch {
  Say 'FAILED: databases'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ---------------------------------------------------------------- config
try {
  Say '## config'
  $cfg = 'server\Config.ini'
  $t = [System.IO.File]::ReadAllText($cfg)
  if ($instance -like '*localdb*') {
    $conn = "DB_Conn = Provider='sqloledb';Data Source='$instance';Initial Catalog='LOW_DB';Integrated Security=SSPI"
  } else {
    $conn = "DB_Conn = Provider='sqloledb';Data Source='$instance';Initial Catalog='LOW_DB';User Id = 'sa';Password = 'SaPass123!'"
  }
  $t = [regex]::Replace($t, '(?m)^DB_Conn\s*=.*$', $conn)
  $t = [regex]::Replace($t, '(?m)^IP\s*=\s*[0-9.]+', 'IP = 127.0.0.1')
  [System.IO.File]::WriteAllText($cfg, $t, (New-Object System.Text.UTF8Encoding($false)))
  Get-Content $cfg | Where-Object { $_ -match 'IP|Port|DB_Conn|ChannelCount' } | ForEach-Object { Say $_ }
  Say 'OK: config'
} catch {
  Say 'FAILED: config'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ---------------------------------------------------------------- run the server
try {
  Say '## run server'
  $exe = Join-Path (Get-Location) 'server\GameServerDebug.exe'
  $log = Join-Path (Get-Location) 'server.log'
  $err = Join-Path (Get-Location) 'server.err'
  $p = Start-Process -FilePath $exe -WorkingDirectory (Join-Path (Get-Location) 'server') -PassThru -RedirectStandardOutput $log -RedirectStandardError $err -WindowStyle Hidden
  Say ('pid=' + $p.Id)
  Start-Sleep -Seconds 25
  $p.Refresh()
  Say ('alive after 25s: ' + (-not $p.HasExited))
  if ($p.HasExited) { Say ('exit code: ' + $p.ExitCode) }
  Say '--- server.log'
  if (Test-Path $log) { Get-Content $log -Tail 80 | ForEach-Object { Say $_ } } else { Say 'no server.log' }
  Say '--- server.err'
  if (Test-Path $err) { Get-Content $err -Tail 40 | ForEach-Object { Say $_ } } else { Say 'no server.err' }
  $listen = Get-NetTCPConnection -LocalPort 12000 -State Listen -ErrorAction SilentlyContinue
  Say ('listening on 12000: ' + [bool]$listen)
  if ($listen) { foreach ($c in $listen) { Say ('  listen ' + $c.LocalAddress + ':' + $c.LocalPort + ' pid=' + $c.OwningProcess) } }
  Say 'OK: run server'
} catch {
  Say 'FAILED: run server'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}
