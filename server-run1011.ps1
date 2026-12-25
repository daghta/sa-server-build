$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server build 13: record MEMENTO qualified as IPlayer::MEMENTO (build 13)'

try {
  Say '## download the server source'
  $ProgressPreference = 'SilentlyContinue'
  Invoke-WebRequest -Uri 'https://github.com/daghta/sa-server-build/releases/download/source-v1/server-src.zip' -OutFile 'srvsrc.zip' -MaximumRedirection 5
  Say ('zip bytes: ' + (Get-Item 'srvsrc.zip').Length)
  Expand-Archive -Path 'srvsrc.zip' -DestinationPath 'srv' -Force
  $files = (Get-ChildItem 'srv' -Recurse -File | Measure-Object).Count
  $cpps = (Get-ChildItem 'srv' -Recurse -Filter '*.cpp' | Measure-Object).Count
  Say ('files: ' + $files + ' ; cpp: ' + $cpps)
  if (-not (Test-Path 'srv\GameServer\GameServer.vcxproj')) { throw 'GameServer.vcxproj is not in the source zip' }
  Say 'OK: download the server source'
} catch { Say 'FAILED: download the server source'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## apply the bighead patch'
  Push-Location 'srv'
  & git init -q . 2>&1 | Out-Null
  & git apply -p1 --verbose '..\bighead4.patch' 2>&1 | ForEach-Object { Say $_ }
  $rc = $LASTEXITCODE
  Pop-Location
  Say ('git apply rc=' + $rc)
  if ($rc -ne 0) { throw ('patch did not apply rc=' + $rc) }
  $k = Get-Content 'srv\GameServer\Player\State\Play\CommonProcess\OnKill.cpp' -Raw
  if ($k -notmatch 'BigHead') { throw 'OnKill.cpp does not mention BigHead after the patch' }
  Say 'OK: apply the bighead patch'
} catch { Say 'FAILED: apply the bighead patch'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## apply the vampire patch on top of bighead'
  Push-Location 'srv'
  & git apply -p1 --verbose '..\vampire-server.patch' 2>&1 | ForEach-Object { Say $_ }
  $rcV = $LASTEXITCODE
  Pop-Location
  Say ('vampire git apply rc=' + $rcV)
  if ($rcV -ne 0) { throw ('vampire patch did not apply rc=' + $rcV) }
  $v = Get-Content 'srv\GameServer\Player\State\Play\CommonProcess\OnKill.cpp' -Raw
  if ($v -notmatch 'Vampire') { throw 'OnKill.cpp does not mention Vampire after the patch' }
  if ($v -notmatch 'BigHead') { throw 'OnKill.cpp lost its bighead hook' }
  Say 'OK: apply the vampire patch'
} catch { Say 'FAILED: apply the vampire patch'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## apply the record patch on top of vampire'
  Push-Location 'srv'
  & git apply -p1 --verbose '..\record-server.patch' 2>&1 | ForEach-Object { Say $_ }
  $rcR = $LASTEXITCODE
  Pop-Location
  Say ('record git apply rc=' + $rcR)
  if ($rcR -ne 0) { throw ('record patch did not apply rc=' + $rcR) }
  if (-not (Test-Path 'srv\GameServer\Record\Provider.cpp')) { throw 'Record\Provider.cpp is missing after the patch' }
  # two compile fixes the record patch needs on this source:
  #   MEMENTO is not a type here (the class is Memento), and CINT is
  #   "typedef const INT" so a loop counter cannot be CINT.
  $rp = 'srv\GameServer\Record\Provider.cpp'
  $rt = Get-Content $rp -Raw
  # MEMENTO is a member typedef of IPlayer (IPlayer::MEMENTO = Player::Memento),
  # so the unqualified name does not resolve inside GameServer::Record.
  $n1 = ([regex]::Matches($rt, 'MEMENTO \*')).Count
  $rt = $rt -replace 'MEMENTO \*', 'IPlayer::MEMENTO *'
  $n2 = ([regex]::Matches($rt, 'for\( CINT i = 0;')).Count
  $rt = $rt -replace 'for\( CINT i = 0;', 'for( INT i = 0;'
  Set-Content -Path $rp -Value $rt -NoNewline
  Say ('record fixes: MEMENTO->IPlayer::MEMENTO ' + $n1 + ' place(s), CINT->INT ' + $n2 + ' loop(s)')
  if ($n1 -lt 1) { throw 'MEMENTO was not found in Record\Provider.cpp' }
  if ($n2 -lt 2) { throw 'the CINT loop counters were not found in Record\Provider.cpp' }
  Say 'OK: apply the record patch'
} catch { Say 'FAILED: apply the record patch'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## add the new provider files'
  if (-not (Test-Path 'srv\GameServer\BigHead')) { New-Item -ItemType Directory -Path 'srv\GameServer\BigHead' -Force | Out-Null }
  Copy-Item 'bighead4-Provider.h' 'srv\GameServer\BigHead\Provider.h' -Force
  Copy-Item 'bighead4-Provider.cpp' 'srv\GameServer\BigHead\BigHeadProvider.cpp' -Force
  Say ('copied Provider.h (' + (Get-Item 'srv\GameServer\BigHead\Provider.h').Length + ' bytes)')
  Say ('copied BigHeadProvider.cpp (' + (Get-Item 'srv\GameServer\BigHead\BigHeadProvider.cpp').Length + ' bytes)')
  $proj = 'srv\GameServer\GameServer.vcxproj'
  $p = Get-Content $proj -Raw
  if ($p -notmatch 'BigHead\\Provider\.cpp') { throw 'GameServer.vcxproj does not list BigHead\Provider.cpp' }
  # Player\Provider.cpp also produces Provider.obj, so the bighead source is
  # compiled under its own name instead: BigHead\BigHeadProvider.cpp.
  $p = $p -replace '(?m)^\s*<ClCompile Include="BigHead\\Provider\.cpp" />[ \t]*\r?\n', ''
  $p = $p -replace '(\s*<ClCompile Include="Player\\Memento\.cpp" />)', ('$1' + "`r`n    <ClCompile Include=`"BigHead\BigHeadProvider.cpp`" />")
  Set-Content -Path $proj -Value $p -NoNewline
  $q = Get-Content $proj -Raw
  if ($q -match 'BigHead\\Provider\.cpp') { throw 'the old BigHead\Provider.cpp entry is still in the project' }
  if ($q -notmatch 'BigHead\\BigHeadProvider\.cpp') { throw 'the project does not list BigHead\BigHeadProvider.cpp' }
  Say 'project lists BigHead\BigHeadProvider.cpp and not BigHead\Provider.cpp'
  if (-not (Test-Path 'srv\GameServer\Vampire')) { New-Item -ItemType Directory -Path 'srv\GameServer\Vampire' -Force | Out-Null }
  Copy-Item 'vampire-Provider.h' 'srv\GameServer\Vampire\Provider.h' -Force
  Copy-Item 'vampire-Provider.cpp' 'srv\GameServer\Vampire\Provider.cpp' -Force
  Say ('copied Vampire\Provider.h (' + (Get-Item 'srv\GameServer\Vampire\Provider.h').Length + ' bytes)')
  Say ('copied Vampire\Provider.cpp (' + (Get-Item 'srv\GameServer\Vampire\Provider.cpp').Length + ' bytes)')
  if ((Get-Content 'srv\GameServer\GameServer.vcxproj' -Raw) -notmatch 'Vampire\\Provider\.cpp') { throw 'the project does not list Vampire\Provider.cpp' }
  Say 'OK: add the new provider files'
} catch { Say 'FAILED: add the new provider files'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## table.ini section'
  $tbl = 'srv\Table.ini'
  $section = Get-Content 'bighead4-Table.ini' -Raw
  # the parent asked to keep HAMMER_ONLY off: there is no hammer weapon in this build
  $section = $section -replace '(?m)^HAMMER_ONLY\s*=.*$', 'HAMMER_ONLY=0'
  if (Test-Path $tbl) {
    Add-Content -Path $tbl -Value "`r`n" -Encoding ascii
    Add-Content -Path $tbl -Value $section -Encoding ascii
    Say 'appended [BIGHEAD] to the existing Table.ini'
  } else {
    Set-Content -Path $tbl -Value $section -Encoding ascii
    Say 'no Table.ini in the source, wrote one with the [BIGHEAD] section'
  }
  Get-Content $tbl | Select-String -Pattern '^\[BIGHEAD\]','^HAMMER_ONLY','^ENABLE','^ROOM_KEY' | ForEach-Object { Say $_.Line }
  $vsec = Get-Content 'vampire-Table.ini' -Raw
  if (Test-Path 'srv\Table.ini') {
    Add-Content -Path 'srv\Table.ini' -Value "`r`n" -Encoding ascii
    Add-Content -Path 'srv\Table.ini' -Value $vsec -Encoding ascii
  } else {
    Set-Content -Path 'srv\Table.ini' -Value $vsec -Encoding ascii
  }
  Get-Content 'srv\Table.ini' | Select-String -Pattern '^\[VAMPIRE\]','^ROOM_KEY','^HOST_SEC','^CONVERT_SEC' | ForEach-Object { Say $_.Line }
  $rsec = Get-Content 'record-Table.ini' -Raw
  Add-Content -Path 'srv\Table.ini' -Value "`r`n" -Encoding ascii
  Add-Content -Path 'srv\Table.ini' -Value $rsec -Encoding ascii
  Get-Content 'srv\Table.ini' | Select-String -Pattern '^\[RECORD\]','^SP_NAME','^ENABLE' | ForEach-Object { Say $_.Line }
  Say 'OK: table.ini section'
} catch { Say 'FAILED: table.ini section'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## CPSSOLib stand-in'
  # The original CPSSOLib_MT.lib is not in the source archive (only the header
  # is).  This file implements the two declared functions so the project links.
  Copy-Item 'bighead4-CPSSOLib.cpp' 'srv\NetmarbleLib\CPSSOLib.cpp' -Force
  Say ('wrote NetmarbleLib\CPSSOLib.cpp (' + (Get-Item 'srv\NetmarbleLib\CPSSOLib.cpp').Length + ' bytes)')
  $proj = 'srv\GameServer\GameServer.vcxproj'
  $p = Get-Content $proj -Raw
  $before = ([regex]::Matches($p, 'CPSSOLib_MT\.lib;')).Count
  $p = $p -replace 'legacy_stdio_definitions\.lib;CPSSOLib_MT\.lib;', 'legacy_stdio_definitions.lib;'
  $note = '<!-- CPSSOLib_MT.lib removed: the original library is not in the source archive; NetmarbleLib/CPSSOLib.cpp is a stub stand-in -->'
  $p = $p -replace '(</AdditionalDependencies>)', ('$1' + $note)
  if ($p -notmatch 'NetmarbleLib\\CPSSOLib\.cpp') {
    $entry = "`r`n    <ClCompile Include=`"..\NetmarbleLib\CPSSOLib.cpp`">`r`n      <PrecompiledHeader>NotUsing</PrecompiledHeader>`r`n    </ClCompile>"
    $p = $p -replace '(\s*<ClCompile Include="Player\\Memento\.cpp" />)', ('$1' + $entry)
  }
  Set-Content -Path $proj -Value $p -NoNewline
  $after = ([regex]::Matches((Get-Content $proj -Raw), 'CPSSOLib_MT\.lib;')).Count
  Say ('CPSSOLib_MT.lib references: ' + $before + ' -> ' + $after)
  if ($after -ne 0) { throw 'CPSSOLib_MT.lib is still in AdditionalDependencies' }
  if ((Get-Content $proj -Raw) -notmatch 'NetmarbleLib\\CPSSOLib\.cpp') { throw 'vcxproj does not list NetmarbleLib\CPSSOLib.cpp' }
  Say 'OK: CPSSOLib stand-in'
} catch { Say 'FAILED: CPSSOLib stand-in'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## build the server'
  $sln = 'srv\Server.sln'
  if (-not (Test-Path $sln)) { throw 'Server.sln not found' }
  $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
  $msbuildExe = $null
  if (Test-Path $vswhere) {
    $msbuildExe = (& $vswhere -latest -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe' 2>$null | Select-Object -First 1)
  }
  if (-not $msbuildExe -or -not (Test-Path $msbuildExe)) {
    $cand = Get-ChildItem 'C:\Program Files\Microsoft Visual Studio' -Recurse -Filter 'MSBuild.exe' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -match 'Bin\\MSBuild.exe$' } | Select-Object -First 1
    if ($cand) { $msbuildExe = $cand.FullName }
  }
  if (-not $msbuildExe) { throw 'msbuild.exe not found on this runner' }
  Say ('msbuild: ' + $msbuildExe)
  Say ('msbuild args: ' + $sln + ' Release|x86 v143')
  Set-Content -Path 'rc.txt' -Value ('msbuild starting at ' + (Get-Date -Format o)) -Encoding utf8
  $proc = Start-Process -FilePath $msbuildExe -ArgumentList @($sln, '/p:Configuration=Release', '/p:Platform=x86', '/p:PlatformToolset=v143', '/m', '/v:minimal', '/nologo') -NoNewWindow -PassThru -RedirectStandardOutput 'build-server.log' -RedirectStandardError 'build-server.err'
  # keep a live copy where the artifact picks it up, so the log survives even if
  # this shell dies while msbuild is running
  $loops = 0
  while (-not $proc.HasExited -and $loops -lt 240) {
    Start-Sleep -Seconds 5
    if (Test-Path 'build-server.log') { Copy-Item 'build-server.log' 'server.log' -Force }
    $loops++
  }
  if (-not $proc.HasExited) { Say 'msbuild is still running after 20 minutes'; $proc.Kill() }
  $proc.WaitForExit()
  if (Test-Path 'build-server.log') { Copy-Item 'build-server.log' 'server.log' -Force }
  $rcB = $proc.ExitCode
  Set-Content -Path 'rc.txt' -Value ('msbuild returned: ' + $rcB + ' at ' + (Get-Date -Format o)) -Encoding utf8
  Say ('msbuild returned: ' + $rcB)
  if (Test-Path 'build-server.log') {
    $blog = Get-Content 'build-server.log'
    Say ('build-server.log lines: ' + $blog.Count)
    $blog | Select-Object -First 20 | ForEach-Object { Say ('HEAD ' + $_) }
    $blog | Select-Object -Last 10 | ForEach-Object { Say ('TAIL ' + $_) }
  } else { Say 'no build-server.log was written' }
  Say ('msbuild Release|x86 rc=' + $rcB)
  if ($rcB -ne 0) {
    Get-Content 'build-server.log' | Select-String -Pattern 'error C|error LNK|error MSB|error RC' | Select-Object -First 30 | ForEach-Object { Say ('ERR-v143 ' + $_.Line) }
    Say 'retrying with PlatformToolset=v142'
    & $msbuildExe $sln /p:Configuration=Release /p:Platform=x86 /m /v:minimal /nologo 2>&1 | Tee-Object -FilePath 'build-server2.log' | Out-Null
    $rcB = $LASTEXITCODE
    Say ('msbuild Release|x86 v142 rc=' + $rcB)
    if ($rcB -ne 0) {
      Get-Content 'build-server2.log' | Select-String -Pattern 'error C|error LNK|error MSB|error RC' | Select-Object -First 30 | ForEach-Object { Say ('ERR-v142 ' + $_.Line) }
    }
  }
  $logToRead = if (Test-Path 'build-server2.log') { 'build-server2.log' } else { 'build-server.log' }
  Get-Content $logToRead | Select-String -Pattern 'Warning\(s\)|Error\(s\)|Build succeeded|Build FAILED' | Select-Object -Last 4 | ForEach-Object { Say ('SUM ' + $_.Line) }
  if ($rcB -ne 0) { throw ('server build failed rc=' + $rcB) }
  $exe = Get-ChildItem 'srv' -Recurse -Filter 'GameServer*.exe' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $exe) { throw 'no GameServer exe was produced' }
  Say ('built exe: ' + $exe.FullName + ' ' + $exe.Length + ' bytes')
  Say 'OK: build the server'
} catch { Say 'FAILED: build the server'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## package and publish'
  $pack = 'bighead-server-pack'
  if (Test-Path $pack) { Remove-Item $pack -Recurse -Force }
  New-Item -ItemType Directory -Path $pack -Force | Out-Null
  $exe = Get-ChildItem 'srv' -Recurse -Filter 'GameServer*.exe' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  Copy-Item $exe.FullName (Join-Path $pack 'GameServerDebug.exe') -Force
  Copy-Item 'srv\Table.ini' (Join-Path $pack 'Table.ini') -Force
  foreach ($n in @('Config.ini', 'Shop.ini', 'Event.txt')) {
    $h = Get-ChildItem 'srv' -Recurse -Filter $n | Select-Object -First 1
    if ($h) { Copy-Item $h.FullName (Join-Path $pack $n) -Force }
  }
  $sevenZip = 'C:\Program Files\7-Zip\7z.exe'
  if (-not (Test-Path $sevenZip)) { throw '7-Zip not found' }
  $zip = 'bighead-server.zip'
  if (Test-Path $zip) { Remove-Item $zip -Force }
  Push-Location $pack
  & $sevenZip a -tzip ('..\' + $zip) '*.*' '-r' '-bso0' '-bsp0' | Out-Null
  $rcZ = $LASTEXITCODE
  Pop-Location
  if ($rcZ -ne 0) { throw ('7z rc=' + $rcZ) }
  Say ('bighead-server.zip: ' + (Get-Item $zip).Length + ' bytes')
  if (-not $env:GH_TOKEN) { $env:GH_TOKEN = $env:GITHUB_TOKEN }
  Say ('GH_TOKEN set: ' + [bool]$env:GH_TOKEN)
  & gh release view server-3modes-v3 --repo $env:GITHUB_REPOSITORY 2>&1 | Out-Null
  if ($LASTEXITCODE -ne 0) {
    & gh release create server-3modes-v3 --repo $env:GITHUB_REPOSITORY --title 'Big head + vampire + record modes - server (build 13)' --notes 'Server built from source-v1/server-src.zip with bighead4.patch, vampire-server.patch and record-server.patch. The mode only turns on in a room whose name contains the ROOM_KEY. HAMMER_ONLY is 0 because this build has no hammer weapon.' 2>&1 | ForEach-Object { Say $_ }
  }
  & gh release upload server-3modes-v3 $zip --repo $env:GITHUB_REPOSITORY --clobber 2>&1 | ForEach-Object { Say $_ }
  Say ('upload rc=' + $LASTEXITCODE)
  $url = 'https://github.com/' + $env:GITHUB_REPOSITORY + '/releases/download/server-3modes-v3/' + $zip
  try {
    $r = Invoke-WebRequest -Uri $url -Method Head -MaximumRedirection 5 -UseBasicParsing
    Say ('download HEAD: ' + $r.StatusCode + ' length=' + $r.Headers['Content-Length'])
  } catch { Say ('download HEAD failed: ' + $_.Exception.Message) }
  Say ('url: ' + $url)
  Say 'OK: package and publish'
} catch { Say 'FAILED: package and publish'; Say ('error: ' + $_.Exception.Message) }
