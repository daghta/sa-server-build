$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

$src = 'src'
$root = (Get-Location).Path

function Apply-One($patchPath, $splitPattern) {
  $text = [System.IO.File]::ReadAllText($patchPath) -replace "`r`n", "`n"
  $parts = [regex]::Split($text, $splitPattern)
  $n = 0
  foreach ($part in $parts) {
    if ($part -notmatch '(?m)^\+\+\+ ') { continue }
    $n++
    $tmp = Join-Path $env:RUNNER_TEMP ('pp' + $n + '.patch')
    [System.IO.File]::WriteAllText($tmp, ($part -replace "`n", "`r`n"))
    $name = ''
    foreach ($l in ($part -split "`n")) { if ($l -match '^\+\+\+ ') { $name = $l; break } }
    $o = & git -C $src apply -p1 --ignore-whitespace $tmp 2>&1
    if ($LASTEXITCODE -eq 0) { Say ('applied ' + $name) } else {
      foreach ($x in $o) { if ([string]$x -match 'error') { Say ([string]$x) } }
      Say ('REJECTED ' + $name)
    }
  }
}


function Insert-After($absPath, $anchor, $text, $label) {
  if (-not (Test-Path $absPath)) { Say ($label + ': NO FILE'); return }
  $t = [System.IO.File]::ReadAllText($absPath)
  if ($t.Contains($text)) { Say ($label + ': already there'); return }
  $i = $t.IndexOf($anchor)
  if ($i -lt 0) { Say ($label + ': ANCHOR NOT FOUND'); return }
  $j = $t.IndexOf("`n", $i)
  if ($j -lt 0) { Say ($label + ': no end of line'); return }
  [System.IO.File]::WriteAllText($absPath, $t.Insert($j + 1, $text + "`r`n"))
  Say ($label + ': inserted')
}

Say '## the vampire client patch'
Apply-One (Join-Path $root 'vp\vampire-client.patch') '(?m)^(?=--- )'


Say '## the occupation mode, the final cumulative patch'
$base = 'https://github.com/' + $env:GITHUB_REPOSITORY + '/raw/main/of5/'
$occPatch = Join-Path $env:RUNNER_TEMP 'occ.patch'
Invoke-WebRequest -Uri ($base + 'occ-client-cumulative%20(2).patch') -OutFile $occPatch -MaximumRedirection 5
Say ('occ patch bytes: ' + (Get-Item $occPatch).Length)
Apply-One $occPatch '(?m)^(?=diff )'


Say '## the occupation delta'
$deltaPatch = Join-Path $env:RUNNER_TEMP 'occd.patch'
Invoke-WebRequest -Uri ($base + 'occ-client-delta%20(2).patch') -OutFile $deltaPatch -MaximumRedirection 5
Say ('delta bytes: ' + (Get-Item $deltaPatch).Length)
Apply-One $deltaPatch '(?m)^(?=diff )'


Say '## Network.h by hand'
$nh = Join-Path $src 'Game\ClientShellDLL\clientshellshared\Network.h'
Insert-After $nh '__P_L::CN_Character			CS_Character;' "`t__P_L::CS_InstantRespawn`tCS_InstantRespawn;" 'Network.h respawn packet'
Insert-After $nh '__P_G::CN_Timeout			CS_TimeOut;' "`t__P_G::CN_OccupationResult`tCS_OccupationResult;" 'Network.h occupation packet'
Insert-After $nh 'void			CS_TimeOut();' "`tvoid			CS_OccupationResult( uint8 nTeam );" 'Network.h occupation send'
Insert-After $nh 'void			CS_GetRoomInfo();' "`tvoid			CS_InstantRespawn();" 'Network.h respawn send'
Insert-After $nh 'void			SC_Ranking( CPacket* pPacket );' "`tvoid			SC_InstantRespawn( CPacket* pPacket );" 'Network.h respawn handler'
$nhn = [System.IO.File]::ReadAllText($nh)
Say ('Network.h ok: occupation ' + $nhn.Contains('CS_OccupationResult') + ', respawn ' + $nhn.Contains('CS_InstantRespawn'))


