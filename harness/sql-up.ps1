<#
  sql-up.ps1 - bring a SQL Server instance up on the runner and say which one.

  A cold windows-2022 runner is not a reliable place to install SQL Express:
  setup.exe has returned -2061893607 ("another install is in progress") on
  machines where the instance came up anyway, and the service can take a while to
  start afterwards. A flake there must not look like a code failure, so this
  script never trusts choco's exit code and always tries to leave a usable
  instance:

    1. choco install sql-server-express, twice at most, exit code ignored
    2. wait for the MSSQL$SQLEXPRESS service to exist (60s)
    3. Start-Service with a real timeout (120s, polled every 5s)
    4. probe it with sqlcmd
    5. if any of that fails, fall back to SQL Server LocalDB, which needs no
       service at all, and say so loudly

  It writes SQL_INSTANCE into GITHUB_ENV for the steps that follow and a
  "DB INSTANCE:" line into the job summary, so two runs on different databases
  can never be compared by accident.
#>
param(
  [string] $Instance = '.\SQLEXPRESS',
  [string] $LocalDb  = '(localdb)\MSSQLLocalDB',
  # skip SQL Express entirely and use LocalDB: how the fallback path is proved
  # without waiting for a runner that happens to fail the install
  [switch] $ForceLocalDb
)

$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Note($m) { Write-Host $m; if ($sum) { $m | Out-File -FilePath $sum -Append -Encoding utf8 } }

function Probe([string] $inst) {
  $o = & sqlcmd -S $inst -E -l 20 -Q "SELECT 1" 2>&1
  $rc = $LASTEXITCODE
  if ($rc -eq 0) { return $true }
  foreach ($l in $o) { if ([string]$l) { Write-Host ('  probe: ' + [string]$l) } }
  return $false
}

function WaitForService([string] $name, [int] $seconds) {
  $deadline = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $deadline) {
    $s = Get-Service -Name $name -ErrorAction SilentlyContinue
    if ($s) { return $s }
    Start-Sleep -Seconds 5
  }
  return $null
}

function StartSqlService([string] $name, [int] $seconds) {
  $deadline = (Get-Date).AddSeconds($seconds)
  $attempt = 0
  while ((Get-Date) -lt $deadline) {
    $attempt++
    $s = Get-Service -Name $name -ErrorAction SilentlyContinue
    if ($s -and $s.Status -eq 'Running') { Note ('  service ' + $name + ' is running'); return $true }
    try { Start-Service -Name $name -ErrorAction Stop } catch { Note ('  start attempt ' + $attempt + ': ' + $_.Exception.Message) }
    Start-Sleep -Seconds 5
    $s = Get-Service -Name $name -ErrorAction SilentlyContinue
    if ($s -and $s.Status -eq 'Running') { Note ('  service ' + $name + ' came up after ' + $attempt + ' attempt(s)'); return $true }
  }
  return $false
}

$chosen = $null

if ($ForceLocalDb) {
  Note 'ForceLocalDb: skipping SQL Express entirely'
}

for ($try = 1; $try -le 2 -and -not $ForceLocalDb; $try++) {
  Note ('choco install sql-server-express, attempt ' + $try)
  & choco install sql-server-express -y --no-progress --force 2>&1 | ForEach-Object { Write-Host $_ }
  Note ('  choco rc=' + $LASTEXITCODE + ' (ignored on purpose)')

  $svc = WaitForService 'MSSQL$SQLEXPRESS' 60
  if ($svc) {
    Note ('  service present, status ' + $svc.Status)
    [void](StartSqlService 'MSSQL$SQLEXPRESS' 120)
  } else {
    Note '  the service never appeared'
  }

  if (Probe $Instance) { $chosen = $Instance; break }
  Note ('  sqlcmd cannot reach ' + $Instance + ' yet')
  Start-Sleep -Seconds 10
}

# say why, not just that: the service's own error is in the Application log
function ShowSqlWhy {
  try {
    $ev = Get-WinEvent -LogName Application -MaxEvents 200 -ErrorAction Stop | Where-Object { $_.ProviderName -like '*MSSQL*' } | Select-Object -First 6
    if ($ev) { foreach ($e in $ev) { Note ('  event: ' + $e.TimeCreated + ' ' + $e.ProviderName + ' ' + $e.Id + ' ' + ([string]$e.Message).Split([char]10)[0]) } }
    else { Note '  no MSSQL events in the Application log' }
  } catch { Note ('  could not read the event log: ' + $_.Exception.Message) }
  $o = & sqllocaldb info 2>&1
  foreach ($l in $o) { Note ('  localdb: ' + [string]$l) }
}

if (-not $chosen) {
  Note 'SQL Express did not come up: falling back to LocalDB'
  if (Get-Command sqllocaldb -ErrorAction SilentlyContinue) {
    & sqllocaldb create MSSQLLocalDB 2>&1 | ForEach-Object { Write-Host $_ }
    & sqllocaldb start  MSSQLLocalDB 2>&1 | ForEach-Object { Write-Host $_ }
  } else {
    Note '  sqllocaldb is not on the path'
  }
  if (Probe $LocalDb) {
    $chosen = $LocalDb
  } else {
    ShowSqlWhy
    Note 'DB INSTANCE: none - SQL Express and LocalDB both failed'
    exit 1
  }
  Note ('DB INSTANCE: ' + $chosen + '  *** FALLBACK: this run used LocalDB, not SQL Express ***')
  Note 'Every schema, migration and query below ran on LocalDB. Do not compare this run with one that says SQLEXPRESS.'
} else {
  Note ('DB INSTANCE: ' + $chosen)
}

if ($env:GITHUB_ENV) { 'SQL_INSTANCE=' + $chosen | Out-File -FilePath $env:GITHUB_ENV -Append -Encoding utf8 }
& sqlcmd -S $chosen -E -l 20 -Q "SELECT @@VERSION" 2>&1 | ForEach-Object { Note ('sql: ' + [string]$_) }
exit 0
