$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server build: the password login (CS_LoginEx) + the heap guard + the revo reply shapes + the revo shop push (587/588/589, one record per item) + the session trace'

try {
  Say '## download the server source'
  $ProgressPreference = 'SilentlyContinue'
  Invoke-WebRequest -Uri 'https://github.com/daghta/sa-server-build/releases/download/source-v1/server-src.zip' -OutFile 'srvsrc.zip' -MaximumRedirection 5
  Say ('zip bytes: ' + (Get-Item 'srvsrc.zip').Length)
  Expand-Archive -Path 'srvsrc.zip' -DestinationPath 'srv' -Force
  Say ('files: ' + (Get-ChildItem 'srv' -Recurse -File | Measure-Object).Count)
  if (-not (Test-Path 'srv\GameServer\GameServer.vcxproj')) { throw 'GameServer.vcxproj is not in the source zip' }
  Say 'OK: download the server source'
} catch { Say 'FAILED: download the server source'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the manager password and the ban message (on the clean source)'
  $want = @{
    'srv\Share\Packet\Login.h'                            = 'f340365bf1cf8dc503cee3c12ba2cd0d42e8de9dc90e26311f1f1442fd60454b'
    'srv\GameServer\Manager\Process\Login.cpp'            = '29d2567b8182676bdd2b1a371bec1384afb56f7e5725e33fa6b3c70ab1a8cc0b'
    'srv\GameServer\Player\State\Login\Logining.cpp'      = 'c5470c5d9ddc4bffa2c15a716d7daa954c948034ffc2eba1195525d479b5c3e6'
    'srv\GameServer\Player\State\Login\Init.cpp'          = '5b1387f018dc87cc8ea76619bfb5a707039a58f3cd58841865ce2aaf2e0c7d76'
  }
  $bad = 0
  foreach ($k in $want.Keys) {
    if (-not (Test-Path $k)) { Say ('MISSING ' + $k); $bad++; continue }
    $h = (Get-FileHash $k -Algorithm SHA256).Hash.ToLower()
    $ok = ($h -eq $want[$k])
    Say ($k + ' ' + $h + ' ' + $ok)
    if (-not $ok) { $bad++ }
  }
  if ($bad -ne 0) { throw ('the clean source does not match: ' + $bad + ' file(s)') }
  Push-Location 'srv'
  & git init -q . 2>&1 | Out-Null
  & git add -A 2>&1 | Out-Null
  & git -c user.email=b@b -c user.name=b commit -q -m base 2>&1 | Out-Null
  Pop-Location
  foreach ($p in @('mgr\manager-auth-rev2.patch','mgr\Logining-ban.patch','fixheap\fix-heap.patch','revo\revo-reply-shapes.patch')) {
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
  Say ('Login.h has FAIL_BAD_PLAYER: ' + ([System.IO.File]::ReadAllText('srv\Share\Packet\Login.h')).Contains('FAIL_BAD_PLAYER'))
  Say ('Logining.cpp has the ban case: ' + ([System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\Logining.cpp')).Contains('banned'))
  Say ('Manager Login.cpp reads ManagerPass: ' + ([System.IO.File]::ReadAllText('srv\GameServer\Manager\Process\Login.cpp')).Contains('ManagerPass'))
} catch { Say 'FAILED: the two new patches'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the heap fix: the assemble buffer guard'
  $sg = 'srv\Jolyo\NJean\Session\SessionGate.cpp'
  $ph = 'srv\Jolyo\NJean\Application\Peer.h'
  $sm = 'srv\Jolyo\NJean\Session\SessionManager.cpp'
  $pa = 'srv\Jolyo\NJean\Session\PacketAssembler.cpp'
  foreach ($f in @($sg,$ph,$sm,$pa)) { if (-not (Test-Path $f)) { throw ($f + ' is missing') } }
  $t1 = [System.IO.File]::ReadAllText($sg)
  $t2 = [System.IO.File]::ReadAllText($ph)
  $t3 = [System.IO.File]::ReadAllText($sm)
  $t4 = [System.IO.File]::ReadAllText($pa)
  Say ('SessionGate.cpp checks the packet length: ' + $t1.Contains('GetRealLength() != (int) m_MessageRecv.GetPacketSize()'))
  Say ('SessionGate.cpp uses the buffer size: ' + ($t1.Split([char[]]@([char]10)) | Where-Object { $_.Contains('GetAssembleBufferSize()') }).Count)
  Say ('Peer.h stores the buffer size: ' + $t2.Contains('m_nAssembleBufferSize'))
  Say ('Peer.h clears the assemble size in Init: ' + ($t2 -match 'm_nAssemble\s*=\s*0'))
  Say ('SessionManager doubles the receive buffer: ' + $t3.Contains('nPacketSize * 2'))
  Say ('PacketAssembler clears the data: ' + $t4.Contains('m_AssembleData.nPacketLength'))
  Say 'OK: the heap fix'
} catch { Say 'FAILED: the heap fix'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the revo reply shapes: 607/609 option tail and 408 body'
  $rh = 'srv\Share\Packet\Service\Room.h'
  $ph2 = 'srv\Share\Packet\Service\Play.h'
  $br = 'srv\GameServer\Player\State\Buff\BuffRoom.cpp'
  $ch = 'srv\GameServer\Player\State\Play\CommonProcess\OnChangeHost.cpp'
  foreach ($f in @($rh,$ph2,$br,$ch)) { if (-not (Test-Path $f)) { throw ($f + ' is missing') } }
  $r1 = [System.IO.File]::ReadAllText($rh)
  $r2 = [System.IO.File]::ReadAllText($ph2)
  $r3 = [System.IO.File]::ReadAllText($br)
  $r4 = [System.IO.File]::ReadAllText($ch)
  Say ('Room.h option tail bytes: ' + ([regex]::Matches($r1, 'm_byRevoPad')).Count)
  Say ('Play.h has the 0x29 ip: ' + $r2.Contains('m_strIP[ 0x29 ]'))
  Say ('Play.h has the port word: ' + $r2.Contains('m_nPort;'))
  Say ('BuffRoom fills the host port: ' + $r3.Contains('pNoti->m_nPort'))
  Say ('OnChangeHost fills the host port: ' + $r4.Contains('pHost->m_nPort'))
  Say 'OK: the revo reply shapes'
} catch { Say 'FAILED: the revo reply shapes'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the manager patch: CBOOL is const BOOL'
  $ml = 'srv\GameServer\Manager\Process\Login.cpp'
  $t = [System.IO.File]::ReadAllText($ml)
  if ($t.Contains('CBOOL bIDOK')) {
    $t = $t.Replace('CBOOL bIDOK', 'BOOL bIDOK')
    [System.IO.File]::WriteAllText($ml, $t)
    Say 'Manager Login.cpp: CBOOL bIDOK -> BOOL bIDOK (System/Type.h:40 says CBOOL is const BOOL)'
  } else {
    Say 'Manager Login.cpp: bIDOK is not a CBOOL, nothing to change'
  }
  Say 'OK: the manager patch type'
} catch { Say 'FAILED: the manager patch type'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the SAP login patch (packet 17802)'
  if (-not (Test-Path 'sap\sap-login.patch')) { throw 'sap\sap-login.patch is not in the checkout' }
  $enc = [System.Text.Encoding]::GetEncoding(28591)
  $t = $enc.GetString([System.IO.File]::ReadAllBytes('sap\sap-login.patch')) -replace "`r`n", "`n"
  $t = $t -replace "`n", "`r`n"
  [System.IO.File]::WriteAllBytes('sap\sap-login.patch', $enc.GetBytes($t))
  Push-Location 'srv'
  & git apply -p1 --verbose --ignore-whitespace (Join-Path (Get-Location).Path '..\sap\sap-login.patch') 2>&1 | ForEach-Object { Say ([string]$_) }
  if ($LASTEXITCODE -ne 0) {
    Say 'retry with a 3 way merge'
    & git apply -p1 --3way --ignore-whitespace (Join-Path (Get-Location).Path '..\sap\sap-login.patch') 2>&1 | ForEach-Object { Say ([string]$_) }
  }
  $rc = $LASTEXITCODE
  Pop-Location
  if ($rc -ne 0) { throw ('the sap login patch did not apply: ' + $rc) }
  Say ('Init.cpp has the sap case: ' + ([System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\Init.cpp')).Contains('CQ_SapLogin'))
  Say ('Init.h declares onSapLogin: ' + ([System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\Init.h')).Contains('onSapLogin'))
  Say ('Logining.cpp allows the code: ' + ([System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\Logining.cpp')).Contains('REQ_SAP_LOGIN'))
  Say 'OK: the SAP login patch'
} catch { Say 'FAILED: the SAP login patch'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the revo shop push: the sap client flag and 587 / 589'
  $rp = 'revo\revo-shop-push.patch'
  if (-not (Test-Path $rp) -and (Test-Path ($rp + '.b64'))) {
    $bb = [System.Convert]::FromBase64String((([System.IO.File]::ReadAllText($rp + '.b64')) -replace '\s', ''))
    [System.IO.File]::WriteAllBytes($rp, $bb)
    $bh = ([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bb)) -replace '-', '').ToLower()
    Say ($rp + ' decoded from base64 ' + $bb.Length + ' bytes sha ' + $bh)
  }
  if (-not (Test-Path $rp)) { throw ($rp + ' is not in the checkout') }
  $enc = [System.Text.Encoding]::GetEncoding(28591)
  $t = $enc.GetString([System.IO.File]::ReadAllBytes($rp)) -replace "`r`n", "`n"
  $t = $t -replace "`n", "`r`n"
  [System.IO.File]::WriteAllBytes($rp, $enc.GetBytes($t))
  Push-Location 'srv'
  & git apply -p1 --verbose --ignore-whitespace (Join-Path (Get-Location).Path ('..\' + $rp)) 2>&1 | ForEach-Object { Say ([string]$_) }
  $rc = $LASTEXITCODE
  Pop-Location
  if ($rc -ne 0) { throw ($rp + ' did not apply, exit ' + $rc) }
  Say ('OK: ' + $rp)
  $mm = [System.IO.File]::ReadAllText('srv\GameServer\Player\Memento.h')
  $mc = [System.IO.File]::ReadAllText('srv\GameServer\Player\Memento.cpp')
  $ic = [System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\Init.cpp')
  $rc2 = [System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\Ready.cpp')
  Say ('Memento.h declares the flag: ' + $mm.Contains('SetSapClient'))
  Say ('Memento.cpp starts it false: ' + $mc.Contains('m_bSapClient'))
  Say ('onSapLogin sets the flag: ' + $ic.Contains('SetSapClient( TRUE )'))
  Say ('Ready.cpp pushes for the sap client: ' + $rc2.Contains('IsSapClient() == TRUE'))
  Say ('Ready.cpp sends 587 and 589: ' + ($rc2.Contains('SN_SapShopCount') -and $rc2.Contains('SN_SapShopEnd')))
  Say ('SapShopList.h on disk: ' + (Test-Path 'srv\GameServer\Player\State\Login\SapShopList.h'))
  Say 'OK: the revo shop push'
} catch { Say 'FAILED: the revo shop push'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the session trace'
  $rp = 'revo\sg-trace.patch'
  if (-not (Test-Path $rp) -and (Test-Path ($rp + '.b64'))) {
    $bb = [System.Convert]::FromBase64String((([System.IO.File]::ReadAllText($rp + '.b64')) -replace '\s', ''))
    [System.IO.File]::WriteAllBytes($rp, $bb)
    $bh = ([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bb)) -replace '-', '').ToLower()
    Say ($rp + ' decoded from base64 ' + $bb.Length + ' bytes sha ' + $bh)
  }
  if (-not (Test-Path $rp)) { throw ($rp + ' is not in the checkout') }
  $enc = [System.Text.Encoding]::GetEncoding(28591)
  $t = $enc.GetString([System.IO.File]::ReadAllBytes($rp)) -replace "`r`n", "`n"
  $t = $t -replace "`n", "`r`n"
  [System.IO.File]::WriteAllBytes($rp, $enc.GetBytes($t))
  Push-Location 'srv'
  & git apply -p1 --verbose --ignore-whitespace (Join-Path (Get-Location).Path ('..\' + $rp)) 2>&1 | ForEach-Object { Say ([string]$_) }
  $rc = $LASTEXITCODE
  Pop-Location
  if ($rc -ne 0) { throw ($rp + ' did not apply, exit ' + $rc) }
  Say ('OK: ' + $rp)
  $sg = [System.IO.File]::ReadAllText('srv\Jolyo\NJean\Session\SessionGate.cpp')
  Say ('session trace in place: ' + $sg.Contains('SG\ttrace: cmd='))
  Say 'OK: the session trace'
} catch { Say 'FAILED: the session trace'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the sap login trace'
  $rp = 'sap\sap-login-trace.patch'
  if (-not (Test-Path $rp) -and (Test-Path ($rp + '.b64'))) {
    $bb = [System.Convert]::FromBase64String((([System.IO.File]::ReadAllText($rp + '.b64')) -replace '\s', ''))
    [System.IO.File]::WriteAllBytes($rp, $bb)
    $bh = ([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bb)) -replace '-', '').ToLower()
    Say ($rp + ' decoded from base64 ' + $bb.Length + ' bytes sha ' + $bh)
  }
  if (-not (Test-Path $rp)) { throw ($rp + ' is not in the checkout') }
  $enc = [System.Text.Encoding]::GetEncoding(28591)
  $t = $enc.GetString([System.IO.File]::ReadAllBytes($rp)) -replace "`r`n", "`n"
  $t = $t -replace "`n", "`r`n"
  [System.IO.File]::WriteAllBytes($rp, $enc.GetBytes($t))
  Push-Location 'srv'
  & git apply -p1 --verbose --ignore-whitespace (Join-Path (Get-Location).Path ('..\' + $rp)) 2>&1 | ForEach-Object { Say ([string]$_) }
  $rc = $LASTEXITCODE
  Pop-Location
  if ($rc -ne 0) { throw ($rp + ' did not apply, exit ' + $rc) }
  Say ('OK: ' + $rp)
  $ic = [System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\Init.cpp')
  Say ('trace 1 in place: ' + $ic.Contains('trace 1: handler entered'))
  Say ('null check in place: ' + $ic.Contains('Create returned NULL'))
  Say 'OK: the sap login trace'
} catch { Say 'FAILED: the sap login trace'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the revo shop records: 588'
  $rp = 'revo\revo-shop-588.patch'
  if (-not (Test-Path $rp) -and (Test-Path ($rp + '.b64'))) {
    $bb = [System.Convert]::FromBase64String((([System.IO.File]::ReadAllText($rp + '.b64')) -replace '\s', ''))
    [System.IO.File]::WriteAllBytes($rp, $bb)
    $bh = ([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bb)) -replace '-', '').ToLower()
    Say ($rp + ' decoded from base64 ' + $bb.Length + ' bytes sha ' + $bh)
  }
  if (-not (Test-Path $rp)) { throw ($rp + ' is not in the checkout') }
  $enc = [System.Text.Encoding]::GetEncoding(28591)
  $t = $enc.GetString([System.IO.File]::ReadAllBytes($rp)) -replace "`r`n", "`n"
  $t = $t -replace "`n", "`r`n"
  [System.IO.File]::WriteAllBytes($rp, $enc.GetBytes($t))
  Push-Location 'srv'
  & git apply -p1 --verbose --ignore-whitespace (Join-Path (Get-Location).Path ('..\' + $rp)) 2>&1 | ForEach-Object { Say ([string]$_) }
  $rc = $LASTEXITCODE
  Pop-Location
  if ($rc -ne 0) { throw ($rp + ' did not apply, exit ' + $rc) }
  Say ('OK: ' + $rp)
  $hd = [System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\SapShopList.h')
  $rd = [System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\Ready.cpp')
  Say ('588 has the display byte: ' + $hd.Contains('m_byDisplay'))
  Say ('588 has the sort field: ' + $hd.Contains('m_nAltPrice2'))
  Say ('Ready.cpp sends one 588 per row: ' + $rd.Contains('SN_SapShopItem'))
  Say ('Ready.cpp fills every byte: ' + ($rd.Contains('m_byPad7') -and $rd.Contains('m_byPad12[ 1 ]') -and $rd.Contains('m_nUnknown20')))
  Say 'OK: the revo shop records'
} catch { Say 'FAILED: the revo shop records'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## one 588 per item index'
  $rp = 'revo\revo-shop-single.patch'
  if (-not (Test-Path $rp) -and (Test-Path ($rp + '.b64'))) {
    $bb = [System.Convert]::FromBase64String((([System.IO.File]::ReadAllText($rp + '.b64')) -replace '\s', ''))
    [System.IO.File]::WriteAllBytes($rp, $bb)
    $bh = ([System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bb)) -replace '-', '').ToLower()
    Say ($rp + ' decoded from base64 ' + $bb.Length + ' bytes sha ' + $bh)
  }
  if (-not (Test-Path $rp)) { throw ($rp + ' is not in the checkout') }
  $enc = [System.Text.Encoding]::GetEncoding(28591)
  $t = $enc.GetString([System.IO.File]::ReadAllBytes($rp)) -replace "`r`n", "`n"
  $t = $t -replace "`n", "`r`n"
  [System.IO.File]::WriteAllBytes($rp, $enc.GetBytes($t))
  Push-Location 'srv'
  & git apply -p1 --verbose --ignore-whitespace (Join-Path (Get-Location).Path ('..\' + $rp)) 2>&1 | ForEach-Object { Say ([string]$_) }
  $rc = $LASTEXITCODE
  Pop-Location
  if ($rc -ne 0) { throw ($rp + ' did not apply, exit ' + $rc) }
  Say ('OK: ' + $rp)
  $rd = [System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\Ready.cpp')
  Say ('one record per item index: ' + $rd.Contains('bSeen == false'))
  Say ('the count is the records sent: ' + $rd.Contains('pCount->m_nCount	= nRow'))
  Say ('sort field left zero: ' + $rd.Contains('pItem->m_nAltPrice2	= 0'))
  Say 'OK: the single record per item'
} catch { Say 'FAILED: the single record per item'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the three existing patches'
  $root = (Get-Location).Path
  Push-Location 'srv'
  & git init -q . 2>&1 | Out-Null
  & git add -A 2>&1 | Out-Null
  & git -c user.email=b@b -c user.name=b commit -q -m base 2>&1 | Out-Null
  Say ('git base committed: ' + $LASTEXITCODE)
  foreach ($p in @('bighead4.patch', 'vampire-server.patch', 'rec\record-server.patch')) {
    $pf = Join-Path $root $p
    $pt = [System.IO.File]::ReadAllText($pf)
    $pt = $pt -replace "`r`n", "`n"
    $pt = $pt -replace "`n", "`r`n"
    [System.IO.File]::WriteAllText($pf, $pt)
    Say ('patch rewritten as CRLF: ' + $p)
    $ex = @()
    if ($p -match 'record') { $ex = @('--exclude=GameServer/Player/State/Play/CommonProcess/OnInit.cpp'); Say 'record: OnInit.cpp is skipped, it goes in by hand' }
    & git apply -p1 --verbose --ignore-whitespace @ex $pf 2>&1 | ForEach-Object { Say $_ }
    if ($LASTEXITCODE -ne 0) {
      Say ('retry with less context: ' + $p)
      & git apply -p1 --verbose --ignore-whitespace -C1 @ex $pf 2>&1 | ForEach-Object { Say $_ }
    }
    if ($LASTEXITCODE -ne 0) {
      Say ('retry with a 3 way merge: ' + $p)
      & git apply -p1 --3way --ignore-whitespace @ex $pf 2>&1 | ForEach-Object { Say $_ }
    }
    if ($LASTEXITCODE -ne 0) { Say ('WARN: ' + $p + ' did not apply, carrying on without it') } else { Say ('OK: ' + $p) }
  }
  Pop-Location
} catch { Say 'WARN: the patch step failed, carrying on without the old patches'; Say ('error: ' + $_.Exception.Message) }

try {
  Say '## record: the fixed Provider.cpp from the record agent'
  Copy-Item 'rec\Provider.cpp' 'srv\GameServer\Record\Provider.cpp' -Force
  Say ('Record Provider.cpp ' + (Get-Item 'srv\GameServer\Record\Provider.cpp').Length)
  Say '## the occupation server patch'
  & pwsh -NoProfile -File (Join-Path (Get-Location).Path 'server-prep12.ps1')

  Say '## the provider files the patches expect'
  if (-not (Test-Path 'srv\GameServer\BigHead')) { New-Item -ItemType Directory -Path 'srv\GameServer\BigHead' -Force | Out-Null }
  if (-not (Test-Path 'srv\GameServer\BigHead\Provider.h')) { Copy-Item 'bighead4-Provider.h' 'srv\GameServer\BigHead\Provider.h' -Force } else { Say 'BigHead\Provider.h came from the patch, keeping it' }
  if (-not (Test-Path 'srv\GameServer\BigHead\Provider.cpp')) { Copy-Item 'bighead4-Provider.cpp' 'srv\GameServer\BigHead\BigHeadProvider.cpp' -Force } else { Say 'BigHead\Provider.cpp came from the patch, keeping it' }
  Say ('BigHead Provider.h ' + (Get-Item 'srv\GameServer\BigHead\Provider.h').Length)
  Say ('BigHead BigHeadProvider.cpp ' + (Get-Item 'srv\GameServer\BigHead\BigHeadProvider.cpp').Length)
  if (-not (Test-Path 'srv\GameServer\Vampire')) { New-Item -ItemType Directory -Path 'srv\GameServer\Vampire' -Force | Out-Null }
  if (-not (Test-Path 'v9\vampire-src\Provider.h')) { Expand-Archive -Path 'vampire-v9.zip' -DestinationPath 'v9' -Force }
  Say 'the Vampire provider comes from vampire-v9.zip, the one vampire-server.patch calls'
  Copy-Item 'v9\vampire-src\Provider.h' 'srv\GameServer\Vampire\Provider.h' -Force
  Copy-Item 'v9\vampire-src\Provider.cpp' 'srv\GameServer\Vampire\Provider.cpp' -Force
  Say ('Vampire Provider.h ' + (Get-Item 'srv\GameServer\Vampire\Provider.h').Length)
  Say ('Vampire Provider.cpp ' + (Get-Item 'srv\GameServer\Vampire\Provider.cpp').Length)
  if (Test-Path 'bighead4-CPSSOLib.cpp') { Copy-Item 'bighead4-CPSSOLib.cpp' 'srv\NetmarbleLib\CPSSOLib.cpp' -Force; Say 'CPSSOLib.cpp replaced' }
  $vp = 'srv\GameServer\GameServer.vcxproj'
  $q = [System.IO.File]::ReadAllText($vp)
  if ($q -match 'BigHead\\Provider\.cpp') {
    $q = $q -replace '(?m)^\s*<ClCompile Include="BigHead\\Provider\.cpp" />[ \t]*\r?\n', ''
    $q = $q -replace '(\s*<ClCompile Include="Player\\Memento\.cpp" />)', ('$1' + "`r`n    <ClCompile Include=`"BigHead\BigHeadProvider.cpp`" />")
    [System.IO.File]::WriteAllText($vp, $q)
    Say 'vcxproj: BigHead\Provider.cpp swapped for BigHead\BigHeadProvider.cpp'
  }
  if ([System.IO.File]::ReadAllText($vp) -notmatch 'Vampire\\Provider\.cpp') { Say 'WARN: the project does not list Vampire\Provider.cpp' }
  Say 'OK: provider files'
} catch { Say 'FAILED: provider files'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the password login header'
  $loginDir = 'srv\GameServer\Player\State\Login'
  if (-not (Test-Path $loginDir)) { throw ($loginDir + ' is not there') }
  Copy-Item 'srv-add\LoginEx.h' (Join-Path $loginDir 'LoginEx.h') -Force
  Say ('LoginEx.h ' + (Get-Item (Join-Path $loginDir 'LoginEx.h')).Length + ' bytes')
  Say 'OK: LoginEx.h copied'
} catch { Say 'FAILED: LoginEx.h'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## Init.cpp: handle CQ_LoginEx'
  $p = 'srv\GameServer\Player\State\Login\Init.cpp'
  $t = [System.IO.File]::ReadAllText($p)

  if ($t -notmatch 'LoginEx\.h') {
    $anchor = '#include "../../../../Share/Packet/Login.h"'
    if ($t -notmatch [regex]::Escape($anchor)) { throw 'the packet include is not in Init.cpp' }
    $t = $t.Replace($anchor, $anchor + "`r`n#include `"./LoginEx.h`"")
    Say 'include added'
  }

  if ($t -notmatch 'CQ_LoginEx') {
    $case = @(
      '',
      '	case L::CQ_LoginEx::s_nCode :',
      '	{',
      '		if( ISERVER()->CanLoginGamehi() == FALSE )',
      '		{',
      '			i_pMemento->SetState( CLOSING() );',
      '			return FALSE;',
      '		}',
      '',
      '		typedef ::Packet::Login::CQ_LoginEx	CQ_LOGINEX;',
      '		CQ_LOGINEX * pReqEx = static_cast< CQ_LOGINEX * >( i_pPacket );',
      '',
      '		i_pMemento->SetUserNo( pReqEx->GetAccount() );',
      '		i_pMemento->SetClientIP( Memento::IPADDR( "0.0.0.0" ) );',
      '		i_pMemento->SetAge( 20 );',
      '		i_pMemento->SetRealName( TRUE );',
      '',
      '		char szDigest[ 65 ];',
      '		const unsigned char * pDigest = pReqEx->GetDigest();',
      '		for( int d = 0; d < 32; d++ )',
      '		{',
      '			sprintf( szDigest + d * 2, "%02x", pDigest[ d ] );',
      '		}',
      '		szDigest[ 64 ] = 0;',
      '',
      '		INT nRtn = -99;',
      '		try',
      '		{',
      '			IQUERY * pQuery = IQUERY::IFACTORY()->Create( SESSION::E_CODE::REQ_LOGIN );',
      '			pQuery->GetLog().Printf( "%s\r\n", i_pMemento->GetUserNo().GetCSTR() );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "SA_LoginEx" ) );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_account" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 120 );',
      '			IQUERY::IBUILDER()->BuildLowStr( pQuery, STRING( "@i_comm" ), String<601>( szDigest ).GetCSTR(), TRUE, 600 );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_ServerID" ), ISERVER()->GetID(), TRUE, 4 );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_user_nick" ), STRING( "" ), FALSE, 40 );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_conn_no" ), STRING( "" ), FALSE, 16 );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), nRtn, FALSE );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_comm" ), STRING( "" ), FALSE, 600 );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_pw_salt" ), STRING( "" ), FALSE, 64 );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_pw_hash" ), STRING( "" ), FALSE, 64 );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_pw_iter" ), nRtn, FALSE );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_verified" ), nRtn, FALSE );',
      '			IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_banned" ), nRtn, FALSE );',
      '			IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );',
      '		}',
      '		catch( ... )',
      '		{',
      '			IPlayer::ISESSION()->Close( i_pMemento->GetPlayer() );',
      '			return FALSE;',
      '		}',
      '',
      '		i_pMemento->SetState( LOGINING() );',
      '		return TRUE;',
      '	}',
      ''
    ) -join "`r`n"

    $anchor2 = '	case L::CQ_LoginNetmarble::s_nCode :'
    if ($t -notmatch [regex]::Escape($anchor2)) { throw 'the netmarble case is not in Init.cpp' }
    $t = $t.Replace($anchor2, $case + $anchor2)
    Say 'login ex case added'
  }

  [System.IO.File]::WriteAllText($p, $t)
  if ([System.IO.File]::ReadAllText($p) -notmatch 'CQ_LoginEx') { throw 'the case did not land' }
  Say 'OK: Init.cpp'
} catch { Say 'FAILED: Init.cpp'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## Logining.cpp: verify the password before the result switch'
  $p = 'srv\GameServer\Player\State\Login\Logining.cpp'
  $t = [System.IO.File]::ReadAllText($p)

  if ($t -notmatch 'LoginEx\.h') {
    $anchor = '#include "../../../../Share/Packet/Login.h"'
    if ($t -notmatch [regex]::Escape($anchor)) { throw 'the Login packet include is not in Logining.cpp' }
    $t = $t.Replace($anchor, $anchor + "`r`n#include `"./LoginEx.h`"")
  }

  if ($t -notmatch 'bLoginEx') {
    $block = @(
      '',
      '	// ---- the password login: the stored procedure returns the material and',
      '	//      the digest comes back in @o_comm, so nothing is kept on the side.',
      '	bool bLoginEx = false;',
      '	STRING strDigestEx;',
      '	STRING strSaltEx;',
      '	STRING strHashEx;',
      '	INT nIterEx = 0;',
      '	INT nVerifiedEx = 1;',
      '	INT nBannedEx = 0;',
      '	try',
      '	{',
      '		strSaltEx = IQUERY::IRESPONSER()->ReadString( i_pQuery, STRING( "@o_pw_salt" ) );',
      '		strHashEx = IQUERY::IRESPONSER()->ReadString( i_pQuery, STRING( "@o_pw_hash" ) );',
      '		nIterEx = IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_pw_iter" ) );',
      '		nVerifiedEx = IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_verified" ) );',
      '		nBannedEx = IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_banned" ) );',
      '		strDigestEx = IQUERY::IRESPONSER()->ReadString( i_pQuery, STRING( "@o_comm" ) );',
      '		bLoginEx = ( strlen( strSaltEx.GetCSTR() ) > 0 && strlen( strHashEx.GetCSTR() ) > 0 );',
      '	}',
      '	catch( ... )',
      '	{',
      '		bLoginEx = false;',
      '	}',
      '',
      '	if( bLoginEx == true )',
      '	{',
      '		STRING strExLog;',
      '		if( nBannedEx != 0 )',
      '		{',
      '			nResult = -2;',
      '			strExLog.Printf( "LOGINEX\tbanned\t%s", i_pMemento->GetUserNo().GetCSTR() );',
      '			::Dispatcher::ICONSOLE()->Write( strExLog );',
      '		}',
      '		else if( LoginEx::Verify( strDigestEx.GetCSTR(), strSaltEx.GetCSTR(), nIterEx, strHashEx.GetCSTR() ) == FALSE )',
      '		{',
      '			nResult = -2;',
      '			strExLog.Printf( "LOGINEX\twrong password\t%s", i_pMemento->GetUserNo().GetCSTR() );',
      '			::Dispatcher::ICONSOLE()->Write( strExLog );',
      '		}',
      '		else if( nVerifiedEx == 0 )',
      '		{',
      '			nResult = -2;',
      '			strExLog.Printf( "LOGINEX\tnot verified\t%s", i_pMemento->GetUserNo().GetCSTR() );',
      '			::Dispatcher::ICONSOLE()->Write( strExLog );',
      '		}',
      '		else',
      '		{',
      '			strExLog.Printf( "LOGINEX\tpassword ok\t%s", i_pMemento->GetUserNo().GetCSTR() );',
      '			::Dispatcher::ICONSOLE()->Write( strExLog );',
      '		}',
      '	}',
      ''
    ) -join "`r`n"

    $anchor2 = '	if( i_pQuery->GetResult() == IQUERY::E_RESULT::FAIL )'
    if ($t -notmatch [regex]::Escape($anchor2)) { throw 'the result check is not in Logining.cpp' }
    $t = $t.Replace($anchor2, $block + $anchor2)
  }

  [System.IO.File]::WriteAllText($p, $t)
  if ([System.IO.File]::ReadAllText($p) -notmatch 'bLoginEx') { throw 'the verify block did not land' }
  Say 'OK: Logining.cpp'
} catch { Say 'FAILED: Logining.cpp'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## OnInit.cpp: the record ResetRoom'
  $p = 'srv\GameServer\Player\State\Play\CommonProcess\OnInit.cpp'
  $t = [System.IO.File]::ReadAllText($p)
  if ($t -notmatch 'Record/Provider\.h') {
    $anchor = '#include "../../../../Player/IResult.h"'
    if ($t -notmatch [regex]::Escape($anchor)) { $anchor = '#include "../../../../IRoom.h"' }
    if ($t -notmatch [regex]::Escape($anchor)) { throw 'neither include anchor is in OnInit.cpp' }
    $t = $t.Replace($anchor, $anchor + "`r`n#include `"../../../../Record/Provider.h`"")
    Say 'include added'
  }
  if ($t -notmatch 'Record::Provider::Instance\(\)\.ResetRoom') {
    $call = @(
      '',
      '	// record: a new round starts the counters at zero.  Nothing is written to',
      '	// the database for a player who has not moved.',
      '	::GameServer::Record::Provider::Instance().ResetRoom( i_pMemento->GetRoom() );'
    ) -join "`r`n"
    $i = $t.IndexOf('OnInit::Execute')
    if ($i -lt 0) { throw 'OnInit::Execute is not in the file' }
    $j = $t.IndexOf("`r`n}", $i)
    if ($j -lt 0) { throw 'the end of OnInit::Execute was not found' }
    $t = $t.Insert($j, $call)
    Say 'ResetRoom call added'
  }
  [System.IO.File]::WriteAllText($p, $t)
  if ([System.IO.File]::ReadAllText($p) -notmatch 'Record::Provider::Instance') { throw 'the call did not land' }
  Say 'OK: OnInit.cpp'
} catch { Say 'FAILED: OnInit.cpp'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## the shop patch: the merged files'
  $shopFiles = @(
    @{ b64 = 'sap\Query.h.b64';        dst = 'srv\GameServer\Query.h';                         sha = 'f0970ab1b636300f533fc92f4c08d36a9a8017c8262cfffca84a8e1721c11d2f' },
    @{ b64 = 'shop4\Lobby.cpp.b64';    dst = 'srv\GameServer\Player\State\Login\Lobby.cpp';     sha = '9e8e6f891d1d8a0fed40d417d6715f18fe3e2ab8ed59c3c45f1df4ef6f22faa2' },
    @{ b64 = 'shop2\Lobby.h.b64';      dst = 'srv\GameServer\Player\State\Login\Lobby.h';       sha = '6c41b20b76e80731a39b341f26bae05e21e26c750f94fa4e4c0cefe137daed1c' },
    @{ b64 = 'shop1\ShopList.h.b64';   dst = 'srv\GameServer\Player\State\Login\ShopList.h';    sha = 'c13be4e4310d088aeea116ff2da706cdc208d5d940a9ad70a1c23524fb623ac1' },
    @{ b64 = 'shop1\ShopPacket.h.b64'; dst = 'srv\GameServer\Player\State\Login\ShopPacket.h';  sha = 'cb16b3d2280ca9909e64a198c8d433d1e99e1f2135efc984f0221e10709b1795' }
  )
  $sha = [System.Security.Cryptography.SHA256]::Create()
  foreach ($f in $shopFiles) {
    if (-not (Test-Path $f.b64)) { throw ($f.b64 + ' is not in the checkout') }
    $b64 = ([System.IO.File]::ReadAllText($f.b64)) -replace '\s', ''
    $bytes = [System.Convert]::FromBase64String($b64)
    $hex = ([System.BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLower()
    Say ($f.dst + ' decoded ' + $bytes.Length + ' bytes sha256 ' + $hex)
    if ($hex -ne $f.sha) { throw ('sha256 mismatch for ' + $f.dst) }
    $dir = Split-Path $f.dst -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllBytes($f.dst, $bytes)
    Say ('wrote ' + $f.dst + ' ' + (Get-Item $f.dst).Length + ' bytes')
  }
  $vp = 'srv\GameServer\GameServer.vcxproj'
  $q = [System.IO.File]::ReadAllText($vp)
  foreach ($h in @('ShopList.h', 'ShopPacket.h')) {
    $rel = 'Player\State\Login\' + $h
    if ($q -notmatch [regex]::Escape($rel)) {
      $q = $q -replace '(\s*<ClInclude Include="Query\.h" />)', ('$1' + "`r`n    <ClInclude Include=`"" + $rel + "`" />")
      Say ('vcxproj: ClInclude added for ' + $rel)
    }
  }
  [System.IO.File]::WriteAllText($vp, $q)
  Say ('Lobby.cpp has the shop cases: ' + ([System.IO.File]::ReadAllText('srv\GameServer\Player\State\Login\Lobby.cpp')).Contains('CN_EnterShop'))
  Say 'OK: the shop files'
} catch { Say 'FAILED: the shop files'; Say ('error: ' + $_.Exception.Message); exit 1 }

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
  if (Test-Path ($nmDir + '\CPSSOLib_MT.lib')) {
    Say ('CPSSOLib_MT.lib: ' + (Get-Item ($nmDir + '\CPSSOLib_MT.lib')).Length)
  } else {
    Say 'STOP: the CPSSO stub library was not made'
    exit 1
  }
  $proj = 'srv\GameServer\GameServer.vcxproj'
  $out = & msbuild $proj /p:Configuration=Release /p:Platform=Win32 /p:PlatformToolset=v143 /t:Build /v:minimal /nologo 2>&1
  $errLines = @($out | Where-Object { [string]$_ -match 'error [A-Z]+[0-9]+|error LNK|error MSB|fatal error' })
  Say ('--- msbuild errors: ' + $errLines.Count)
  foreach ($e in $errLines) { Say ([string]$e) }
  Say ('msbuild exit code: ' + $LASTEXITCODE)
  $exe = Get-ChildItem 'srv' -Recurse -Filter 'GameServer.exe' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $exe) { throw 'GameServer.exe was not built' }
  Say ('built: ' + $exe.FullName + ' ' + $exe.Length)
  $vcx = [System.IO.File]::ReadAllText('srv\GameServer\GameServer.vcxproj')
  Say ('record in the project: ' + ($vcx -match 'Record\\Provider\.cpp'))
  Say ('record obj built: ' + [bool](Get-ChildItem 'srv' -Recurse -Filter 'Provider.obj' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -match 'Record' } | Select-Object -First 1))
  Copy-Item $exe.FullName 'GameServer-loginex.exe' -Force
  if ($LASTEXITCODE -ne 0) { throw ('msbuild failed: ' + $LASTEXITCODE) }
  Say 'OK: build'
} catch { Say 'FAILED: build'; Say ('error: ' + $_.Exception.Message); exit 1 }

try {
  Say '## keep the exe for this run'
  if (-not (Test-Path 'dist')) { New-Item -ItemType Directory -Path 'dist' -Force | Out-Null }
  Copy-Item 'GameServer-loginex.exe' 'dist\GameServer-shop.exe' -Force
  $exeOut = Get-Item 'dist\GameServer-shop.exe'
  $hexOut = (Get-FileHash 'dist\GameServer-shop.exe' -Algorithm SHA256).Hash.ToLower()
  Say ('dist/GameServer-shop.exe ' + $exeOut.Length + ' bytes sha256 ' + $hexOut)
  Say 'nothing is published: the package stays on hold until hesham says so'
  Say 'OK: staging'
} catch { Say 'FAILED: staging'; Say ('error: ' + $_.Exception.Message); exit 1 }
