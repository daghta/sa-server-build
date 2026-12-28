$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server build: the reVo login handshake (111/112/113/101/687/565/567) + the PREAUTH listener'

try {
 Say '## download the server source'
 $ProgressPreference = 'SilentlyContinue'
 Invoke-WebRequest -Uri 'https://github.com/daghta/sa-server-build/releases/download/source-v1/server-src.zip' -OutFile 'srvsrc.zip' -MaximumRedirection 5
 Say ('zip bytes: ' + (Get-Item 'srvsrc.zip').Length)
 Expand-Archive -Path 'srvsrc.zip' -DestinationPath 'srv' -Force
 if (-not (Test-Path 'srv\GameServer\GameServer.vcxproj')) { throw 'GameServer.vcxproj is not in the source zip' }
 Say 'OK: download the server source'
} catch { Say 'FAILED: download the server source'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
 Say '## the patches, in order'
 Push-Location 'srv'
 & git init -q . 2>&1 | Out-Null
 & git add -A 2>&1 | Out-Null
 & git -c user.email=b@b -c user.name=b commit -q -m base 2>&1 | Out-Null
 Pop-Location
 foreach ($p in @('mgr\manager-auth-rev2.patch','mgr\Logining-ban.patch','fixheap\fix-heap.patch','revo\revo-reply-shapes.patch','revo\revo-login.patch','dbg\db-params.patch')) {
 if (-not (Test-Path $p) -and (Test-Path ($p + '.b64'))) {
 $bb = [System.Convert]::FromBase64String((([System.IO.File]::ReadAllText($p + '.b64')) -replace '\s', ''))
 [System.IO.File]::WriteAllBytes($p, $bb)
 $bh = ([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bb)) -replace '-', '').ToLower()
 Say ($p + ' decoded from base64 ' + $bb.Length + ' bytes sha ' + $bh)
 }
 if (-not (Test-Path $p)) { throw ($p + ' is not in the checkout') }
 $enc = [System.Text.Encoding]::GetEncoding(28591)
 $t = $enc.GetString([System.IO.File]::ReadAllBytes($p)) -replace "`r`n", "`n"
 $t = $t -replace "`n", "`r`n"
 [System.IO.File]::WriteAllBytes($p, $enc.GetBytes($t))
 Push-Location 'srv'
 & git apply -p1 --verbose --ignore-whitespace (Join-Path (Get-Location).Path ('..\' + $p)) 2>&1 | ForEach-Object { Say ([string]$_) }
 if ($LASTEXITCODE -ne 0) {
 Say ('retry with a 3 way merge: ' + $p)
 & git apply -p1 --3way --ignore-whitespace (Join-Path (Get-Location).Path ('..\' + $p)) 2>&1 | ForEach-Object { Say ([string]$_) }
 }
 $rc = $LASTEXITCODE
 Pop-Location
 if ($rc -ne 0) { throw ($p + ' did not apply, exit ' + $rc) }
 Say ('OK: ' + $p)
 }
 Say ('NJeanGate.cpp has RevoLogin: ' + ([System.IO.File]::ReadAllText('srv\Jolyo\CasualGame\NJeanGate.cpp')).Contains('namespace RevoLogin'))
 Say ('GameServer.cpp starts it: ' + ([System.IO.File]::ReadAllText('srv\GameServer\GameServer.cpp')).Contains('RevoLogin::Init'))
} catch { Say 'FAILED: the patches'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
 Say '## build'
 if (Get-Command cl.exe -ErrorAction SilentlyContinue) {
 Say ('cl already on the path: ' + (Get-Command cl.exe).Source)
 } else {
 $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
 $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
 if (-not $vs) { throw 'no Visual Studio with the C++ tools' }
 Import-Module (Join-Path $vs 'Common7\Tools\Microsoft.VisualStudio.DevShell.dll')
 Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x86'
 }
 Say ('msbuild: ' + (Get-Command msbuild -ErrorAction SilentlyContinue).Source)
 $atl = $null
 if ($vs) { $atl = Get-ChildItem -Path (Join-Path $vs 'VC\Tools\MSVC') -Recurse -Filter 'atlcomcli.h' -ErrorAction SilentlyContinue | Select-Object -First 1 }
 if (-not $atl) { $atl = Get-ChildItem -Path 'C:\Program Files\Microsoft Visual Studio' -Recurse -Filter 'atlcomcli.h' -ErrorAction SilentlyContinue | Select-Object -First 1 }
 if ($atl) {
 $env:INCLUDE = $atl.DirectoryName + ';' + $env:INCLUDE
 Say ('ATL include: ' + $atl.DirectoryName)
 } else {
 Say 'ATL include: atlcomcli.h was not found on this runner'
 }
 $nmDir = 'srv\NetmarbleLib'
 if (-not (Test-Path $nmDir)) { New-Item -ItemType Directory -Path $nmDir -Force | Out-Null }
 $stub = @(
 'bool GetCPCookieValue(const char*, const char*, char*) { return false; }',
 'bool IsCPTimeOut(const char*) { return false; }'
 ) -join "`r`n"
 Set-Content -Path 'cpsso_stub.cpp' -Value $stub -Encoding ascii
 $co = & cl /nologo /c /MT /EHsc cpsso_stub.cpp 2>&1
 foreach ($l in $co) { Say ([string]$l) }
 $lo = & lib /nologo /OUT:$nmDir\CPSSOLib_MT.lib cpsso_stub.obj 2>&1
 foreach ($l in $lo) { Say ([string]$l) }
 if (-not (Test-Path ($nmDir + '\CPSSOLib_MT.lib'))) { Say 'STOP: the CPSSO stub library was not made'; exit 1 }
 $proj = 'srv\GameServer\GameServer.vcxproj'
 $out = & msbuild $proj /p:Configuration=Release /p:Platform=Win32 /p:PlatformToolset=v143 /t:Build /v:minimal /nologo 2>&1
 $errLines = @($out | Where-Object { [string]$_ -match 'error [A-Z]+[0-9]+|error LNK|error MSB|fatal error' })
 foreach ($l in $out) { if ([string]$l -match 'error |fatal error') { Say ([string]$l) } }
 Say ('error lines: ' + $errLines.Count)
 if ($errLines.Count -gt 0) { foreach ($l in $errLines) { Say ('ERR ' + [string]$l) }; exit 1 }
 $exe = Get-ChildItem 'srv' -Recurse -Filter 'GameServer.exe' | Select-Object -First 1
 if (-not $exe) { Say 'STOP: no GameServer.exe'; exit 1 }
 Say ('exe: ' + $exe.FullName + ' ' + $exe.Length)
 Say ('sha256: ' + (Get-FileHash $exe.FullName -Algorithm SHA256).Hash.ToLower())
 Copy-Item $exe.FullName 'GameServer.exe' -Force
} catch { Say 'FAILED: build'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
 Say '## the procedures as SQL Server declares them (sys.parameters, declaration order)'
 foreach ($sp in @('SP_GS_GM_RESULT_R','SP_GS_MB_LOGIN')) {
  $q = "SET NOCOUNT ON; SELECT p.parameter_id AS ord, p.name, TYPE_NAME(p.user_type_id) AS type_name, p.max_length, p.is_output FROM sys.parameters p WHERE p.object_id = OBJECT_ID(N'dbo." + $sp + "') ORDER BY p.parameter_id"
  $o = & sqlcmd -S '.\SQLEXPRESS' -E -d SA2009 -h -1 -W -s '|' -Q $q 2>&1
  if ($LASTEXITCODE -ne 0) { Say ('STOP: the declared-parameter query failed for ' + $sp) }
  foreach ($l in $o) { Say ('decl ' + $sp + ' ' + [string]$l) }
 }
} catch { Say ('declared-parameter dump failed: ' + $_.Exception.Message) }

try {
 Say '## seed a real exp and money into the result row (level 1 still: exp 500 < 1783; money 1234567 does not fit 16 bits, so a read that grabs the wrong bytes cannot match it)'
 $u = $env:REVO_USER_NO
 if (-not $u) { Say 'STOP: REVO_USER_NO is not set by the registration step'; exit 1 }
 $q = "SET NOCOUNT ON; UPDATE dbo.GM_RESULT SET user_exp = 500, user_money = 1234567, upt_time = GETDATE() WHERE user_no = N'" + $u + "'; SELECT user_no, level_no, user_exp, user_money FROM dbo.GM_RESULT WHERE user_no = N'" + $u + "';"
 $o = & sqlcmd -S '.\SQLEXPRESS' -E -d SA2009 -h -1 -W -s '|' -Q $q 2>&1
 if ($LASTEXITCODE -ne 0) { Say 'STOP: the seed update failed' }
 foreach ($l in $o) { Say ('seed ' + [string]$l) }
 $chk = Join-Path $PWD 'harness\check-result-proc.sql'
 $txt = (Get-Content $chk -Raw) -replace '\$\(USER_NO\)', $u
 Set-Content -Path $chk -Value $txt -NoNewline
 $o = & sqlcmd -S '.\SQLEXPRESS' -E -d SA2009 -b -l 30 -h -1 -W -s ' | ' -i $chk 2>&1
 foreach ($l in $o) { Say ('seeded-proc: ' + [string]$l) }
} catch { Say ('seed failed: ' + $_.Exception.Message) }

Say 'BUILD OK'
