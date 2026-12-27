<#
  run-harness.ps1 - start GameServer.exe, prove it stays up, then drive the
  packet client against it.

  Writes the proof to the job summary: the pid, the seconds it survived, the
  listening socket, the server's own start line, and then the full client
  transcript. Exits 1 if the server never came up, so a dead server is a red
  run and not a quiet one.
#>
param(
  [string] $RunDir = 'run',
  [int]    $Port = 12000,
  [int]    $AliveSeconds = 20,
  [string] $StepsFile = 'harness/steps-default.txt',
  [string] $Steps = '',
  [string] $TranscriptPath = 'harness/transcript.txt'
)

$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Note([string] $m) { Write-Host $m; if ($sum) { $m | Out-File -FilePath $sum -Append -Encoding utf8 } }

if (-not (Test-Path $RunDir)) { Note ('STOP: no run directory ' + $RunDir); exit 1 }
$wd = (Resolve-Path $RunDir).Path
$exe = Join-Path $wd 'GameServer.exe'
if (-not (Test-Path $exe)) { Note ('STOP: ' + $exe + ' is missing - the build did not put it there'); exit 1 }

Note ('## harness: server on port ' + $Port + ' for at least ' + $AliveSeconds + 's, then the client')
Note ('exe: ' + $exe + ' (' + (Get-Item $exe).Length + ' bytes)')

# a port already in use would look like the server came up when it did not
$pre = netstat -ano | Select-String 'LISTENING' | Select-String (':' + $Port + '\s')
if ($pre) { Note ('port ' + $Port + ' was already listening before the server started:'); foreach ($l in $pre) { Note ('  ' + ($l.Line -replace '\s+', ' ')) } }

$out = Join-Path $wd 'stdout.txt'
$err = Join-Path $wd 'stderr.txt'
Remove-Item $out, $err -ErrorAction SilentlyContinue

$p = Start-Process -FilePath $exe -WorkingDirectory $wd -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -WindowStyle Hidden
Note ('started pid ' + $p.Id + ' at ' + (Get-Date).ToString('HH:mm:ss'))

$listenLine = ''
$diedAt = 0
$upAt = 0
for ($i = 1; $i -le $AliveSeconds; $i++) {
  Start-Sleep -Seconds 1
  if ($p.HasExited) { $diedAt = $i; break }
  if (-not $listenLine) {
    $l = netstat -ano | Select-String 'LISTENING' | Select-String (':' + $Port + '\s') | Select-Object -First 1
    if ($l) { $listenLine = ($l.Line -replace '\s+', ' '); $upAt = $i }
  }
}

$alive = -not $p.HasExited
Note ('alive after ' + $AliveSeconds + 's: ' + $alive)
if ($diedAt -gt 0) { Note ('DIED at second ' + $diedAt + ', exit code ' + $p.ExitCode) }
if ($upAt -gt 0) { Note ('listening on ' + $Port + ' after ' + $upAt + 's: ' + $listenLine) }
else { Note ('nothing listening on ' + $Port) }

$serverSaid = ''
if (Test-Path $out) {
  $txt = Get-Content -Path $out -Raw -ErrorAction SilentlyContinue
  if ($txt) {
    foreach ($needle in @('Server Start', 'Starting Sudden Attack', 'ServerStart')) {
      if ($txt -match [regex]::Escape($needle)) { $serverSaid = $needle; break }
    }
  }
}
Note ('server log line found: ' + ($(if ($serverSaid) { $serverSaid } else { 'none yet' })))

$up = $alive -and ($upAt -gt 0)
Note ('SERVER_UP=' + $up)
if (-not $up) {
  Note '--- STDOUT so far ---'
  if (Test-Path $out) { Get-Content $out -Tail 40 | ForEach-Object { Note ('  |' + $_) } }
  Note '--- STDERR so far ---'
  if (Test-Path $err) { Get-Content $err -Tail 40 | ForEach-Object { Note ('  |' + $_) } }
  if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
  Note 'the server did not come up: the client is not run'
  exit 1
}

# ------------------------------------------------------------------ client
$clientArgs = @('-NoProfile', '-File', (Join-Path (Resolve-Path 'harness').Path 'packet-client.ps1'),
  '-Port', $Port, '-Server', '127.0.0.1', '-TranscriptPath', $TranscriptPath, '-NoSummary')
if ($Steps) { $clientArgs += @('-Steps', $Steps) } else { $clientArgs += @('-StepsFile', $StepsFile) }
Note ('running: pwsh ' + ($clientArgs -join ' '))

$clientOut = & pwsh @clientArgs 2>&1
$clientRc = $LASTEXITCODE
# the client prints to stdout and writes the transcript file; this step is the
# only writer of the job summary, so two processes never touch that file at once
foreach ($l in $clientOut) { Note ([string]$l) }
Note ('client exit code: ' + $clientRc)

Start-Sleep -Seconds 2
$aliveAfter = -not $p.HasExited
Note ('alive after the client: ' + $aliveAfter)
if (-not $aliveAfter) { Note ('EXITCODE=' + $p.ExitCode) }
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force; Note 'server stopped by the harness' }

# the traced build prints one SG line per packet in each direction; pull them
# out so the packet order is readable without the rest of the log
$trace = @()
if (Test-Path $out) {
  $trace = @(Get-Content -Path $out | Where-Object { $_ -match '^SG\s' })
}
Note ('--- SG trace (' + $trace.Count + ' lines, server side, both directions) ---')
if ($trace.Count -eq 0) {
  Note '  (none: the run used an untraced build, or the server printed nothing)'
} else {
  foreach ($l in $trace) { Note ('  ' + $l) }
}

# the server writes its own Dev/DB lines through IConsole, which lands in files
# under the run folder rather than on stdout: print them, that is the server's
# own account of what it did with each packet
# IConsole writes to Event.txt in the working folder (Dispatcher/Console/Provider.cpp),
# so that file holds the server's own Dev/DB lines
$eventFile = Join-Path $wd 'Event.txt'
if (Test-Path $eventFile) {
  Note ('--- Event.txt (' + (Get-Item $eventFile).Length + ' bytes, the server''s own log) ---')
  Get-Content $eventFile -Tail 120 -ErrorAction SilentlyContinue | ForEach-Object { Note ('  |' + $_) }
} else {
  Note '--- Event.txt: not created ---'
}

$logDir = Join-Path $wd 'log'
if (Test-Path $logDir) {
  $logs = @(Get-ChildItem $logDir -File -Recurse -ErrorAction SilentlyContinue | Sort-Object LastWriteTime)
  Note ('--- server log files (' + $logs.Count + ') ---')
  foreach ($f in $logs) {
    Note ('  file: ' + $f.Name + ' (' + $f.Length + ' bytes)')
    Get-Content $f.FullName -Tail 60 -ErrorAction SilentlyContinue | ForEach-Object { Note ('  |' + $_) }
  }
} else {
  Note '--- server log files: none (no run/log folder) ---'
}

Note '--- STDOUT (verbatim) ---'
if (Test-Path $out) { Get-Content $out -Tail 80 | ForEach-Object { Note ('  |' + $_) } } else { Note '  (no stdout file)' }
Note '--- STDERR (verbatim) ---'
if (Test-Path $err) { Get-Content $err -Tail 40 | ForEach-Object { Note ('  |' + $_) } } else { Note '  (no stderr file)' }

exit 0