Say '## PlayerMgr.cpp by hand'
$pm = Join-Path $src 'Game\ClientShellDLL\clientshellshared\PlayerMgr.cpp'
$t = [System.IO.File]::ReadAllText($pm)
if ($t -notmatch 'm_bRespawnRequested') {
  $t = [regex]::Replace($t, '(m_fEarliestRespawnTime\s*=\s*0\.0f;)', ('$1' + "`r`n`tm_bRespawnRequested`t`t= LTFALSE;`r`n`tm_bRespawnNoMoney`t`t= LTFALSE;"), 1)
  $t = [regex]::Replace($t, '(m_fSendRespawnTime\s*=\s*0\.0f;)', ('$1' + "`r`n`t`t`t`t`t`tm_bRespawnRequested`t= LTFALSE;`r`n`t`t`t`t`t`tm_bRespawnNoMoney`t= LTFALSE;"), 1)
  $i = $t.IndexOf('if (IsMultiplayerGame() && !IsRevivePlayerGameType() )')
  if ($i -ge 0) {
    $j = $t.IndexOf('{', $i)
    if ($j -gt 0) {
      $block = "`r`n`t`t`t// Occupation mode: one press of the use key buys an instant respawn.`r`n`t`t`t// The charge happens on the server; this only asks for it.`r`n`t`t`tif ( !m_bRespawnRequested && g_pLTClient->IsCommandOn( COMMAND_ID_ACTIVATE ))`r`n`t`t`t{`r`n`t`t`t`tm_bRespawnRequested = LTTRUE;`r`n`t`t`t`tg_Network.CS_InstantRespawn();`r`n`t`t`t}`r`n"
      $t = $t.Insert($j + 1, $block)
      Say 'PlayerMgr.cpp: the use-key block inserted'
    }
  }
  $fn = "void CPlayerMgr::OnInstantRespawnReply( uint8 nResult )`r`n{`r`n`tif( nResult == __P_L::SA_InstantRespawn::E_RESULT::SUCCESS )`r`n`t{`r`n`t`tm_fEarliestRespawnTime = 0.0f;`r`n`t`treturn;`r`n`t}`r`n`tif( nResult == __P_L::SA_InstantRespawn::E_RESULT::FAIL_NOT_ENOUGH_MONEY )`r`n`t{`r`n`t`tm_bRespawnNoMoney = LTTRUE;`r`n`t}`r`n}`r`n`r`n"
  $k = $t.IndexOf('void CPlayerMgr::HandleRespawn()')
  if ($k -gt 0) { $t = $t.Insert($k, $fn); Say 'PlayerMgr.cpp: the reply handler inserted' }
  [System.IO.File]::WriteAllText($pm, $t)
}
Say ('PlayerMgr.cpp ok: ' + (([System.IO.File]::ReadAllText($pm)) -match 'CPlayerMgr::OnInstantRespawnReply'))


