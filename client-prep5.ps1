$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

$src = 'src'

function Apply-One($patchPath, $splitPattern) {
  $text = [System.IO.File]::ReadAllText($patchPath)
  $text = $text -replace "`r`n", "`n"
  $parts = [regex]::Split($text, $splitPattern)
  $n = 0
  foreach ($part in $parts) {
    if ($part -notmatch '(?m)^\+\+\+ ') { continue }
    $n++
    $tmp = Join-Path $env:RUNNER_TEMP ("part" + $n + ".patch")
    [System.IO.File]::WriteAllText($tmp, ($part -replace "`n", "`r`n"))
    $name = ''
    foreach ($l in ($part -split "`n")) { if ($l -match '^\+\+\+ ') { $name = $l; break } }
    Say ('--- ' + $name)
    $o = & git -C $src apply -p1 --ignore-whitespace $tmp 2>&1
    foreach ($x in $o) { Say ([string]$x) }
    if ($LASTEXITCODE -eq 0) { Say 'applied' } else { Say ('REJECTED ' + $name) }
  }
}

Say '## the paid respawn, client half'
if (-not (Test-Path 'rp\respawn-pay-client.patch')) { Say 'WARN: rp\respawn-pay-client.patch is missing'; exit 1 }
Apply-One (Join-Path $PWD 'rp\respawn-pay-client.patch') '(?m)^(?=--- )'

Say '## the two files the patch cannot reach: Network.h and PlayerMgr.cpp'

$nh = Join-Path $src 'Game\ClientShellDLL\clientshellshared\Network.h'
$t = [System.IO.File]::ReadAllText($nh)
if ($t -notmatch 'CS_InstantRespawn') {
  $t = [regex]::Replace($t, '(__P_L::CN_Character[^\r\n]*\r?\n)', ('$1' + "`t__P_L::CS_InstantRespawn`tCS_InstantRespawn;" + "`r`n"), 1)
  $t = [regex]::Replace($t, '(void\s+CS_GetRoomInfo\(\);\r?\n)', ('$1' + "`tvoid`t`t`tCS_InstantRespawn();" + "`r`n"), 1)
  $t = [regex]::Replace($t, '(void\s+SC_Ranking\(\s*CPacket\*\s*pPacket\s*\);[^\r\n]*\r?\n)', ('$1' + "`tvoid`t`t`tSC_InstantRespawn( CPacket* pPacket );" + "`r`n"), 1)
  [System.IO.File]::WriteAllText($nh, $t)
  Say 'Network.h: inserted by hand'
}
Say ('Network.h has the member: ' + ([System.IO.File]::ReadAllText($nh) -match 'CS_InstantRespawn\s+CS_InstantRespawn;'))
Say ('Network.h declares the sender: ' + ([System.IO.File]::ReadAllText($nh) -match 'void\s+CS_InstantRespawn\(\);'))
Say ('Network.h declares the handler: ' + ([System.IO.File]::ReadAllText($nh) -match 'SC_InstantRespawn\(\s*CPacket\*'))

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
      Say 'PlayerMgr.cpp: the use-key block inserted by hand'
    }
  }
  $fn = "void CPlayerMgr::OnInstantRespawnReply( uint8 nResult )`r`n{`r`n`tif( nResult == __P_L::SA_InstantRespawn::E_RESULT::SUCCESS )`r`n`t{`r`n`t`tm_fEarliestRespawnTime = 0.0f;`r`n`t`treturn;`r`n`t}`r`n`tif( nResult == __P_L::SA_InstantRespawn::E_RESULT::FAIL_NOT_ENOUGH_MONEY )`r`n`t{`r`n`t`tm_bRespawnNoMoney = LTTRUE;`r`n`t}`r`n}`r`n`r`n"
  $k = $t.IndexOf('void CPlayerMgr::HandleRespawn()')
  if ($k -gt 0) { $t = $t.Insert($k, $fn); Say 'PlayerMgr.cpp: OnInstantRespawnReply inserted by hand' }
  [System.IO.File]::WriteAllText($pm, $t)
}
$c = [System.IO.File]::ReadAllText($pm)
Say ('PlayerMgr.cpp has the flag: ' + ($c -match 'm_bRespawnRequested'))
Say ('PlayerMgr.cpp has the reply handler: ' + ($c -match 'CPlayerMgr::OnInstantRespawnReply'))
Say ('PlayerMgr.cpp sends the request: ' + ($c -match 'g_Network\.CS_InstantRespawn\(\)'))
$n = [System.IO.File]::ReadAllText((Join-Path $src 'Game\ClientShellDLL\clientshellshared\Network.cpp'))
Say ('Network.cpp sends CS_InstantRespawn: ' + ($n -match 'CS_InstantRespawn'))

Say '## the occupation cumulative patch'
if (Test-Path 'occ\occupation-cumulative.patch') {
  Apply-One (Join-Path $PWD 'occ\occupation-cumulative.patch') '(?m)^(?=diff )'
} else { Say 'WARN: occ\occupation-cumulative.patch is missing' }
Say ('HUDDoomsday.cpp present: ' + (Test-Path (Join-Path $src 'Game\ClientShellDLL\sa\HUDDoomsday.cpp')))
Say ('MsgIDs.h touched: ' + ([System.IO.File]::ReadAllText((Join-Path $src 'Game\Shared\MsgIDs.h')) -match 'Occupation'))
Say 'DONE: the client prep'
