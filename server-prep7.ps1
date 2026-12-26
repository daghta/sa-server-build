$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

$root = (Get-Location).Path
$patch = Join-Path $root 'rp\respawn-pay.patch'
if (-not (Test-Path $patch)) { Say 'WARN: rp\respawn-pay.patch is missing'; exit 1 }

Push-Location 'srv'

Say '## the paid respawn, one file at a time'
$text = [System.IO.File]::ReadAllText($patch)
$text = $text -replace "`r`n", "`n"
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
  foreach ($x in $o) { if ([string]$x -notmatch 'trailing whitespace|^$') { Say ([string]$x) } }
  if ($LASTEXITCODE -eq 0) { Say ('applied ' + $name) } else { Say ('REJECTED ' + $name) }
}

Say '## RespawnRoom.cpp by hand'
$rr = 'GameServer\Player\State\Play\RespawnRoom.cpp'
if (Test-Path $rr) {
  $t = [System.IO.File]::ReadAllText($rr)
  if ($t -notmatch 'OnInstantRespawn\.h') {
    $t = [regex]::Replace($t, '(#include "\./CommonProcess/OnNetLoss\.h"\r?\n)', ('$1' + "#include `"./CommonProcess/OnInstantRespawn.h`"" + "`r`n"), 1)
  }
  if ($t -notmatch 'Share/Packet/Login\.h') {
    $t = [regex]::Replace($t, '(#include "\.\./\.\./\.\./\.\./Share/Packet/Service/Room\.h"\r?\n)', ('$1' + "#include `"../../../../Share/Packet/Login.h`"" + "`r`n"), 1)
  }
  if ($t -notmatch 'namespace\s+L\s*=\s*::Packet::Login') {
    $t = [regex]::Replace($t, '(namespace\s+R\s*=\s*::Packet::Service::Room;\r?\n)', ('$1' + "`tnamespace`t`t`t`tL = ::Packet::Login;" + "`r`n"), 1)
  }
  if ($t -notmatch 'CS_InstantRespawn::s_nCode') {
    $block = "`tcase L::CS_InstantRespawn::s_nCode :`r`n`t`tCommonProcess::OnInstantRespawn::Execute( i_pMemento, i_pPacket );`r`n`t`tbreak;`r`n`r`n"
    $i = $t.IndexOf('CommonProcess::OnNetLoss::Execute')
    if ($i -ge 0) {
      $j = $t.IndexOf('break;', $i)
      if ($j -gt 0) {
        $k = $t.IndexOf("`n", $j)
        if ($k -gt 0) { $t = $t.Insert($k + 1, $block) }
      }
    }
  }
  [System.IO.File]::WriteAllText($rr, $t)
  $c = [System.IO.File]::ReadAllText($rr)
  Say ('RespawnRoom: include ' + ($c -match 'OnInstantRespawn\.h') + ', Login.h ' + ($c -match 'Share/Packet/Login\.h') + ', alias ' + ($c -match 'Packet::Login') + ', case ' + ($c -match 'CS_InstantRespawn::s_nCode'))
} else { Say 'WARN: RespawnRoom.cpp is not in the tree' }

Say '## the two project files by hand'
$vp = 'GameServer\GameServer.vcxproj'
$t = [System.IO.File]::ReadAllText($vp)
$pairs = @(
  @('<ClInclude Include="NoneResponser\OnResult.h" />', '<ClInclude Include="NoneResponser\OnRespawnPay.h" />'),
  @('<ClInclude Include="Player\State\Play\CommonProcess\OnNetLoss.h" />', '<ClInclude Include="Player\State\Play\CommonProcess\OnInstantRespawn.h" />'),
  @('<ClCompile Include="NoneResponser\OnResult.cpp" />', '<ClCompile Include="NoneResponser\OnRespawnPay.cpp" />'),
  @('<ClCompile Include="Player\State\Play\CommonProcess\OnNetLoss.cpp" />', '<ClCompile Include="Player\State\Play\CommonProcess\OnInstantRespawn.cpp" />')
)
foreach ($pr in $pairs) {
  if ($t -notmatch [regex]::Escape($pr[1])) {
    if ($t -match [regex]::Escape($pr[0])) {
      $t = $t.Replace($pr[0], $pr[0] + "`r`n    " + $pr[1])
      Say ('vcxproj: added ' + $pr[1])
    } else { Say ('WARN: anchor missing for ' + $pr[1]) }
  }
}
[System.IO.File]::WriteAllText($vp, $t)
$v = [System.IO.File]::ReadAllText($vp)
Say ('respawn in the project: ' + ($v -match 'OnRespawnPay\.cpp'))
Say ('instant respawn in the project: ' + ($v -match 'OnInstantRespawn\.cpp'))

Pop-Location
Say 'DONE: the server prep'
