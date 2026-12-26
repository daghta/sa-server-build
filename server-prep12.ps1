$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

$root = (Get-Location).Path
$patch = Join-Path $root 'of3\occ-server-occ.patch'
if (-not (Test-Path $patch)) { Say 'WARN: of3\occ-server-occ.patch is missing'; exit 1 }

Push-Location 'srv'

Say '## the paid respawn, one file at a time'
$text = [System.IO.File]::ReadAllText($patch) -replace "`r`n", "`n"
$parts = [regex]::Split($text, '(?m)^(?=--- )')
$n = 0
foreach ($part in $parts) {
  if ($part -notmatch '(?m)^\+\+\+ ') { continue }
  $name = ''
  foreach ($l in ($part -split "`n")) { if ($l -match '^\+\+\+ ') { $name = $l; break } }
  if ($name -match 'GameServer\.vcxproj') { Say ('skipped ' + $name); continue }
  $n++
  $tmp = Join-Path $env:RUNNER_TEMP ('srvpart' + $n + '.patch')
  [System.IO.File]::WriteAllText($tmp, ($part -replace "`n", "`r`n"))
  $o = & git apply -p1 --ignore-whitespace $tmp 2>&1
  if ($LASTEXITCODE -eq 0) { Say ('applied ' + $name) } else {
    foreach ($x in $o) { if ([string]$x -match 'error') { Say ([string]$x) } }
    Say ('REJECTED ' + $name)
  }
}
Pop-Location

function Insert-Line($absPath, $anchor, $text, $label) {
  if (-not (Test-Path $absPath)) { Say ($label + ': NO FILE ' + $absPath); return }
  $t = [System.IO.File]::ReadAllText($absPath)
  if ($t.Contains($text)) { Say ($label + ': already there'); return }
  $i = $t.IndexOf($anchor)
  if ($i -lt 0) { Say ($label + ': ANCHOR NOT FOUND'); return }
  $j = $t.IndexOf("`n", $i)
  if ($j -lt 0) { Say ($label + ': no end of line'); return }
  $t = $t.Insert($j + 1, $text + "`r`n")
  [System.IO.File]::WriteAllText($absPath, $t)
  Say ($label + ': inserted')
}

Say '## RespawnRoom.cpp by hand'
$rr = Join-Path $root 'srv\GameServer\Player\State\Play\RespawnRoom.cpp'
Insert-Line $rr '#include "./CommonProcess/OnNetLoss.h"' '#include "./CommonProcess/OnInstantRespawn.h"' 'RespawnRoom include'
Insert-Line $rr '#include "../../../../Share/Packet/Service/Room.h"' '#include "../../../../Share/Packet/Login.h"' 'RespawnRoom Login.h'
Insert-Line $rr 'namespace				R = ::Packet::Service::Room;' "`tnamespace`t`t`t`tL = ::Packet::Login;" 'RespawnRoom alias'
if (Test-Path $rr) {
  $t = [System.IO.File]::ReadAllText($rr)
  if (-not $t.Contains('CS_InstantRespawn::s_nCode')) {
    $i = $t.IndexOf('CommonProcess::OnNetLoss::Execute')
    if ($i -ge 0) {
      $j = $t.IndexOf('break;', $i)
      if ($j -gt 0) {
        $k = $t.IndexOf("`n", $j)
        if ($k -gt 0) {
          $blk = "`tcase L::CS_InstantRespawn::s_nCode :`r`n`t`tCommonProcess::OnInstantRespawn::Execute( i_pMemento, i_pPacket );`r`n`t`tbreak;`r`n"
          $t = $t.Insert($k + 1, $blk)
          [System.IO.File]::WriteAllText($rr, $t)
          Say 'RespawnRoom case: inserted'
        } else { Say 'RespawnRoom case: no end of line' }
      } else { Say 'RespawnRoom case: no break found' }
    } else { Say 'RespawnRoom case: ANCHOR NOT FOUND' }
  }
  $c = [System.IO.File]::ReadAllText($rr)
  Say ('RespawnRoom ok: include ' + $c.Contains('OnInstantRespawn.h') + ', login ' + $c.Contains('Share/Packet/Login.h') + ', alias ' + $c.Contains('Packet::Login') + ', case ' + $c.Contains('CS_InstantRespawn::s_nCode'))
}

Say '## the two project files by hand'
$vp = Join-Path $root 'srv\GameServer\GameServer.vcxproj'
Insert-Line $vp '<ClInclude Include="NoneResponser\OnResult.h" />' '<ClInclude Include="NoneResponser\OnRespawnPay.h" />' 'vcxproj OnRespawnPay.h'
Insert-Line $vp '<ClInclude Include="Player\State\Play\CommonProcess\OnNetLoss.h" />' '<ClInclude Include="Player\State\Play\CommonProcess\OnInstantRespawn.h" />' 'vcxproj OnInstantRespawn.h'
Insert-Line $vp '<ClCompile Include="NoneResponser\OnResult.cpp" />' '<ClCompile Include="NoneResponser\OnRespawnPay.cpp" />' 'vcxproj OnRespawnPay.cpp'
Insert-Line $vp '<ClCompile Include="Player\State\Play\CommonProcess\OnNetLoss.cpp" />' '<ClCompile Include="Player\State\Play\CommonProcess\OnInstantRespawn.cpp" />' 'vcxproj OnInstantRespawn.cpp'
$v = [System.IO.File]::ReadAllText($vp)
Say ('respawn in the project: ' + $v.Contains('OnRespawnPay.cpp'))
Say ('instant respawn in the project: ' + $v.Contains('OnInstantRespawn.cpp'))
Say '## OnInstantRespawn.cpp: the IRoom include'
$oir = Join-Path $root 'srv\GameServer\Player\State\Play\CommonProcess\OnInstantRespawn.cpp'
Insert-Line $oir '#include "../../../../Query.h"' '#include "../../../../IRoom.h"' 'OnInstantRespawn IRoom'
if (Test-Path $oir) { Say ('OnInstantRespawn has IRoom: ' + ([System.IO.File]::ReadAllText($oir)).Contains('IRoom.h')) }
Say 'DONE: the server prep'
