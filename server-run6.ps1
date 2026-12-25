$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server run 5 start'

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

# ---------------------------------------------------------------- sql server: download the media, then run setup
$instance = $null
try {
  Say '## sql server'
  $svc = Get-Service -Name 'MSSQL$SQLEXPRESS' -ErrorAction SilentlyContinue
  if (-not $svc) {
    $ssei = Join-Path $env:RUNNER_TEMP 'SQL2022-SSEI-Expr.exe'
    if (-not (Test-Path $ssei)) {
      Invoke-WebRequest -Uri 'https://go.microsoft.com/fwlink/?linkid=2216019&clcid=0x409&culture=en-us&country=us' -OutFile $ssei -MaximumRedirection 8
    }
    Say ('ssei: ' + (Get-Item $ssei).Length + ' bytes')
    $media = Join-Path $env:RUNNER_TEMP 'sqlmedia'
    New-Item -ItemType Directory -Force -Path $media | Out-Null
    Say 'downloading the setup media...'
    $dl = Start-Process -FilePath $ssei -ArgumentList @('/ACTION=Download','/MEDIATYPE=Core','/QUIET','/HIDEPROGRESSBAR',('/MEDIAPATH=' + $media)) -PassThru -Wait
    Say ('download rc=' + $dl.ExitCode)
    Get-ChildItem $media -Recurse -Filter '*.exe' | ForEach-Object { Say ('  media: ' + $_.FullName + ' ' + $_.Length) }
    $setup = Get-ChildItem $media -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ieq 'setup.exe' } | Select-Object -First 1
    if (-not $setup) {
      $box = Get-ChildItem $media -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'SQLEXPR*.exe' } | Select-Object -First 1
      if (-not $box) { throw 'no SQLEXPR box in the downloaded media' }
      $xdir = Join-Path $media 'x'
      New-Item -ItemType Directory -Force -Path $xdir | Out-Null
      Say ('extracting ' + $box.Name + ' into ' + $xdir)
      $ex = Start-Process -FilePath $box.FullName -ArgumentList @('/Q',('/X:' + $xdir)) -PassThru -Wait
      Say ('extract rc=' + $ex.ExitCode)
      Say '--- extracted top level'
      Get-ChildItem $xdir -ErrorAction SilentlyContinue | Select-Object -First 15 | ForEach-Object { Say ('  ' + $_.Name) }
      $setup = Get-ChildItem $xdir -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ieq 'setup.exe' } | Select-Object -First 1
    }
    if (-not $setup) { throw 'setup.exe not found after extraction' }
    Say ('setup: ' + $setup.FullName)
    $setupArgs = @('/QS','/ACTION=Install','/FEATURES=SQLEngine','/INSTANCENAME=SQLEXPRESS','/SECURITYMODE=SQL','/SAPWD=SaPass123!','/SQLSVCACCOUNT=NT AUTHORITY\NETWORK SERVICE','/SQLSYSADMINACCOUNTS=BUILTIN\Administrators','/IACCEPTSQLSERVERLICENSETERMS','/TCPENABLED=1','/NPENABLED=1','/SQLCOLLATION=SQL_Latin1_General_CP1_CI_AS')
    $inst = Start-Process -FilePath $setup.FullName -ArgumentList $setupArgs -PassThru
    for ($i = 0; $i -lt 30; $i++) {
      Start-Sleep -Seconds 20
      $svc = Get-Service -Name 'MSSQL$SQLEXPRESS' -ErrorAction SilentlyContinue
      if ($svc) { Say ('service appeared after ' + ($i * 20) + 's: ' + $svc.Status); break }
      if ($inst.HasExited -and $i -gt 1) { Say ('setup exited rc=' + $inst.ExitCode); break }
    }
  }
  if ($svc) {
    if ($svc.Status -ne 'Running') { Start-Service 'MSSQL$SQLEXPRESS'; Start-Sleep -Seconds 15 }
    $instance = '.\SQLEXPRESS'
    Say ('instance: ' + $instance + ' status=' + (Get-Service 'MSSQL$SQLEXPRESS').Status)
    $probe = sqlcmd -S $instance -U sa -P 'SaPass123!' -Q 'SELECT 1' -h -1 2>&1
    Say ('sa login probe: ' + (($probe -join ' ').Trim()) + ' rc=' + $LASTEXITCODE)
  } else { Say 'sql express still not installed' }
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
}

# ---------------------------------------------------------------- databases
try {
  Say ('## databases on ' + $instance)
  foreach ($s in @(@('db\schema.sql',$null), @('db\clan3.sql','LOW_DB'), @('db\seed-admin.sql','LOW_DB'))) {
    if ($s[1]) { sqlcmd -S $instance -E -d $s[1] -b -i $s[0] 2>&1 | Select-Object -Last 8 | ForEach-Object { Say $_ } }
    else { sqlcmd -S $instance -E -b -i $s[0] 2>&1 | Select-Object -Last 8 | ForEach-Object { Say $_ } }
    Say ($s[0] + ' rc=' + $LASTEXITCODE)
    if ($LASTEXITCODE -ne 0) { throw ($s[0] + ' failed') }
  }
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
  Get-Content $cfg | Where-Object { $_ -match 'DB_Conn' } | ForEach-Object { Say $_ }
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
  for ($i = 1; $i -le 6; $i++) {
    Start-Sleep -Seconds 5
    $p.Refresh()
    $ls = Get-NetTCPConnection -LocalPort 12000 -State Listen -ErrorAction SilentlyContinue
    Say ('t=' + ($i*5) + 's alive=' + (-not $p.HasExited) + ' listening=' + [bool]$ls)
    if ($p.HasExited) { Say ('exit code: ' + $p.ExitCode); break }
    if ($ls) { break }
  }
  Say '--- server.log'
  if (Test-Path $log) { Get-Content $log -Tail 80 | ForEach-Object { Say $_ } } else { Say 'no server.log' }
  Say '--- server.err'
  if (Test-Path $err) { Get-Content $err -Tail 30 | ForEach-Object { Say $_ } }
  $ls = Get-NetTCPConnection -LocalPort 12000 -State Listen -ErrorAction SilentlyContinue
  Say ('final listening on 12000: ' + [bool]$ls)
  Say 'OK: run server'
} catch {
  Say 'FAILED: run server'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}
