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
  [int]    $ServeMinutes = 0,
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

# the 106 laid out field by field at the offsets the SAREVO client parses, so a
# field that landed in the wrong place is visible instead of hidden in the hex

# the extra transcripts, one client run each: the room two-player flow, the shop
# and the inventory. Each gets its own transcript file; the second socket the room
# steps use comes from packet-client.ps1's open2/send2/read2 verbs.
foreach ($extraSteps in @('steps-room2.txt', 'steps-shop.txt', 'steps-inv.txt', 'steps-clan.txt', 'steps-match.txt', 'steps-match-solo.txt', 'steps-nat-tunnel.txt', 'steps-nat-two.txt', 'steps-host-change.txt', 'steps-host-migrate.txt')) {
  $p2 = Join-Path (Resolve-Path 'harness').Path $extraSteps
  if (-not (Test-Path $p2)) { Note ('--- ' + $extraSteps + ': not in this branch, skipped ---'); continue }
  Note ('--- ' + $extraSteps + ' ---')
  $xArgs = @('-NoProfile', '-File', (Join-Path (Resolve-Path 'harness').Path 'packet-client.ps1'),
    '-Port', $Port, '-Server', '127.0.0.1', '-StepsFile', $p2, '-TranscriptPath', ($TranscriptPath + '.' + $extraSteps), '-NoSummary')
  $xOut = & pwsh @xArgs 2>&1
  foreach ($l in $xOut) { Note ([string]$l) }
  Note ($extraSteps + ' client exit code: ' + $LASTEXITCODE)
}

$dump = Join-Path (Resolve-Path 'harness').Path 'dump-106.ps1'
# the child must not touch the summary file: the parent is the only writer,
# and a second writer fails with "being used by another process"
if (Test-Path $dump) {
  $keep = $env:GITHUB_STEP_SUMMARY
  $env:GITHUB_STEP_SUMMARY = ''
  & pwsh -NoProfile -File $dump -TranscriptPath $TranscriptPath 2>&1 | ForEach-Object { Note ([string]$_) }
  $env:GITHUB_STEP_SUMMARY = $keep
}

# serve mode: keep the server up behind a public tunnel so a real client can
# reach it, then hold the job for the requested minutes
if ($ServeMinutes -gt 0) {
  Note ('--- serving for ' + $ServeMinutes + ' minutes ---')
  $sshExe = 'C:\Program Files\Git\usr\bin\ssh.exe'
  if (-not (Test-Path $sshExe)) { $sshExe = 'C:\Program Files\Git\bin\ssh.exe' }
  Note ('ssh: ' + $sshExe + ' exists=' + (Test-Path $sshExe))
  # pinggy: free tcp tunnel, no account. The MSYS ssh prints the address, the
  # Windows one does not, which is why serve-public10 uses this one too.
  $tunOut = Join-Path $wd 'tun.log'
  $tunErr = Join-Path $wd 'tun.err'
  $tunArgs = @('-T', '-o', 'StrictHostKeyChecking=no', '-o', 'ServerAliveInterval=20',
               '-p', '443', ('-R0:localhost:' + $Port), 'tcp@a.pinggy.io')
  Start-Process -FilePath $sshExe -ArgumentList $tunArgs -RedirectStandardOutput $tunOut -RedirectStandardError $tunErr -NoNewWindow
  $found = $null
  for ($i = 0; $i -lt 20; $i++) {
    Start-Sleep -Seconds 4
    $raw = ''
    foreach ($f in @($tunOut, $tunErr)) { if (Test-Path $f) { $raw += [string](Get-Content $f -Raw) } }
    $m = [regex]::Match($raw, 'tcp://[A-Za-z0-9.\-]+:\d+')
    if ($m.Success) { $found = $m.Value; break }
  }
  if ($found) { Note ('PUBLIC ADDRESS: ' + $found) } else { Note 'PUBLIC ADDRESS: none printed yet' }
  # the address is also posted to a public topic, because a job summary only becomes
  # readable once the job ends, by which time the tunnel is gone
  if ($found -and $env:TUNNEL_TOPIC) {
    try {
      $msg = $found + ' started=' + (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') + ' minutes=' + $ServeMinutes
      Invoke-RestMethod -Method Post -Uri ('https://ntfy.sh/' + $env:TUNNEL_TOPIC) -Body $msg -ContentType 'text/plain' -TimeoutSec 25 | Out-Null
      Note 'PUBLIC ADDRESS posted to the tunnel topic'
    } catch { Note ('PUBLIC ADDRESS post failed: ' + $_.Exception.Message) }
  }
  $raw = ''
  foreach ($f in @($tunOut, $tunErr)) { if (Test-Path $f) { $raw += [string](Get-Content $f -Raw) } }
  ($raw -replace '[^\x20-\x7E]', ' ') -split "`n" | Select-Object -First 20 | ForEach-Object { Note ('TUN ' + $_.Trim()) }
  Note ('server alive while serving: ' + (-not $p.HasExited))
  Start-Sleep -Seconds ($ServeMinutes * 60)
  Note ('serving window over, server alive: ' + (-not $p.HasExited))
}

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
