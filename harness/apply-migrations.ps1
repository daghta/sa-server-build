<#
  apply-migrations.ps1 - apply sql/migrations/*.sql to SQL Express, in name order,
  once each, and say what happened.

  The runner's database is fresh every run, but his is not: a migration has to be
  safe on a database that already holds what it adds, and this script has to be
  safe on a database that already has the migration. Both are enforced here by the
  ledger dbo.SA_MIGRATIONS (name + sha256 + when it ran), which is created on the
  first run.

  A migration whose file changed after it was applied is reported and NOT re-run:
  rewriting a migration that is already out in the world is how databases drift.
  Add a new file instead.
#>
param(
  [string] $Server   = $(if ($env:SQL_INSTANCE) { $env:SQL_INSTANCE } else { '.\SQLEXPRESS' }),
  [string] $Database = 'SA2009',
  [string] $Dir      = 'sql/migrations',
  [string] $Only     = ''
)

$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Note($m) { Write-Host $m; if ($sum) { $m | Out-File -FilePath $sum -Append -Encoding utf8 } }

function Sql([string] $query, [string] $db) {
  $sa = @('-S', $Server, '-E', '-l', '30', '-b', '-h', '-1', '-W')
  if ($db) { $sa += @('-d', $db) }
  $sa += @('-Q', $query)
  return (& sqlcmd @sa 2>&1)
}

Note ('--- migrations in ' + $Dir + ' ---')
if (-not (Test-Path $Dir)) { Note ('no ' + $Dir + ': nothing to apply'); exit 0 }

$ledger = @"
SET NOCOUNT ON;
IF OBJECT_ID(N'dbo.SA_MIGRATIONS', N'U') IS NULL
BEGIN
  CREATE TABLE dbo.SA_MIGRATIONS (
    name       NVARCHAR(200) NOT NULL PRIMARY KEY,
    sha256     CHAR(64)      NOT NULL,
    applied_at DATETIME2(0)  NOT NULL CONSTRAINT DF_SA_MIGRATIONS_applied_at DEFAULT SYSUTCDATETIME()
  );
  PRINT 'ledger created';
END
"@
$o = Sql $ledger $Database
foreach ($l in $o) { if ([string]$l -and ([string]$l).Trim()) { Note ('  ledger: ' + [string]$l) } }

$files = @(Get-ChildItem $Dir -Filter *.sql -File | Sort-Object Name)
if ($Only) { $files = @($files | Where-Object { $_.Name -like ('*' + $Only + '*') }) }
if ($files.Count -eq 0) { Note 'no migration files matched'; exit 0 }

$applied = 0; $skipped = 0; $failed = 0
foreach ($f in $files) {
  $hash = (Get-FileHash $f.FullName -Algorithm SHA256).Hash.ToLower()
  $name = $f.Name.Replace("'", "''")
  $have = Sql ("SET NOCOUNT ON; SELECT sha256 FROM dbo.SA_MIGRATIONS WHERE name = N'" + $name + "';") $Database
  $have = ($have | Where-Object { $_ -and ([string]$_).Trim() -ne '' } | Select-Object -First 1)
  if ($have) {
    $h = ([string]$have).Trim()
    if ($h -eq $hash) {
      Note ('  ' + $f.Name + '  already applied (' + $hash.Substring(0, 12) + ')')
    } else {
      Note ('  ' + $f.Name + '  CHANGED since it was applied: ledger ' + $h.Substring(0, 12) + ', file ' + $hash.Substring(0, 12) + ' - not re-run, add a new migration instead')
    }
    $skipped++
    continue
  }
  Note ('  ' + $f.Name + '  applying (' + $hash.Substring(0, 12) + ')')
  $o = & sqlcmd -S $Server -E -d $Database -b -l 60 -i $f.FullName 2>&1
  $rc = $LASTEXITCODE
  foreach ($l in $o) { if ([string]$l -and ([string]$l).Trim()) { Note ('    | ' + [string]$l) } }
  if ($rc -ne 0) { Note ('STOP: ' + $f.Name + ' failed, rc=' + $rc); $failed++; break }
  $o = Sql ("SET NOCOUNT ON; INSERT INTO dbo.SA_MIGRATIONS (name, sha256) VALUES (N'" + $name + "', '" + $hash + "');") $Database
  if ($LASTEXITCODE -ne 0) {
    foreach ($l in $o) { if ([string]$l -and ([string]$l).Trim()) { Note ('    | ' + [string]$l) } }
    Note 'STOP: the migration ran but could not be recorded'; $failed++; break
  }
  $applied++
}

Note ('--- ' + $applied + ' applied, ' + $skipped + ' already there, ' + $failed + ' failed ---')
if ($failed -gt 0) { exit 1 }
exit 0
