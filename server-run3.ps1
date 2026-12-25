$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server run start'

# ---------------------------------------------------------------- download
try {
  Say '## download'
  $ProgressPreference = 'SilentlyContinue'
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-server.zip' -OutFile 'srv.zip' -MaximumRedirection 5
  Invoke-WebRequest -Uri 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-databases.zip' -OutFile 'db.zip' -MaximumRedirection 5
  Expand-Archive -Path 'srv.zip' -DestinationPath 'server' -Force
  Expand-Archive -Path 'db.zip' -DestinationPath 'db' -Force
  Say ('server files: ' + (Get-ChildItem 'server' -Recurse -File | Measure-Object).Count)
  Say ('db files: ' + ((Get-ChildItem 'db' -File | ForEach-Object { $_.Name }) -join ', '))
  Say 'OK: download'
} catch {
  Say 'FAILED: download'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

Say '## probe: what sql exists on this runner'
foreach ($svc in (Get-Service | Where-Object { $_.Name -like '*SQL*' } | Select-Object -First 12)) { Say ('service ' + $svc.Name + ' ' + $svc.Status) }
$cmd = Get-Command sqlcmd -ErrorAction SilentlyContinue
Say ('sqlcmd: ' + ($(if ($cmd) { $cmd.Source } else { 'not on PATH' })))
$ldb = Get-Command sqllocaldb -ErrorAction SilentlyContinue
Say ('sqllocaldb: ' + ($(if ($ldb) { $ldb.Source } else { 'not on PATH' })))
if ($ldb) { Say ('localdb instances: ' + ((& sqllocaldb info) -join ', ')) }
foreach ($p in @('C:\Program Files\Microsoft SQL Server','C:\Program Files (x86)\Microsoft SQL Server')) { if (Test-Path $p) { Say ('dir ' + $p + ': ' + ((Get-ChildItem $p -Directory | ForEach-Object { $_.Name }) -join ', ')) } }
Say 'OK: probe'

# ---------------------------------------------------------------- sql server
try {
  Say '## sql server install'
  $svc = Get-Service -Name 'MSSQL$SQLEXPRESS' -ErrorAction SilentlyContinue
  if ($svc) {
    Say 'SQL Express already installed'
  } else {
    choco install sqlserver-express -y --no-progress --ignore-checksums 2>&1 | ForEach-Object { Write-Host $_ }
    $svc = Get-Service -Name 'MSSQL$SQLEXPRESS' -ErrorAction SilentlyContinue
  }
  if (-not $svc) { throw 'MSSQL$SQLEXPRESS service not found after install' }
  Say ('service: ' + $svc.Status)
  if ($svc.Status -ne 'Running') { Start-Service 'MSSQL$SQLEXPRESS'; Start-Sleep -Seconds 10 }
  Say 'OK: sql server install'
} catch {
  Say 'FAILED: sql server install'
  Say ('error: ' + $_.Exception.Message)
  Say 'fallback needed: LocalDB'
  exit 1
}

# ---------------------------------------------------------------- mixed auth + sa
try {
  Say '## enable sql login'
  $key = Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server' -ErrorAction SilentlyContinue |
         Where-Object { $_.PSChildName -match '^MSSQL\d+\.SQLEXPRESS$' } | Select-Object -First 1
  if ($key) {
    $path = Join-Path $key.PSPath 'MSSQLServer'
    Set-ItemProperty -Path $path -Name LoginMode -Value 2 -ErrorAction SilentlyContinue
    Say ('LoginMode set on ' + $path)
  } else { Say 'MSSQLxx.SQLEXPRESS key not found, mixed mode not set' }
  Restart-Service 'MSSQL$SQLEXPRESS' -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 12
  $pwd = 'SaPass123!'
  sqlcmd -S '.\SQLEXPRESS' -E -b -Q "ALTER LOGIN sa WITH PASSWORD='$pwd'; ALTER LOGIN sa ENABLE;" 2>&1 | ForEach-Object { Say $_ }
  Say ('sqlcmd rc=' + $LASTEXITCODE)
  $probe = sqlcmd -S '.\SQLEXPRESS' -U sa -P $pwd -b -Q "SELECT name FROM sys.databases" -h -1 2>&1
  Say ('sql login probe: ' + ($probe -join ' | '))
  Say 'OK: enable sql login'
} catch {
  Say 'FAILED: enable sql login'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ---------------------------------------------------------------- databases
try {
  Say '## databases'
  sqlcmd -S '.\SQLEXPRESS' -E -b -i 'db\schema.sql' 2>&1 | Select-Object -Last 25 | ForEach-Object { Say $_ }
  Say ('schema rc=' + $LASTEXITCODE)
  if ($LASTEXITCODE -ne 0) { throw 'schema.sql failed' }
  sqlcmd -S '.\SQLEXPRESS' -E -d LOW_DB -b -i 'db\clan3.sql' 2>&1 | Select-Object -Last 15 | ForEach-Object { Say $_ }
  Say ('clan3 rc=' + $LASTEXITCODE)
  if ($LASTEXITCODE -ne 0) { throw 'clan3.sql failed' }
  sqlcmd -S '.\SQLEXPRESS' -E -d LOW_DB -b -i 'db\seed-admin.sql' 2>&1 | Select-Object -Last 15 | ForEach-Object { Say $_ }
  Say ('seed rc=' + $LASTEXITCODE)
  if ($LASTEXITCODE -ne 0) { throw 'seed-admin.sql failed' }
  $t = sqlcmd -S '.\SQLEXPRESS' -d LOW_DB -E -b -Q "SELECT COUNT(*) FROM sys.tables" -h -1 2>&1
  Say ('tables in LOW_DB: ' + ($t -join ' '))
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
  $t = [regex]::Replace($t, "Data Source='[^']*'", "Data Source='.\\SQLEXPRESS'")
  $t = [regex]::Replace($t, "Password = '[^']*'", "Password = 'SaPass123!'")
  $t = [regex]::Replace($t, "IP = [0-9.]+", "IP = 127.0.0.1")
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
  if (-not (Test-Path $exe)) { throw 'GameServerDebug.exe missing' }
  $log = Join-Path (Get-Location) 'server.log'
  $err = Join-Path (Get-Location) 'server.err'
  $p = Start-Process -FilePath $exe -WorkingDirectory (Join-Path (Get-Location) 'server') -PassThru -RedirectStandardOutput $log -RedirectStandardError $err -WindowStyle Hidden
  Say ('pid=' + $p.Id)
  Start-Sleep -Seconds 25
  $p.Refresh()
  Say ('alive after 25s: ' + (-not $p.HasExited))
  if ($p.HasExited) { Say ('exit code: ' + $p.ExitCode) }
  Say '--- server.log'
  if (Test-Path $log) { Get-Content $log -Tail 60 | ForEach-Object { Say $_ } } else { Say 'no server.log' }
  Say '--- server.err'
  if (Test-Path $err) { Get-Content $err -Tail 40 | ForEach-Object { Say $_ } } else { Say 'no server.err' }
  $listen = Get-NetTCPConnection -LocalPort 12000 -State Listen -ErrorAction SilentlyContinue
  Say ('listening on 12000: ' + [bool]$listen)
  if ($listen) { foreach ($c in $listen) { Say ('  listen ' + $c.LocalAddress + ':' + $c.LocalPort + ' pid=' + $c.OwningProcess) } }
  if (-not $p.HasExited) { Say 'server still running, left running for the next step' }
  Say 'OK: run server'
} catch {
  Say 'FAILED: run server'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}