Say '## the hud files and their lines'
$sa = Join-Path $src 'Game\ClientShellDLL\sa'
$shared = Join-Path $src 'Game\ClientShellDLL\clientshellshared'
foreach ($f in @('HUDBigHead.h','HUDBigHead.cpp')) { Copy-Item (Join-Path $root ('bh\client\' + $f)) (Join-Path $sa $f) -Force }
foreach ($f in @('BigHead.h','BigHead.cpp')) { Copy-Item (Join-Path $root ('bh\client\' + $f)) (Join-Path $shared $f) -Force }
foreach ($f in @('HUDVampire.h','HUDVampire.cpp')) { Copy-Item (Join-Path $root ('hud\' + $f)) (Join-Path $sa $f) -Force }

$h = Join-Path $sa 'SAHUDMgr.h'
$t = [System.IO.File]::ReadAllText($h)
if ($t -notmatch 'HUDBigHead\.h') {
  $t = $t.Replace('#include "HUDDoomsday.h"', '#include "HUDDoomsday.h"' + "`r`n" + '#include "HUDBigHead.h"' + "`r`n" + '#include "HUDVampire.h"')
}
if ($t -notmatch 'm_BigHead') {
  $t = [regex]::Replace($t, '(CHUDDoomsday\s+m_Doomsday;)', ('$1' + "`r`n`tCHUDBigHead`t`t`tm_BigHead;" + "`r`n`tCHUDVampire`t`t`tm_Vampire;"), 1)
}
[System.IO.File]::WriteAllText($h, $t)
Say ('SAHUDMgr.h ok: ' + ((([System.IO.File]::ReadAllText($h)) -match 'm_BigHead') -and (([System.IO.File]::ReadAllText($h)) -match 'm_Vampire')))

$c = Join-Path $sa 'SAHUDMgr.cpp'
$t = [System.IO.File]::ReadAllText($c)
if ($t -notmatch 'push_back\(&m_BigHead\)') {
  $t = [regex]::Replace($t, '(m_itemArray\.push_back\(&m_Doomsday\);[^\r\n]*)', ('$1' + "`r`n`tm_itemArray.push_back(&m_BigHead);" + "`r`n`tm_itemArray.push_back(&m_Vampire);"), 1)
}
[System.IO.File]::WriteAllText($c, $t)
Say ('SAHUDMgr.cpp ok: ' + ((([System.IO.File]::ReadAllText($c)) -match 'push_back\(&m_BigHead\)') -and (([System.IO.File]::ReadAllText($c)) -match 'push_back\(&m_Vampire\)')))

$v = Join-Path $sa 'ClientShellDLL.vcxproj'
$t = [System.IO.File]::ReadAllText($v)
$map = @{
  '<ClCompile Include="HUDDoomsday.cpp" />' = '<ClCompile Include="HUDBigHead.cpp" />'
  '<ClCompile Include="HUDBigHead.cpp" />' = '<ClCompile Include="HUDVampire.cpp" />'
  '<ClCompile Include="HUDVampire.cpp" />' = '<ClCompile Include="..\clientshellshared\BigHead.cpp" />'
  '<ClInclude Include="HUDDoomsday.h" />' = '<ClInclude Include="HUDBigHead.h" />'
  '<ClInclude Include="HUDBigHead.h" />' = '<ClInclude Include="HUDVampire.h" />'
  '<ClInclude Include="HUDVampire.h" />' = '<ClInclude Include="..\clientshellshared\BigHead.h" />'
}
foreach ($k in @('<ClCompile Include="HUDDoomsday.cpp" />','<ClCompile Include="HUDBigHead.cpp" />','<ClCompile Include="HUDVampire.cpp" />','<ClInclude Include="HUDDoomsday.h" />','<ClInclude Include="HUDBigHead.h" />','<ClInclude Include="HUDVampire.h" />')) {
  $line = $map[$k]
  if ($t.Contains($line)) { continue }
  $i = $t.IndexOf($k)
  if ($i -lt 0) { Say ('vcxproj: ANCHOR NOT FOUND ' + $k); continue }
  $j = $t.IndexOf("`n", $i)
  $t = $t.Insert($j + 1, '    ' + $line + "`r`n")
  Say ('vcxproj: added ' + $line)
}
[System.IO.File]::WriteAllText($v, $t)
Say ('vcxproj ok: ' + ((([System.IO.File]::ReadAllText($v)) -match 'HUDBigHead\.cpp') -and (([System.IO.File]::ReadAllText($v)) -match 'HUDVampire\.cpp')))


Say '## the login patch'
& pwsh -NoProfile -File (Join-Path $root 'cf\patch-login.ps1')


Say '## the art'
$a = Join-Path $root 'bh\assets'
if (Test-Path $a) { Copy-Item (Join-Path $a '*') (Join-Path $src 'Game') -Recurse -Force; Say 'bighead art copied' }
$hz = Join-Path $root 'occ3\hud_occupation_sa_interface.zip'
if (Test-Path $hz) {
  Expand-Archive -Path $hz -DestinationPath 'occart' -Force
  $from = Join-Path $root 'occart\sa_interface'
  if (Test-Path $from) {
    Copy-Item (Join-Path $from '*') (Join-Path $src 'Game\SA_INTERFACE') -Recurse -Force
    Say ('occupation art files: ' + (Get-ChildItem $from -Recurse -File).Count)
  } else { Say 'WARN: occart\sa_interface is missing' }
} else { Say 'WARN: the occupation asset zip is not in the repo' }
Say 'DONE: the client prep'

