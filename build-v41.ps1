$ErrorActionPreference = 'Stop'
$env:GITHUB_ENV = Join-Path $env:RUNNER_TEMP 'ghenv.txt'
Set-Content -Path $env:GITHUB_ENV -Value '' -Encoding utf8
function Import-GhEnv { if (Test-Path $env:GITHUB_ENV) { Get-Content $env:GITHUB_ENV | ForEach-Object { if ($_ -match '^([^=]+)=(.*)$') { Set-Item -Path ('env:' + $matches[1]) -Value $matches[2] } } } }
function Say($m) { Write-Host $m; $m | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8 }
Say '## build-v37: bighead HUD + vampire, one client, with VAMPIRE.TXT'

# ===== Fetch the client source asset
$ErrorActionPreference = 'Stop'
try {
$h = @{ Authorization = "Bearer $env:GITHUB_TOKEN"; Accept = "application/vnd.github+json" }
$rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$env:GITHUB_REPOSITORY/releases/tags/$env:ASSET_TAG" -Headers $h
$a = $rel.assets | Where-Object { $_.name -like 'clientsrc*.zip' } | Sort-Object updated_at -Descending | Select-Object -First 1
if (-not $a) { throw "no clientsrc*.zip asset" }
Write-Host ("using asset {0} size={1}" -f $a.name, $a.size)
Invoke-WebRequest -Uri $a.url -Headers @{ Authorization = "Bearer $env:GITHUB_TOKEN"; Accept = "application/octet-stream" } -OutFile 'clientsrc.zip'
Expand-Archive -Path 'clientsrc.zip' -DestinationPath src -Force
Write-Host 'CLIENT_SOURCE_READY'
"OK: Fetch the client source asset" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Fetch the client source asset" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}

# ===== Copy the Record screen into the client tree
$ErrorActionPreference = 'Stop'
try {
$ErrorActionPreference = 'Stop'
$inv = Get-ChildItem src -Recurse -Filter ScreenInventory.cpp | Select-Object -First 1
if (-not $inv) { throw 'ScreenInventory.cpp not found in the asset' }
$sa = $inv.DirectoryName
Write-Host ("SA_DIR=" + $sa)
foreach ($pair in @(@('ScreenRecord-v3.cpp','ScreenRecord.cpp'), @('ScreenRecord.h','ScreenRecord.h'))) {
  if (-not (Test-Path $pair[0])) { throw "missing $($pair[0])" }
  Copy-Item $pair[0] (Join-Path $sa $pair[1]) -Force
}
if (-not (Test-Path (Join-Path $sa 'ScreenRecord.cpp'))) { throw 'ScreenRecord.cpp not copied' }
Write-Host 'RECORD_SCREEN_COPIED'
"OK: Copy the Record screen into the client tree" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Copy the Record screen into the client tree" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}

# ===== SHOP: the client Network.cpp (clears the shop once, logs every row)
$ErrorActionPreference = 'Stop'
try {
$netS = Get-ChildItem src -Recurse -Filter Network.cpp | Where-Object { $_.FullName -match 'clientshellshared' } | Select-Object -First 1
if (-not $netS) { $netS = Get-ChildItem src -Recurse -Filter Network.cpp | Select-Object -First 1 }
if (-not $netS) { throw 'client Network.cpp not found in the asset' }
if (-not (Test-Path 'shop-src\Network.cpp')) { throw 'missing shop-src/Network.cpp' }
Copy-Item 'shop-src\Network.cpp' $netS.FullName -Force
$tN = [System.IO.File]::ReadAllText($netS.FullName)
if ($tN -notmatch 'SHOPROW') { throw 'shop chunks: the row log is missing' }
if ($tN -notmatch 'shop\.log') { throw 'shop chunks: the shop.log file log is missing' }
if ($tN -notmatch 'shop list cleared') { throw 'shop chunks: the clear did not move to SC_EnterShop' }
$nClear = ([regex]::Matches($tN, 'RemoveAllShop\(\)')).Count
if ($nClear -ne 1) { throw ('shop chunks: RemoveAllShop appears ' + $nClear + ' times, expected 1') }
Write-Host ('SHOP_NETWORK=' + $netS.FullName + ' ' + (Get-Item $netS.FullName).Length)
Say ('OK: SHOP Network.cpp from shop-src ' + (Get-Item $netS.FullName).Length + ' bytes, RemoveAllShop x1')
} catch {
Say 'FAILED: SHOP Network.cpp'
Say ('error: ' + $_.Exception.Message)
Say ('line: ' + $_.InvocationInfo.ScriptLineNumber)
exit 1
}

# ===== Register the screen id
$ErrorActionPreference = 'Stop'
try {
$ErrorActionPreference = 'Stop'
$p = (Get-ChildItem src -Recurse -Filter ScreenEnum.h | Select-Object -First 1)
if (-not $p) { throw 'ScreenEnum.h not found' }
$f = $p.FullName
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'ADD_SCREEN\(RECORD') {
  $anchor = 'ADD_SCREEN(UNASSIGNED,GenericScreen)'
  $i = $t.IndexOf($anchor)
  if ($i -lt 0) { throw 'ScreenEnum anchor missing' }
  $t = $t.Insert($i, "ADD_SCREEN(RECORD, ScreenRecord)`r`n")
  [System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
  Write-Host 'SCREEN_REGISTERED'
}
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'ADD_SCREEN\(RECORD, ScreenRecord\)') { throw 'record screen not in the enum' }
Select-String -Path $f -Pattern 'ADD_SCREEN\(RECORD','ADD_SCREEN\(UNASSIGNED' | ForEach-Object { Write-Host $_.Line.Trim() }
"OK: Register the screen id" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Register the screen id" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}

# ===== Add the screen command id
$ErrorActionPreference = 'Stop'
try {
$ErrorActionPreference = 'Stop'
$p = (Get-ChildItem src -Recurse -Filter ScreenCommands.h | Select-Object -First 1)
if (-not $p) { throw 'ScreenCommands.h not found' }
$f = $p.FullName
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'CMD_RECORD,') {
  $m = [regex]::Match($t, '(\r?\n)([ \t]*)CMD_CLAN,')
  if (-not $m.Success) { throw 'CMD_CLAN entry not found' }
  $ins = $m.Groups[1].Value + $m.Groups[2].Value + 'CMD_RECORD,' 
  $t = $t.Insert($m.Index + $m.Length, $ins)
  [System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
  Write-Host 'CMD_RECORD_ADDED'
}
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'CMD_RECORD,') { throw 'CMD_RECORD missing' }
Select-String -Path $f -Pattern 'CMD_CLAN,','CMD_RECORD,' | ForEach-Object { Write-Host $_.Line.Trim() }
"OK: Add the screen command id" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Add the screen command id" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}

# ===== Add the screen to the screen manager
$ErrorActionPreference = 'Stop'
try {
$ErrorActionPreference = 'Stop'
$p = (Get-ChildItem src -Recurse -Filter SAScreenMgr.cpp | Select-Object -First 1)
if (-not $p) { throw 'SAScreenMgr.cpp not found' }
$f = $p.FullName
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'ScreenRecord\.h') {
  $anchor = '#include "ScreenShop.h"'
  $i = $t.IndexOf($anchor)
  if ($i -lt 0) { throw 'ScreenShop include missing' }
  $t = $t.Insert($i + $anchor.Length, "`r`n#include `"ScreenRecord.h`"")
}
if ($t -notmatch 'SCREEN_ID_RECORD') {
  $t = [regex]::Replace($t, '(case SCREEN_ID_SHOP\s*:\s*\r?\n\s*pScreen = debug_new\(CScreenShop\);\s*\r?\n\s*break;)', "`$1`r`n`tcase SCREEN_ID_RECORD :`r`n`t`tpScreen = debug_new(CScreenRecord);`r`n`t`tbreak;", 1)
}
[System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'SCREEN_ID_RECORD') { throw 'record case not added' }
Select-String -Path $f -Pattern 'ScreenRecord','SCREEN_ID_RECORD' | ForEach-Object { Write-Host ($_.LineNumber.ToString() + ': ' + $_.Line.Trim()) }
"OK: Add the screen to the screen manager" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Add the screen to the screen manager" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}

# ===== Add the Record button to the main screen
$ErrorActionPreference = 'Stop'
try {
$ErrorActionPreference = 'Stop'

# --- header member
$ph = (Get-ChildItem src -Recurse -Filter ScreenMain.h | Select-Object -First 1)
if (-not $ph) { throw 'ScreenMain.h not found' }
$fh = $ph.FullName
$th = [System.IO.File]::ReadAllText($fh)
if ($th -notmatch 'm_pBtnRecord') {
  $m = [regex]::Match($th, '([ \t]*)CLTGUIButton\*[ \t]*m_pBtnClan\s*;')
  if (-not $m.Success) { throw 'm_pBtnClan member not found' }
  $line = $m.Groups[1].Value + 'CLTGUIButton*' + "`t" + 'm_pBtnRecord;'
  $th = $th.Insert($m.Index + $m.Length, "`r`n" + $line)
  [System.IO.File]::WriteAllText($fh, $th, (New-Object System.Text.UTF8Encoding($false)))
  Write-Host 'HEADER_MEMBER_ADDED'
}

# --- build + command handler
$p = (Get-ChildItem src -Recurse -Filter ScreenMain.cpp | Select-Object -First 1)
if (-not $p) { throw 'ScreenMain.cpp not found' }
$f = $p.FullName
$t = [System.IO.File]::ReadAllText($f)

if ($t -notmatch 'TBtnRecordRt') {
  $m = [regex]::Match($t, 'm_pBtnClan\s*=\s*AddButton\([^;]*;')
  if (-not $m.Success) { throw 'm_pBtnClan AddButton block not found' }
  $block = "`r`n`tm_pBtnRecord`t`t`t= AddButton(CMD_RECORD, `"TBtnRecordRt`",`r`n`t`t`t`t`t`t`t`t`t`"TBtnRecordN`", `"TBtnRecordH`",`r`n`t`t`t`t`t`t`t`t`t`"TBtnRecordD`", `"TBtnRecordC`", LTTRUE );"
  $t = $t.Insert($m.Index + $m.Length, $block)
  Write-Host 'BUTTON_ADDED'
}

if ($t -notmatch 'case CMD_RECORD') {
  $m = [regex]::Match($t, 'case CMD_CLAN\s*:')
  if (-not $m.Success) { throw 'CMD_CLAN case not found' }
  $block = "`tcase CMD_RECORD:`r`n`t`t{`r`n`t`t`tg_pInterfaceMgr->SwitchToScreen( SCREEN_ID_RECORD );`r`n`t`t}`r`n`t`tbreak;`r`n`r`n`t"
  $t = $t.Insert($m.Index, $block)
  Write-Host 'COMMAND_ADDED'
}

[System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
$t = [System.IO.File]::ReadAllText($f)
foreach ($need in @('TBtnRecordRt','case CMD_RECORD','SCREEN_ID_RECORD')) {
  if ($t -notmatch [regex]::Escape($need)) { throw "ScreenMain.cpp missing $need" }
}
Select-String -Path $f -Pattern 'TBtnRecordRt','case CMD_RECORD','SCREEN_ID_RECORD' | ForEach-Object { Write-Host ($_.LineNumber.ToString() + ': ' + $_.Line.Trim()) }
"OK: Add the Record button to the main screen" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Add the Record button to the main screen" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}

# ===== Add the layout section and the main menu button rect
$ErrorActionPreference = 'Stop'
try {
$ErrorActionPreference = 'Stop'
$p = (Get-ChildItem src -Recurse -Filter LAYOUT.TXT | Select-Object -First 1)
if (-not $p) {
  $dstDir = Join-Path 'src' 'Game\SA_SCRIPTS'
  New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
  if (-not (Test-Path 'LAYOUT-2009.TXT')) { throw 'LAYOUT-2009.TXT missing from the repo' }
  Copy-Item 'LAYOUT-2009.TXT' (Join-Path $dstDir 'LAYOUT.TXT') -Force
  $p = Get-Item (Join-Path $dstDir 'LAYOUT.TXT')
  "created LAYOUT.TXT at $($p.FullName)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
}
$f = $p.FullName
Write-Host ('LAYOUT=' + $f)
$t = [System.IO.File]::ReadAllText($f)

if ($t -notmatch '\[ScreenRecord\]') {
  $sec = [System.IO.File]::ReadAllText('LAYOUT-ScreenRecord-section.txt')
  $t = $t.TrimEnd() + "`r`n`r`n" + $sec + "`r`n"
  Write-Host 'RECORD_SECTION_APPENDED'
}

if ($t -notmatch 'TBtnRecordRt') {
  $i = $t.IndexOf('[ScreenMain]')
  if ($i -lt 0) { throw '[ScreenMain] not found' }
  $j = $t.IndexOf('TBtnExitRt', $i)
  if ($j -lt 0) { throw 'TBtnExitRt not found inside [ScreenMain]' }
  $block = "// Record`r`nTBtnRecordRt`t`t= (99,186,194,218)`r`nTBtnRecordN`t`t= `"sa_interface\menu\Textures\Record\TBtnRecordN.dtx`"`r`nTBtnRecordH`t`t= `"sa_interface\menu\Textures\Record\TBtnRecordH.dtx`"`r`nTBtnRecordD`t`t= `"sa_interface\menu\Textures\Record\TBtnRecordD.dtx`"`r`nTBtnRecordC`t`t= `"sa_interface\menu\Textures\Record\TBtnRecordC.dtx`"`r`n`r`n"
  $t = $t.Insert($j, $block)
  Write-Host 'MAIN_BUTTON_ADDED'
}

[System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
$t = [System.IO.File]::ReadAllText($f)
foreach ($need in @('[ScreenRecord]','TBtnRecordRt','LTabRecordRt','StepMedal0Rt','AchieveBarRt')) {
  if ($t -notmatch [regex]::Escape($need)) { throw "LAYOUT.TXT missing $need" }
}
Select-String -Path $f -Pattern '\[ScreenRecord\]','TBtnRecordRt' | ForEach-Object { Write-Host ($_.LineNumber.ToString() + ': ' + $_.Line.Trim()) }
"OK: Add the layout section and the main menu button rect" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Add the layout section and the main menu button rect" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}

# ===== Apply the revo ScreenMain section
$ErrorActionPreference = 'Stop'
try {
$sum = $env:GITHUB_STEP_SUMMARY
$p = (Get-ChildItem src -Recurse -Filter LAYOUT.TXT | Select-Object -First 1)
if (-not $p) { throw 'LAYOUT.TXT still missing' }
if (-not (Test-Path 'ScreenMain-revo.txt')) { throw 'ScreenMain-revo.txt missing from the repo' }
python apply_layout.py $p.FullName ScreenMain ScreenMain-revo.txt 2>&1 | Tee-Object -FilePath $sum -Append
if ($LASTEXITCODE -ne 0) { throw "apply_layout failed rc=$LASTEXITCODE" }
"OK: Apply the revo ScreenMain section" | Out-File -FilePath $sum -Append -Encoding utf8
} catch {
"FAILED: Apply the revo ScreenMain section" | Out-File -FilePath $sum -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $sum -Append -Encoding utf8
exit 1
}

# ===== Unpack the lobby textures
$ErrorActionPreference = 'Stop'
try {
$sum = $env:GITHUB_STEP_SUMMARY
if (-not (Test-Path 'lobby-assets.zip')) { throw 'lobby-assets.zip missing from the repo' }
$game = Join-Path 'src' 'Game'
Expand-Archive -Path 'lobby-assets.zip' -DestinationPath $game -Force
$n = (Get-ChildItem $game -Recurse -Filter *.dtx | Measure-Object).Count
"dtx files in the tree: $n" | Out-File -FilePath $sum -Append -Encoding utf8
$f = Join-Path $game 'sa_interface\menu\Textures\main\Backframe0.dtx'
"Backframe0 present: $(Test-Path $f)" | Out-File -FilePath $sum -Append -Encoding utf8
"OK: Unpack the lobby textures" | Out-File -FilePath $sum -Append -Encoding utf8
} catch {
"FAILED: Unpack the lobby textures" | Out-File -FilePath $sum -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $sum -Append -Encoding utf8
exit 1
}

# ===== Unpack the cloud texture
try {
  $sum = $env:GITHUB_STEP_SUMMARY
  if (-not (Test-Path 'cloud-assets.zip')) { throw 'cloud-assets.zip missing from the repo' }
  $game = Join-Path 'src' 'Game'
  Expand-Archive -Path 'cloud-assets.zip' -DestinationPath $game -Force
  $f = Join-Path $game 'SA_INTERFACE\MENU\TEXTURES\COMMON\BackFrameCloud.dtx'
  if (-not (Test-Path $f)) { throw 'BackFrameCloud.dtx did not land in the tree' }
  Say ('cloud texture: ' + $f + ' ' + (Get-Item $f).Length + ' bytes')
  Say 'OK: Unpack the cloud texture'
} catch {
  Say 'FAILED: Unpack the cloud texture'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== Unpack the music
try {
  if (-not (Test-Path 'music-assets.zip')) { throw 'music-assets.zip missing from the repo' }
  $game = Join-Path 'src' 'Game'
  Expand-Archive -Path 'music-assets.zip' -DestinationPath $game -Force
  $m = Get-ChildItem $game -Recurse -Filter 'BG_LOBBY.WAV' -ErrorAction SilentlyContinue
  foreach ($f in $m) { Say ('music: ' + $f.FullName + ' ' + $f.Length) }
  if (-not $m) { throw 'BG_LOBBY.WAV did not land in the tree' }
  Say 'OK: Unpack the music'
} catch {
  Say 'FAILED: Unpack the music'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== Unpack the screen textures
try {
  if (-not (Test-Path 'screens-assets.zip')) { throw 'screens-assets.zip missing from the repo' }
  Expand-Archive -Path 'screens-assets.zip' -DestinationPath (Join-Path 'src' 'Game') -Force
  $n = (Get-ChildItem (Join-Path 'src' 'Game') -Recurse -Filter '*.dtx' | Measure-Object).Count
  Say ('dtx files in the tree after the screens pack: ' + $n)
  foreach ($need in @('INITLOADING8_0.dtx','loginn.dtx','BTNSERVERC.DTX')) {
    $hit = Get-ChildItem (Join-Path 'src' 'Game') -Recurse -Filter $need -ErrorAction SilentlyContinue | Select-Object -First 1
    Say ('pack file ' + $need + ' : ' + [bool]$hit)
  }
  Say 'OK: Unpack the screen textures'
} catch {
  Say 'FAILED: Unpack the screen textures'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== Apply the revo ScreenShop section
try {
  $lay = (Get-ChildItem src -Recurse -Filter 'LAYOUT.TXT' | Select-Object -First 1).FullName
  if (-not (Test-Path 'ScreenShop-revo.txt')) { throw 'ScreenShop-revo.txt missing from the repo' }
  $t = [System.IO.File]::ReadAllText($lay)
  if ($t -notmatch '\[ScreenShop\]') {
    $sec = [System.IO.File]::ReadAllText('ScreenShop-revo.txt')
    $t = $t.TrimEnd() + "`r`n`r`n" + $sec + "`r`n"
    [System.IO.File]::WriteAllText($lay, $t, (New-Object System.Text.UTF8Encoding($false)))
    Say 'ScreenShop section was missing, appended it'
  } else {
    python apply_layout.py $lay ScreenShop ScreenShop-revo.txt 2>&1 | Tee-Object -FilePath $env:GITHUB_STEP_SUMMARY -Append
    if ($LASTEXITCODE -ne 0) { throw ('apply_layout ScreenShop failed rc=' + $LASTEXITCODE) }
    Say 'ScreenShop section replaced'
  }
  $chk = [System.IO.File]::ReadAllText($lay)
  if ($chk -notmatch '\[ScreenShop\]') { throw 'ScreenShop still missing after the step' }
  Say 'OK: Apply the revo ScreenShop section'
} catch {
  Say 'FAILED: Apply the revo ScreenShop section'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== Unpack the shop textures
try {
  if (-not (Test-Path 'shop-assets.zip')) { throw 'shop-assets.zip missing from the repo' }
  $game = Join-Path 'src' 'Game'
  Expand-Archive -Path 'shop-assets.zip' -DestinationPath $game -Force
  $n = (Get-ChildItem $game -Recurse -Filter '*.dtx' | Measure-Object).Count
  Say ('dtx files in the tree after shop: ' + $n)
  if ($n -lt 240) { throw ('too few dtx after shop: ' + $n) }
  Say 'OK: Unpack the shop textures'
} catch {
  Say 'FAILED: Unpack the shop textures'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== Append the revo screen sections
try {
  $lay = (Get-ChildItem src -Recurse -Filter 'LAYOUT.TXT' | Select-Object -First 1).FullName
  if (-not (Test-Path 'screens-revo.txt')) { throw 'screens-revo.txt missing from the repo' }
  $cur = [System.IO.File]::ReadAllText($lay)
  $txt = [System.IO.File]::ReadAllText('screens-revo.txt')
  $blocks = [regex]::Split($txt, '(?m)(?=\[)') | Where-Object { $_.Trim() -ne '' }
  $added = @()
  foreach ($b in $blocks) {
    $m = [regex]::Match($b, '^\[([^\]]+)\]')
    if (-not $m.Success) { continue }
    $name = $m.Groups[1].Value
    if ($cur -match ('\[' + [regex]::Escape($name) + '\]')) { Say ('section already present: ' + $name); continue }
    $cur = $cur.TrimEnd() + "`r`n`r`n" + $b.Trim() + "`r`n"
    $added += $name
  }
  [System.IO.File]::WriteAllText($lay, $cur, (New-Object System.Text.UTF8Encoding($false)))
  Say ('sections appended: ' + ($added -join ', '))
  $chk = [System.IO.File]::ReadAllText($lay)
  foreach ($n in @('ScreenLogin','ScreenClan','ScreenChannel','ScreenResult','ScreenOptions','ScreenInventory','ScreenCharacter')) {
    Say ('layout has [' + $n + '] : ' + $chk.Contains('[' + $n + ']'))
  }
  Say ('layout size now: ' + (Get-Item $lay).Length)
  Say 'OK: Append the revo screen sections'
} catch {
  Say 'FAILED: Append the revo screen sections'
  Say ('error: ' + $_.Exception.Message)
  Say ('line: ' + $_.InvocationInfo.ScriptLineNumber)
  exit 1
}

# ===== Screen coverage report
try {
  $game = Join-Path 'src' 'Game'
  Say '## screen coverage'
  python screen_coverage.py $game screens-revo.txt 2>&1 | Tee-Object -FilePath $env:GITHUB_STEP_SUMMARY -Append
  Say 'OK: Screen coverage report'
} catch {
  Say ('coverage report failed: ' + $_.Exception.Message)
}

# ===== Screen music files
try {
  if (Test-Path 'music2-assets.zip') {
    Expand-Archive -Path 'music2-assets.zip' -DestinationPath (Join-Path 'src' 'Game') -Force
    $f = Join-Path (Join-Path (Join-Path 'src' 'Game') 'SA_INTERFACE2\SND\BG') 'BG_LOBBY.WAV'
    if (-not (Test-Path $f)) { throw 'BG_LOBBY.WAV did not land at SA_INTERFACE2\SND\BG' }
    Say ('music: ' + $f + ' ' + (Get-Item $f).Length)
    Say 'OK: Screen music files'
  } else { Say 'music2-assets.zip not in the repo, skipped' }
} catch {
  Say 'FAILED: Screen music files'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== Apply the cleaned lobby backframe
$ErrorActionPreference = 'Stop'
try {
$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
"## lobby backframe" | Out-File -FilePath $sum -Append -Encoding utf8
"zip present: $(Test-Path 'lobby-norevo.zip')" | Out-File -FilePath $sum -Append -Encoding utf8
Get-ChildItem -Filter 'lobby-norevo.zip' | ForEach-Object { "zip size: $($_.Length)" | Out-File -FilePath $sum -Append -Encoding utf8 }
Get-ChildItem src -Directory | ForEach-Object { "src dir: $($_.Name)" } | Out-File -FilePath $sum -Append -Encoding utf8
$game = Join-Path 'src' 'Game'
"game path: $game exists=$(Test-Path $game)" | Out-File -FilePath $sum -Append -Encoding utf8
try {
  if (-not (Test-Path $game)) { New-Item -ItemType Directory -Force -Path $game | Out-Null }
  Expand-Archive -Path 'lobby-norevo.zip' -DestinationPath $game -Force -ErrorAction Stop
  "expand: ok" | Out-File -FilePath $sum -Append -Encoding utf8
}
catch {
  "expand failed: $($_.Exception.Message)" | Out-File -FilePath $sum -Append -Encoding utf8
}
Get-ChildItem $game -Recurse -Filter 'Backframe3.dtx' -ErrorAction SilentlyContinue | ForEach-Object {
  "found: $($_.FullName) $($_.Length)" | Out-File -FilePath $sum -Append -Encoding utf8
}
Write-Host 'LOBBY_STEP_DONE'
"OK: Apply the cleaned lobby backframe" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Apply the cleaned lobby backframe" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}

# ===== Convert the Record textures to DTX
$ErrorActionPreference = 'Stop'
try {
$sum = $env:GITHUB_STEP_SUMMARY
"python: $((& python -V 2>&1) -join ' ')" | Out-File -FilePath $sum -Append -Encoding utf8
"pwd: $(Get-Location)" | Out-File -FilePath $sum -Append -Encoding utf8
"zip: $(Test-Path 'record-assets.zip')" | Out-File -FilePath $sum -Append -Encoding utf8
$ErrorActionPreference = 'Stop'
python --version
if ($LASTEXITCODE -ne 0) { throw 'python is not on the runner PATH' }
$ErrorActionPreference = 'Continue'
python -m pip install --quiet --disable-pip-version-check pillow
$pipRc = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
Write-Host ("PIP_RC=" + $pipRc)
"PIP_RC=$pipRc" | Out-File -FilePath $sum -Append -Encoding utf8
"PIL: $((& python -c 'import PIL;print(PIL.__version__)' 2>&1) -join ' ')" | Out-File -FilePath $sum -Append -Encoding utf8
if ($pipRc -ne 0) { throw ("pillow install failed rc=" + $pipRc) }
if (-not (Test-Path 'record-assets.zip')) { throw 'record-assets.zip missing from the repo' }
Expand-Archive -Path 'record-assets.zip' -DestinationPath recassets -Force
$png = Get-ChildItem recassets -Recurse -Filter *.png
Write-Host ('PNG_COUNT=' + $png.Count)
$game = Join-Path 'src' 'Game'
if (-not (Test-Path $game)) {
  $sa = Get-ChildItem src -Recurse -Filter ScreenInventory.cpp | Select-Object -First 1
  $game = Split-Path (Split-Path $sa.DirectoryName -Parent) -Parent
}
$outDir = Join-Path $game 'sa_interface\menu\Textures\Record'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
Write-Host ('DTX_OUT=' + $outDir)
$n = 0
foreach ($p in $png) {
  $dst = Join-Path $outDir ($p.BaseName + '.dtx')
  python png2dtx.py $p.FullName $dst
  if ($LASTEXITCODE -ne 0) { throw ("png2dtx failed on " + $p.Name) }
  $n++
}
Write-Host ('DTX_CONVERTED=' + $n)
$made = Get-ChildItem $outDir -Filter *.dtx
Write-Host ('DTX_FILES=' + $made.Count)
if ($made.Count -lt 90) { throw 'too few dtx files' }
Get-ChildItem $outDir -Filter *.dtx | Select-Object -First 5 | ForEach-Object { Write-Host ('  ' + $_.Name + ' ' + $_.Length) }
"OK: Convert the Record textures to DTX" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Convert the Record textures to DTX" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}

# ===== Find the project that compiles ScreenInventory.cpp
$ErrorActionPreference = 'Stop'
try {
$hit = $null
foreach ($p in (Get-ChildItem src -Recurse -Filter *.vcxproj)) {
  $x = [xml](Get-Content $p.FullName)
  foreach ($g in $x.Project.ItemGroup) { foreach ($c in $g.ClCompile) { if ($c.Include -and $c.Include -match 'ScreenInventory\.cpp') { $hit = $p.FullName } } }
}
if (-not $hit) { throw 'no vcxproj compiles ScreenInventory.cpp' }
Write-Host ('PROJECT=' + $hit)
"PROJ=$hit" | Out-File -FilePath $env:GITHUB_ENV -Append -Encoding utf8
"OK: Find the project that compiles ScreenInventory.cpp" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Find the project that compiles ScreenInventory.cpp" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}
Import-GhEnv
Write-Host ('PROJ=' + $env:PROJ + ' DX8_INC=' + $env:DX8_INC + ' DX8_LIB=' + $env:DX8_LIB)

# ===== Add ScreenRecord.cpp to the client shell project
$ErrorActionPreference = 'Stop'
try {
$ErrorActionPreference = 'Stop'
$f = $env:PROJ
if (-not $f) { throw 'PROJ is not set' }
$t = [System.IO.File]::ReadAllText($f)
if ($t -match 'ScreenRecord\.cpp') { Write-Host 'PROJECT_ALREADY_HAS_IT' }
else {
  $m = [regex]::Match($t, '([ \t]*)<ClCompile Include="([^"]*)ScreenInventory\.cpp"\s*/>')
  if (-not $m.Success) { throw 'ScreenInventory ClCompile entry not found' }
  $indent = $m.Groups[1].Value
  $prefix = $m.Groups[2].Value
  $line = $indent + '<ClCompile Include="' + $prefix + 'ScreenRecord.cpp" />'
  $t = $t.Insert($m.Index + $m.Length, "`r`n" + $line)
  [System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
  Write-Host 'PROJECT_UPDATED'
}
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'ScreenRecord\.cpp') { throw 'ScreenRecord.cpp is not in the project' }
"OK: Add ScreenRecord.cpp to the client shell project" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Add ScreenRecord.cpp to the client shell project" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}

# ===== LOGIN: copy the login screen into the client tree
try {
  $inv = Get-ChildItem src -Recurse -Filter ScreenInventory.cpp | Select-Object -First 1
  if (-not $inv) { throw 'ScreenInventory.cpp not found' }
  $sa = $inv.DirectoryName
  foreach ($f in @('ScreenLogin.h','ScreenLogin.cpp')) {
    if (-not (Test-Path $f)) { throw ('missing ' + $f + ' in the repo') }
    Copy-Item $f (Join-Path $sa $f) -Force
    if (-not (Test-Path (Join-Path $sa $f))) { throw ('copy failed for ' + $f) }
  }
  Say ('login screen copied to ' + $sa)
  Say 'OK: LOGIN copy'
} catch {
  Say 'FAILED: LOGIN copy'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== LOGIN: register the screen id
try {
  $p = (Get-ChildItem src -Recurse -Filter ScreenEnum.h | Select-Object -First 1)
  if (-not $p) { throw 'ScreenEnum.h not found' }
  $t = [System.IO.File]::ReadAllText($p.FullName)
  if ($t -notmatch 'ADD_SCREEN\(LOGIN') {
    $anchor = 'ADD_SCREEN(UNASSIGNED,GenericScreen)'
    $i = $t.IndexOf($anchor)
    if ($i -lt 0) { throw 'ScreenEnum anchor missing' }
    $t = $t.Insert($i, "ADD_SCREEN(LOGIN, ScreenLogin)`r`n")
    [System.IO.File]::WriteAllText($p.FullName, $t, (New-Object System.Text.UTF8Encoding($false)))
  }
  $t = [System.IO.File]::ReadAllText($p.FullName)
  if ($t -notmatch 'ADD_SCREEN\(LOGIN, ScreenLogin\)') { throw 'login not in the enum' }
  Say 'OK: LOGIN register id'
} catch {
  Say 'FAILED: LOGIN register id'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== LOGIN: add it to the screen manager
try {
  $p = (Get-ChildItem src -Recurse -Filter SAScreenMgr.cpp | Select-Object -First 1)
  if (-not $p) { throw 'SAScreenMgr.cpp not found' }
  $t = [System.IO.File]::ReadAllText($p.FullName)
  if ($t -notmatch 'ScreenLogin\.h') {
    $anchor = '#include "ScreenShop.h"'
    $i = $t.IndexOf($anchor)
    if ($i -lt 0) { throw 'ScreenShop include missing' }
    $t = $t.Insert($i + $anchor.Length, "`r`n#include `"ScreenLogin.h`"")
  }
  if ($t -notmatch 'SCREEN_ID_LOGIN') {
    $t = [regex]::Replace($t, '(case SCREEN_ID_SHOP\s*:\s*\r?\n\s*pScreen = debug_new\(CScreenShop\);\s*\r?\n\s*break;)', "`$1`r`n`tcase SCREEN_ID_LOGIN :`r`n`t`tpScreen = debug_new(CScreenLogin);`r`n`t`tbreak;", 1)
  }
  [System.IO.File]::WriteAllText($p.FullName, $t, (New-Object System.Text.UTF8Encoding($false)))
  $t = [System.IO.File]::ReadAllText($p.FullName)
  if ($t -notmatch 'SCREEN_ID_LOGIN') { throw 'login case not added' }
  Say 'OK: LOGIN screen manager'
} catch {
  Say 'FAILED: LOGIN screen manager'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== LOGIN: make it the first screen
try {
  $p = (Get-ChildItem src -Recurse -Filter InterfaceMgr.cpp | Select-Object -First 1)
  if (-not $p) { throw 'InterfaceMgr.cpp not found' }
  $t = [System.IO.File]::ReadAllText($p.FullName)
  $pat = '(SCREEN_ID_NONE\)[\s\S]{0,80}?)SwitchToScreen\(SCREEN_ID_MAIN\);'
  if ($t -notmatch $pat) { throw 'UpdateScreenState first-screen block not found' }
  $t2 = [regex]::Replace($t, $pat, '$1SwitchToScreen(SCREEN_ID_LOGIN);', 1)
  [System.IO.File]::WriteAllText($p.FullName, $t2, (New-Object System.Text.UTF8Encoding($false)))
  $chk = [System.IO.File]::ReadAllText($p.FullName)
  if ($chk -notmatch 'SwitchToScreen\(SCREEN_ID_LOGIN\);') { throw 'first screen patch did not apply' }
  Say 'first screen is now SCREEN_ID_LOGIN'
  Say 'OK: LOGIN first screen'
} catch {
  Say 'FAILED: LOGIN first screen'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== LOGIN: add the source to the project
try {
  $f = $env:PROJ
  if (-not $f) { throw 'PROJ is not set' }
  $t = [System.IO.File]::ReadAllText($f)
  if ($t -match 'ScreenLogin\.cpp') { Say 'project already has ScreenLogin.cpp' }
  else {
    $m = [regex]::Match($t, '([ \t]*)<ClCompile Include="([^"]*)ScreenInventory\.cpp"\s*/>')
    if (-not $m.Success) { throw 'ScreenInventory ClCompile entry not found' }
    $line = $m.Groups[1].Value + '<ClCompile Include="' + $m.Groups[2].Value + 'ScreenLogin.cpp" />'
    $t = $t.Insert($m.Index + $m.Length, "`r`n" + $line)
    [System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
  }
  $t = [System.IO.File]::ReadAllText($f)
  if ($t -notmatch 'ScreenLogin\.cpp') { throw 'ScreenLogin.cpp is not in the project' }
  Say 'OK: LOGIN project entry'
} catch {
  Say 'FAILED: LOGIN project entry'
  Say ('error: ' + $_.Exception.Message)
  exit 1
}

# ===== CLAN: Copy the clan screen into the client tree
$ErrorActionPreference = 'Stop'
$inv = Get-ChildItem src -Recurse -Filter ScreenInventory.cpp | Select-Object -First 1
if (-not $inv) { throw 'ScreenInventory.cpp not found in the asset' }
$sa = $inv.DirectoryName
Write-Host ("SA_DIR=" + $sa)
foreach ($pair in @(@('ScreenClan314.h','ScreenClan.h'), @('ScreenClan314.cpp','ScreenClan.cpp'))) {
$src = Join-Path 'clan-src' $pair[0]
if (-not (Test-Path $src)) { throw "missing $src" }
Copy-Item $src (Join-Path $sa $pair[1]) -Force
}
$item = Get-ChildItem src -Recurse -Filter Item.h | Where-Object { $_.FullName -match 'Lib_Packet' } | Select-Object -First 1
if (-not $item) { throw 'Lib_Packet Service Item.h not found' }
Copy-Item 'clan-src\Clan.h' (Join-Path $item.DirectoryName 'Clan.h') -Force
if (-not (Test-Path (Join-Path $item.DirectoryName 'Clan.h'))) { throw 'clan packet header not copied' }
Write-Host 'CLAN_PACKETS_COPIED'
if (-not (Test-Path (Join-Path $sa 'ScreenClan.cpp'))) { throw 'copy failed' }
Write-Host 'CLAN_SCREEN_COPIED'

# ===== CLAN: Register the screen id
$ErrorActionPreference = 'Stop'
$p = (Get-ChildItem src -Recurse -Filter ScreenEnum.h | Select-Object -First 1)
if (-not $p) { throw 'ScreenEnum.h not found' }
$f = $p.FullName
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'ADD_SCREEN\(CLAN') {
$anchor = 'ADD_SCREEN(UNASSIGNED,GenericScreen)'
$i = $t.IndexOf($anchor)
if ($i -lt 0) { throw 'ScreenEnum anchor missing' }
$t = $t.Insert($i, "ADD_SCREEN(CLAN, ScreenClan)`r`n")
[System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
Write-Host 'SCREEN_REGISTERED'
}
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'ADD_SCREEN\(CLAN, ScreenClan\)') { throw 'clan screen not in the enum' }
Select-String -Path $f -Pattern 'ADD_SCREEN\(CLAN','ADD_SCREEN\(UNASSIGNED' | ForEach-Object { Write-Host $_.Line.Trim() }

# ===== CLAN: Add the screen to the screen manager
$ErrorActionPreference = 'Stop'
$p = (Get-ChildItem src -Recurse -Filter SAScreenMgr.cpp | Select-Object -First 1)
if (-not $p) { throw 'SAScreenMgr.cpp not found' }
$f = $p.FullName
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'ScreenClan\.h') {
$anchor = '#include "ScreenShop.h"'
$i = $t.IndexOf($anchor)
if ($i -lt 0) { throw 'ScreenShop include missing' }
$t = $t.Insert($i + $anchor.Length, "`r`n#include `"ScreenClan.h`"")
}
if ($t -notmatch 'SCREEN_ID_CLAN') {
$t = [regex]::Replace($t, '(case SCREEN_ID_SHOP\s*:\s*\r?\n\s*pScreen = debug_new\(CScreenShop\);\s*\r?\n\s*break;)', "`$1`r`n`tcase SCREEN_ID_CLAN :`r`n`t`tpScreen = debug_new(CScreenClan);`r`n`t`tbreak;", 1)
}
[System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'SCREEN_ID_CLAN') { throw 'clan case not added' }
Select-String -Path $f -Pattern 'ScreenClan','SCREEN_ID_CLAN' | ForEach-Object { Write-Host ($_.LineNumber.ToString() + ': ' + $_.Line.Trim()) }

# ===== CLAN: Open the clan screen from the main screen
$ErrorActionPreference = 'Stop'
$p = (Get-ChildItem src -Recurse -Filter ScreenMain.cpp | Select-Object -First 1)
if (-not $p) { throw 'ScreenMain.cpp not found' }
$f = $p.FullName
$t = [System.IO.File]::ReadAllText($f)
$shown = 'm_pBtnClan->Show(LTFALSE);'
if ($t.Contains($shown)) { $t = $t.Replace($shown, 'm_pBtnClan->Show(LTTRUE);') }
$box = 'g_pInterfaceMgr->ShowMessageBox( SA_TEXT_WILL_SERVICE, LTMB_OK, LTNULL, LTNULL );'
if ($t.Contains($box)) { $t = $t.Replace($box, 'g_pInterfaceMgr->SwitchToScreen( SCREEN_ID_CLAN );') }
[System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
$t = [System.IO.File]::ReadAllText($f)
if ($t -match [regex]::Escape($shown)) { throw 'clan button is still hidden' }
if ($t -match [regex]::Escape($box)) { throw 'CMD_CLAN still shows the service box' }
if ($t -notmatch 'SwitchToScreen\( SCREEN_ID_CLAN \)') { throw 'CMD_CLAN does not open the clan screen' }
Select-String -Path $f -Pattern 'm_pBtnClan->Show','SCREEN_ID_CLAN' | ForEach-Object { Write-Host ($_.LineNumber.ToString() + ': ' + $_.Line.Trim()) }

# ===== CLAN: Wire the clan packets into the network layer
$ErrorActionPreference = 'Stop'
$p = (Get-ChildItem src -Recurse -Filter Network.h | Select-Object -First 1)
if (-not $p) { throw 'Network.h not found' }
$f = $p.FullName
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'Service/Clan\.h') {
$a = '#include "../Lib_Packet/Service/Item.h"'
if (-not $t.Contains($a)) { throw 'Item.h include anchor missing' }
$t = $t.Replace($a, $a + "`r`n#include `"../Lib_Packet/Service/Clan.h`"")
}
if ($t -notmatch 'CQ_ClanInfo') {
$a = '__P_I::CN_EnterShop			CS_EnterShop;'
if (-not $t.Contains($a)) { throw 'packet member anchor missing' }
$add = $a + "`r`n`t::Packet::Service::Clan::CQ_Info			CQ_ClanInfo;`r`n`t::Packet::Service::Clan::CQ_MemberList	CQ_ClanMembers;"
$t = $t.Replace($a, $add)
}
if ($t -notmatch 'CS_ClanInfo') {
$a = 'void			CS_EnterShop();'
if (-not $t.Contains($a)) { throw 'method anchor missing' }
$add = $a + "`r`n`tvoid			CS_ClanInfo();`r`n`tvoid			CS_ClanMembers();`r`n`tvoid			SC_ClanResult( CPacket* pPacket );`r`n`tvoid			SC_ClanInfo( CPacket* pPacket );`r`n`tvoid			SC_ClanMembers( CPacket* pPacket );"
$t = $t.Replace($a, $add)
}
[System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
$t = [System.IO.File]::ReadAllText($f)
foreach ($need in @('Service/Clan.h','CQ_ClanInfo','CS_ClanInfo','SC_ClanMembers')) {
if ($t -notmatch [regex]::Escape($need)) { throw "Network.h missing $need" }
}
Write-Host 'NETWORK_H_WIRED'

# ===== CLAN: Wire the clan packets into Network.cpp
$ErrorActionPreference = 'Stop'
$p = (Get-ChildItem src -Recurse -Filter Network.cpp | Select-Object -First 1)
if (-not $p) { throw 'Network.cpp not found' }
$f = $p.FullName
$t = [System.IO.File]::ReadAllText($f)
$N = '::Packet::Service::Clan'

if ($t -notmatch 'SC_ClanInfo') {
$a = 'void CNetwork::SC_ShopItemList( CPacket* pPacket )'
if (-not $t.Contains($a)) { throw 'handler anchor missing' }
$h = @(
  'extern void ClanClientOnInfo( const char * i_pTable );',
  'extern void ClanClientOnMembers( const char * i_pTable );',
  'extern void ClanClientOnResult( unsigned char i_byResult );',
  '',
  'void CNetwork::SC_ClanResult( CPacket* pPacket )',
  '{',
  "	$N::SN_Result* p = static_cast< $N::SN_Result* >( pPacket );",
  '	ClanClientOnResult( p->m_byResult );',
  '}',
  '',
  'void CNetwork::SC_ClanInfo( CPacket* pPacket )',
  '{',
  "	$N::SN_Info* p = static_cast< $N::SN_Info* >( pPacket );",
  '	ClanClientOnInfo( p->m_strTable );',
  '}',
  '',
  'void CNetwork::SC_ClanMembers( CPacket* pPacket )',
  '{',
  "	$N::SN_MemberList* p = static_cast< $N::SN_MemberList* >( pPacket );",
  '	ClanClientOnMembers( p->m_strTable );',
  '}',
  '',
  'void CNetwork::CS_ClanInfo()',
  '{',
  '	SendPacket( &m_Packets.CQ_ClanInfo );',
  '}',
  '',
  'void CNetwork::CS_ClanMembers()',
  '{',
  '	SendPacket( &m_Packets.CQ_ClanMembers );',
  '}',
  '',
  ''
) -join "`r`n"
$t = $t.Replace($a, $h + $a)
}

if ($t -notmatch 'SC_ClanMembers\( pPacket \)') {
$a = '	case __P_I::SN_Shop::s_nCode:'
if (-not $t.Contains($a)) { throw 'switch anchor missing' }
$c = @(
  "	case $N::SN_Result::s_nCode:",
  '		SC_ClanResult( pPacket );',
  '		break;',
  '',
  "	case $N::SN_Info::s_nCode:",
  '		SC_ClanInfo( pPacket );',
  '		break;',
  '',
  "	case $N::SN_MemberList::s_nCode:",
  '		SC_ClanMembers( pPacket );',
  '		break;',
  '',
  ''
) -join "`r`n"
$t = $t.Replace($a, $c + $a)
}

if ($t -notmatch 'CQ_ClanInfo.SetCommand') {
$a = '	m_Packets.CS_EnterShop.SetCommand( m_Packets.CS_EnterShop.s_nCode );'
if (-not $t.Contains($a)) { throw 'packet init anchor missing' }
$i = $a + "`r`n	m_Packets.CQ_ClanInfo.SetCommand( m_Packets.CQ_ClanInfo.s_nCode );`r`n	m_Packets.CQ_ClanInfo.SetLength( sizeof(m_Packets.CQ_ClanInfo) );`r`n	m_Packets.CQ_ClanMembers.SetCommand( m_Packets.CQ_ClanMembers.s_nCode );`r`n	m_Packets.CQ_ClanMembers.SetLength( sizeof(m_Packets.CQ_ClanMembers) );"
$t = $t.Replace($a, $i)
}

[System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
$t = [System.IO.File]::ReadAllText($f)
foreach ($need in @('SC_ClanResult','SC_ClanInfo','SC_ClanMembers','CS_ClanInfo','CQ_ClanInfo.SetCommand')) {
if ($t -notmatch [regex]::Escape($need)) { throw "Network.cpp missing $need" }
}
Write-Host 'NETWORK_CPP_WIRED'

# ===== CLAN: Add ScreenClan.cpp to the project that builds the client shell
$ErrorActionPreference = 'Stop'
$f = $env:PROJ
if (-not $f) { throw 'PROJ is not set' }
$t = [System.IO.File]::ReadAllText($f)
if ($t -match 'ScreenClan\.cpp') { Write-Host 'PROJECT_ALREADY_HAS_IT' }
else {
$m = [regex]::Match($t, '([ \t]*)<ClCompile Include="([^"]*)ScreenInventory\.cpp"\s*/>')
if (-not $m.Success) { throw 'ScreenInventory ClCompile entry not found' }
$indent = $m.Groups[1].Value
$prefix = $m.Groups[2].Value
$line = $indent + '<ClCompile Include="' + $prefix + 'ScreenClan.cpp" />'
$t = $t.Insert($m.Index + $m.Length, "`r`n" + $line)
[System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
Write-Host 'PROJECT_UPDATED'
}
$t = [System.IO.File]::ReadAllText($f)
if ($t -notmatch 'ScreenClan\.cpp') { throw 'ScreenClan.cpp is not in the project' }
Select-String -Path $f -Pattern 'ScreenInventory\.cpp','ScreenClan\.cpp' | ForEach-Object { Write-Host $_.Line.Trim() }

# ===== Lobby and room music from the revo archive
try {
  $main = (Get-ChildItem src -Recurse -Filter 'ScreenMain.cpp' | Select-Object -First 1)
  $room = (Get-ChildItem src -Recurse -Filter 'ScreenRoom.cpp' | Select-Object -First 1)
  if (-not $main) { throw 'ScreenMain.cpp not found' }
  if (-not $room) { throw 'ScreenRoom.cpp not found' }
  $tm = [System.IO.File]::ReadAllText($main.FullName)
  $tr = [System.IO.File]::ReadAllText($room.FullName)
  $old = 'SA_INTERFACE\\SND\\BG\\Screen.wav'
  if ($tm -notmatch [regex]::Escape($old)) { throw 'ScreenMain PlayBGM line not found' }
  if ($tr -notmatch [regex]::Escape($old)) { throw 'ScreenRoom PlayBGM line not found' }
  [System.IO.File]::WriteAllText($main.FullName, $tm.Replace($old, 'SA_INTERFACE2\\SND\\BG\\BG_LOBBY.wav'), (New-Object System.Text.UTF8Encoding($false)))
  [System.IO.File]::WriteAllText($room.FullName, $tr.Replace($old, 'SA_INTERFACE2\\SND\\BG\\BG_GAMEROOM.wav'), (New-Object System.Text.UTF8Encoding($false)))
  Select-String -Path $main.FullName -Pattern 'BG_LOBBY' | ForEach-Object { Say ($_.LineNumber.ToString() + ': ' + $_.Line.Trim()) }
  Select-String -Path $room.FullName -Pattern 'BG_GAMEROOM' | ForEach-Object { Say ($_.LineNumber.ToString() + ': ' + $_.Line.Trim()) }
  Say 'OK: Lobby and room music'
} catch {
  Say 'FAILED: Lobby and room music (not fatal, the build continues)'
  Say ('error: ' + $_.Exception.Message)
}

# ===== Fetch and unpack the DirectX 8.1 SDK
if (Test-Path '.dx8\include') { Write-Host 'DX8_CACHED' } else {
$ErrorActionPreference = 'Stop'
try {
$ErrorActionPreference = 'Stop'
$exe = Join-Path $env:RUNNER_TEMP 'DX81SDK_FULL.exe'
Invoke-WebRequest -Uri $env:DX8_URL -OutFile $exe -MaximumRedirection 5
New-Item -ItemType Directory -Force -Path '.dx8' | Out-Null
& 'C:\Program Files\7-Zip\7z.exe' x $exe '-o.dx8' -y | Select-Object -Last 4 | Write-Host
if ($LASTEXITCODE -ne 0) { throw "7z extract failed: $LASTEXITCODE" }
"OK: Fetch and unpack the DirectX 8.1 SDK" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Fetch and unpack the DirectX 8.1 SDK" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}
}

# ===== Locate the SDK headers and libraries
$ErrorActionPreference = 'Stop'
try {
$inc = Get-ChildItem '.dx8' -Recurse -Directory -Filter 'include' -ErrorAction SilentlyContinue | Select-Object -First 1
$lib = Get-ChildItem '.dx8' -Recurse -Directory -Filter 'lib' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $inc) { throw 'DX8 include folder not found' }
"DX8_INC=$($inc.FullName)" | Out-File -FilePath $env:GITHUB_ENV -Append -Encoding utf8
if ($lib) { "DX8_LIB=$($lib.FullName)" | Out-File -FilePath $env:GITHUB_ENV -Append -Encoding utf8 }
"OK: Locate the SDK headers and libraries" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
} catch {
"FAILED: Locate the SDK headers and libraries" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"error: $($_.Exception.Message)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"where: $($_.InvocationInfo.PositionMessage)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
"line: $($_.InvocationInfo.ScriptLineNumber)" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
exit 1
}
Import-GhEnv
Write-Host ('PROJ=' + $env:PROJ + ' DX8_INC=' + $env:DX8_INC + ' DX8_LIB=' + $env:DX8_LIB)



# ===== SHOP: use the fixed ScreenInventory (debug block removed)
$ErrorActionPreference = 'Stop'
try {
$invS = Get-ChildItem src -Recurse -Filter ScreenInventory.cpp | Select-Object -First 1
if (-not $invS) { throw 'ScreenInventory.cpp not found in the asset' }
if (-not (Test-Path 'shop-src\ScreenInventory.cpp')) { throw 'missing shop-src/ScreenInventory.cpp' }
Copy-Item 'shop-src\ScreenInventory.cpp' $invS.FullName -Force
$tS = [System.IO.File]::ReadAllText($invS.FullName)
foreach ($bad in @('test test test test','AddShopWeapon( n,','AddShopCharTab( nModelId','AddShopCharTab( n, 1, 2','AddWeapon(n, 0)')) {
  if ($tS -match [regex]::Escape($bad)) { throw "debug block still present: $bad" }
}
foreach ($need in @('SN_Shop fills the shop','SN_AddItem fills the inventory','ShowSubWeapon(0)')) {
  if ($tS -notmatch [regex]::Escape($need)) { throw "expected marker missing: $need" }
}
Write-Host ('SHOP_SCREEN=' + $invS.FullName + ' ' + (Get-Item $invS.FullName).Length)
Say ('OK: SHOP ScreenInventory from shop-src ' + (Get-Item $invS.FullName).Length + ' bytes')
} catch {
Say 'FAILED: SHOP ScreenInventory'
Say ('error: ' + $_.Exception.Message)
Say ('line: ' + $_.InvocationInfo.ScriptLineNumber)
exit 1
}

# ===== Build the client shell
if (-not $env:PROJ) { Say 'FAILED: Build the client shell - PROJ not set'; exit 1 }
if ($env:DX8_INC) { $env:INCLUDE = $env:DX8_INC + ';' + $env:INCLUDE }
if ($env:DX8_LIB) { $env:LIB = $env:DX8_LIB + ';' + $env:LIB }
Say ('msbuild project: ' + $env:PROJ)
& msbuild $env:PROJ /p:Configuration=Release /p:Platform=x86 /p:PlatformToolset=v143 /m /v:minimal /nologo 2>&1 | Tee-Object -FilePath build.log
$rc = $LASTEXITCODE
Write-Host ('MSBUILD_RC=' + $rc)
Say '## build errors'
Get-Content build.log | Select-String -Pattern 'error C','error LNK','error MSB','fatal error','Command line error' | ForEach-Object { Say $_.Line }
Say '## build tail'
Get-Content build.log -Tail 30 | ForEach-Object { Say $_ }
Say '## end'
if ($rc -ne 0) { Say ('FAILED: Build the client shell rc=' + $rc); exit 1 }
Say 'OK: Build the client shell'


# ===== Verify
$dll = Get-ChildItem src -Recurse -Filter 'CShell.dll' | Select-Object -First 1
Say '## verify'
$all = @(Get-ChildItem src -Recurse -Filter 'CShell.dll' -ErrorAction SilentlyContinue) + @(Get-ChildItem src -Recurse -Filter 'ClientShellDLL.dll' -ErrorAction SilentlyContinue)
foreach ($d in $all) { Say ('dll candidate: ' + $d.FullName + ' ' + $d.Length) }
if (-not $dll) { Say 'FAILED: CShell.dll not found after the build'; exit 1 }
Say ('dll: ' + $dll.FullName + ' ' + $dll.Length + ' bytes')
$text = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($dll.FullName))
foreach ($needle in @('StepMedal%dRt','StepTitle%dRt','BGTexture_%d','BackFrameTxPos_%d','LTabRecordRt','TBtnRecordRt','AchieveBarRt','TrophyBarRt','TreeScrollRt','CScreenRecord')) {
  Say ('string ' + $needle + ' : ' + $text.Contains($needle))
}
$lay = Get-ChildItem src -Recurse -Filter 'LAYOUT.TXT' | Select-Object -First 1
Say ('layout: ' + $lay.FullName + ' ' + $lay.Length)
$lb = Get-Content $lay.FullName -Raw
foreach ($needle in @('[ScreenRecord]','[ScreenMain]','TBtnRecordRt','LTabRecordRt','BtnLeftRect','TBtnQuestsRt')) { Say ('layout has ' + $needle + ' : ' + $lb.Contains($needle)) }
Say '## data files'
$c = (Get-ChildItem 'src\Game\sa_interface' -Recurse -Filter *.dtx -ErrorAction SilentlyContinue | Measure-Object).Count
Say ('dtx count: ' + $c)
Say '## cloud'
$cf = Get-ChildItem src -Recurse -Filter 'BackFrameCloud.dtx' -ErrorAction SilentlyContinue
foreach ($c in $cf) { Say ('cloud dtx: ' + $c.FullName + ' ' + $c.Length) }
Say '## layout sections'
$lay2 = (Get-ChildItem src -Recurse -Filter 'LAYOUT.TXT' | Select-Object -First 1).FullName
(Get-Content $lay2) | Select-String -Pattern '^\[' | ForEach-Object { Say $_.Line }
Say '## shop'
$lb2 = Get-Content $lay2 -Raw
Say ('layout has [ScreenShop] : ' + $lb2.Contains('[ScreenShop]'))
$shopDtx = (Get-ChildItem 'src\Game' -Recurse -Filter '*.dtx' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -match 'Clan' } | Measure-Object).Count
Say ('clan/shop dtx in tree: ' + $shopDtx)
Say 'OK: Verify'

# ===== Assemble the full client
if (-not (Test-Path 'full-client.flag')) {
  Say 'full client: skipped (no full-client.flag in this commit)'
} else {
try {
  Say '## full client'
  $baseUrl = 'https://github.com/daghta/sudden-attack/releases/download/v1/sudden-attack-client.zip'
  $baseZip = 'client-base.zip'
  if (-not (Test-Path $baseZip)) {
    Say 'downloading the base client...'
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -Uri $baseUrl -OutFile $baseZip -MaximumRedirection 5
  }
  Say ('base zip: ' + (Get-Item $baseZip).Length + ' bytes')
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  if (Test-Path 'client') { Remove-Item 'client' -Recurse -Force }
  [System.IO.Compression.ZipFile]::ExtractToDirectory((Join-Path (Get-Location) $baseZip), (Join-Path (Get-Location) 'client'))
  Say ('extracted files: ' + (Get-ChildItem 'client' -Recurse -File | Measure-Object).Count)
  if (-not (Test-Path 'client\Game')) { throw 'client/Game is missing after extraction' }
  if (-not (Test-Path 'client\SuddenAttack.exe')) { throw 'client/SuddenAttack.exe is missing after extraction' }

  $builtDll = Get-ChildItem 'src\Game\Built' -Recurse -Filter 'CShell.dll' | Select-Object -First 1
  if (-not $builtDll) { throw 'built CShell.dll not found' }
  Say ('built dll: ' + $builtDll.FullName + ' ' + $builtDll.Length)
  Copy-Item $builtDll.FullName 'client\Game\CShell.dll' -Force
  $copied = Get-Item 'client\Game\CShell.dll'
  Say ('client dll: ' + $copied.Length)
  if ($copied.Length -ne $builtDll.Length) { throw 'CShell.dll was not replaced' }

  $lay = (Get-ChildItem src -Recurse -Filter 'LAYOUT.TXT' | Select-Object -First 1).FullName
  Copy-Item $lay 'client\Game\SA_SCRIPTS\LAYOUT.TXT' -Force
  Say ('client layout: ' + (Get-Item 'client\Game\SA_SCRIPTS\LAYOUT.TXT').Length)
  # collapse doubled backslashes inside quoted texture paths (sa_interface\\MENU -> sa_interface\MENU)
  $layPath = 'client\Game\SA_SCRIPTS\LAYOUT.TXT'
  $layLines0 = [System.IO.File]::ReadAllLines($layPath)
  $dblBefore = 0
  for ($i = 0; $i -lt $layLines0.Count; $i++) {
    if ($layLines0[$i] -match '(?i)"[^"]+\.(dtx|tga)"') {
      if ($layLines0[$i].Contains('\\')) { $dblBefore++ }
      $layLines0[$i] = $layLines0[$i] -replace '\\\\+', '\'
    }
  }
  [System.IO.File]::WriteAllLines($layPath, $layLines0, (New-Object System.Text.UTF8Encoding($false)))
  $dblAfter = 0
  foreach ($l in [System.IO.File]::ReadAllLines($layPath)) { if ($l -match '(?i)"[^"]+\.(dtx|tga)"' -and $l.Contains('\\')) { $dblAfter++ } }
  Say ('layout lines with a doubled backslash: before=' + $dblBefore + ' after=' + $dblAfter)

  $srcGame = Join-Path 'src' 'Game'
  $dstGame = Join-Path 'client' 'Game'
  # copy every SA_INTERFACE* tree, not just SA_INTERFACE (the packs also ship SA_INTERFACE2 and SA_INTERFACE_CHN)
  $ifaceDirs = Get-ChildItem $srcGame -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'SA_INTERFACE*' }
  if (-not $ifaceDirs) { throw 'no SA_INTERFACE* directory in src/Game' }
  foreach ($d in $ifaceDirs) {
    & robocopy $d.FullName (Join-Path $dstGame $d.Name) /E /NFL /NDL /NJH /NJS /NP /R:1 /W:1 | Out-Null
    $rcIface = $LASTEXITCODE
    Say ('robocopy ' + $d.Name + ' rc=' + $rcIface)
    if ($rcIface -ge 8) { throw ('robocopy failed for ' + $d.Name + ' rc=' + $rcIface) }
  }
  & robocopy (Join-Path $srcGame 'SA_SCRIPTS') (Join-Path $dstGame 'SA_SCRIPTS') /E /NFL /NDL /NJH /NJS /NP /R:1 /W:1 | Out-Null
  Say ('robocopy scripts rc=' + $LASTEXITCODE)

  Say '## full client checks'
  foreach ($need in @('Game\CShell.dll','Game\SA_SCRIPTS\LAYOUT.TXT','Game\SA_INTERFACE\MENU\TEXTURES\COMMON\BackFrameCloud.dtx','Game\SA_INTERFACE\SND\BG\BG_LOBBY.WAV')) {
    Say ('present ' + $need + ' : ' + (Test-Path (Join-Path 'client' $need)))
  }
  $rec = (Get-ChildItem 'client\Game' -Recurse -Filter 'TBtnRecordN.dtx' -ErrorAction SilentlyContinue)
  foreach ($f in $rec) { Say ('record dtx: ' + $f.FullName) }
  $cloud = Get-ChildItem 'client\Game' -Recurse -Filter 'BackFrameCloud.dtx' -ErrorAction SilentlyContinue
  foreach ($f in $cloud) { Say ('cloud dtx: ' + $f.FullName + ' ' + $f.Length) }
  $dtxCount = (Get-ChildItem 'client\Game' -Recurse -Filter '*.dtx' | Measure-Object).Count
  Say ('client dtx total: ' + $dtxCount)
  Say ('client file total: ' + (Get-ChildItem 'client' -Recurse -File | Measure-Object).Count)
  Say '## name fallback for missing textures'
  $fbIndex = @{}
  Get-ChildItem 'client\Game' -Recurse -File | ForEach-Object {
    $n = $_.Name.ToLower()
    if (-not $fbIndex.ContainsKey($n)) { $fbIndex[$n] = New-Object System.Collections.ArrayList }
    [void]$fbIndex[$n].Add($_.FullName)
  }
  $fbDone = 0
  $fbNone = 0
  foreach ($ln in [System.IO.File]::ReadAllLines($layPath)) {
    foreach ($m in [regex]::Matches($ln, '"([^"]+\.(?:dtx|tga))"', 'IgnoreCase')) {
      $raw = $m.Groups[1].Value
      $n = (($raw -replace '/', '\') -replace '\\\\+', '\').TrimStart('\')
      $dest = Join-Path 'client\Game' $n
      if (Test-Path $dest) { continue }
      $b = (Split-Path $n -Leaf).ToLower()
      if (-not $fbIndex.ContainsKey($b)) { $fbNone++; continue }
      $src = $fbIndex[$b] | Select-Object -First 1
      $dir = Split-Path $dest -Parent
      if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
      Copy-Item $src $dest -Force
      $fbDone++
      Say ('fallback ' + $n + '  <-  ' + $src)
    }
  }
  Say ('fallback copies: ' + $fbDone + ' ; references with no file of that name anywhere: ' + $fbNone)

  Say '## static layout check'
  $gi = @{}
  Get-ChildItem 'client\Game' -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring((Resolve-Path 'client\Game').Path.Length + 1)
    $gi[$rel.ToLower()] = $rel
  }
  $names = @{}
  foreach ($k in $gi.Keys) { $names[(Split-Path $k -Leaf)] = $true }
  $layLines = [System.IO.File]::ReadAllLines($layPath)
  $secName = $null
  $secRefs = [ordered]@{}
  $dblLeft = 0
  foreach ($ln in $layLines) {
    $t = $ln.Trim()
    if ($t.StartsWith('[') -and $t.EndsWith(']')) { $secName = $t.Substring(1, $t.Length - 2); if (-not $secRefs.Contains($secName)) { $secRefs[$secName] = New-Object System.Collections.ArrayList }; continue }
    if (-not $secName) { continue }
    foreach ($m in [regex]::Matches($ln, '"([^"]+\.(?:dtx|tga))"', 'IgnoreCase')) {
      $raw = $m.Groups[1].Value
      if ($raw.Contains('\\\\')) { $dblLeft++ }
      $n = ($raw -replace '/', '\') -replace '\\\\+', '\'
      $n = $n.TrimStart('\')
      [void]$secRefs[$secName].Add($n)
    }
  }
  Say '```'
  Say ('{0,-18} {1,5} {2,5} {3,7}' -f 'section', 'uniq', 'ok', 'missing')
  $grandMiss = 0
  $absentAll = New-Object System.Collections.ArrayList
  $focus = @('ScreenMain', 'ScreenRecord', 'ScreenClan', 'ScreenShop', 'ScreenLogin')
  $focusMissing = @{}
  foreach ($k in $secRefs.Keys) {
    $arr = $secRefs[$k]
    if ($arr.Count -eq 0) { continue }
    $seen = @{}
    $ok = 0
    $miss = New-Object System.Collections.ArrayList
    foreach ($p in $arr) {
      $low = $p.ToLower()
      if ($seen.ContainsKey($low)) { continue }
      $seen[$low] = $true
      if ($gi.ContainsKey($low)) { $ok++ } else { [void]$miss.Add($p) }
    }
    $grandMiss += $miss.Count
    Say ('{0,-18} {1,5} {2,5} {3,7}' -f $k, $seen.Count, $ok, $miss.Count)
    if ($focus -contains $k) { $focusMissing[$k] = $miss }
    foreach ($p in $miss) {
      $b = (Split-Path $p -Leaf).ToLower()
      if (-not $names.ContainsKey($b)) { [void]$absentAll.Add($p) }
    }
  }
  Say ('TOTAL missing: ' + $grandMiss)
  Say '```'
  Say ('layout refs still carrying a doubled backslash: ' + $dblLeft)
  Say '### missing textures per focus section (first 10)'
  foreach ($k in $focus) {
    if (-not $focusMissing.ContainsKey($k)) { continue }
    Say ('**' + $k + '** - ' + $focusMissing[$k].Count + ' missing')
    $focusMissing[$k] | Select-Object -First 10 | ForEach-Object { Say ('  - ' + $_) }
  }
  Say ('### absent from the client by filename: ' + $absentAll.Count)
  $absentAll | Select-Object -First 200 | ForEach-Object { Say ('  - ' + $_) }

  Say 'BIGHEAD BUILD: the delivered client-full-1.zip is NOT produced or touched by this build'
  $sevenZip = 'C:\Program Files\7-Zip\7z.exe'
  if (-not (Test-Path $sevenZip)) { throw '7-Zip not found on the runner' }

  # ---- vampire (client side) first: it owns Network.*, PlayerMgr.cpp and its own
  #      InterfaceMgr hooks, so it lands before the bighead patch.
  Say '## vampire: apply the client patch'
  if (-not (Test-Path 'vampire-v9.zip')) { throw 'vampire-v9.zip is missing from the repo root' }
  if (Test-Path 'vp') { Remove-Item 'vp' -Recurse -Force }
  Expand-Archive -Path 'vampire-v9.zip' -DestinationPath 'vp' -Force
  $vpShared = 'src\Game\ClientShellDLL\clientshellshared'
  foreach ($f in @('Vampire.cpp','Vampire.h')) {
    if (-not (Test-Path (Join-Path 'vp\vampire-src' $f))) { throw ('vampire: missing vp\vampire-src\' + $f) }
    Copy-Item (Join-Path 'vp\vampire-src' $f) (Join-Path $vpShared $f) -Force
    Say ('vampire: copied ' + $f + ' ' + (Get-Item (Join-Path $vpShared $f)).Length + ' bytes')
  }
  & git apply --check -p1 --directory=src 'vp\vampire-client.patch' 2>&1 | ForEach-Object { Say $_ }
  if ($LASTEXITCODE -ne 0) { throw 'vampire-client.patch does not apply' }
  & git apply -p1 --directory=src 'vp\vampire-client.patch' 2>&1 | ForEach-Object { Say $_ }
  if ($LASTEXITCODE -ne 0) { throw 'vampire-client.patch failed to apply' }
  $vi = [System.IO.File]::ReadAllText('src\Game\ClientShellDLL\clientshellshared\InterfaceMgr.cpp')
  if ($vi -notmatch 'IsExorcismWeapon') { throw 'vampire: InterfaceMgr.cpp has no IsExorcismWeapon call' }
  if ($vi -notmatch 'CVampireState::Get\(\)->OnKill') { throw 'vampire: InterfaceMgr.cpp has no OnKill hook' }
  $vn = [System.IO.File]::ReadAllText('src\Game\ClientShellDLL\clientshellshared\Network.cpp')
  if ($vn -notmatch 'CS_Stake') { throw 'vampire: Network.cpp has no CS_Stake' }
  $vv = [System.IO.File]::ReadAllText('src\Game\ClientShellDLL\clientshellshared\ClientShellShared.vcxproj')
  if ($vv -notmatch 'Vampire\.cpp') { throw 'vampire: Vampire.cpp is not in ClientShellShared.vcxproj' }
  Say 'vampire: the module, the packets and the InterfaceMgr hooks are all in place'

  # ---- apply the bighead patch (final package: 2 files patched, 2 new files)
  Say '## bighead: apply the patch'
  $patch = Join-Path (Get-Location) 'bighead3.patch'
  if (-not (Test-Path $patch)) { throw 'bighead: bighead3.patch is not in the repo root' }
  Push-Location 'src'
  & git apply -p1 --verbose $patch 2>&1 | ForEach-Object { Say $_ }
  $rcPatch = $LASTEXITCODE
  Pop-Location
  Say ('bighead git apply rc=' + $rcPatch)
  if ($rcPatch -ne 0) { throw ('bighead: git apply failed rc=' + $rcPatch + ' - the patch does not match this tree') }

  $sharedDir = Join-Path 'src' 'Game\ClientShellDLL\clientshellshared'
  if (-not (Test-Path $sharedDir)) { throw 'bighead: clientshellshared folder not found' }
  # the project compiles the screen sources from the sa folder, so the new .cpp has to sit next to them
  $recSrc = Get-ChildItem 'src' -Recurse -Filter 'ScreenRecord.cpp' | Select-Object -First 1
  if (-not $recSrc) { throw 'bighead: ScreenRecord.cpp not found, cannot place BigHead.cpp' }
  $bhDir = $recSrc.DirectoryName
  Say ('bighead project dir: ' + $bhDir)
  foreach ($pair in @(@('bighead3-BigHead.h', 'BigHead.h'), @('bighead3-BigHead.cpp', 'BigHead.cpp'))) {
    $srcFile = Join-Path (Get-Location) $pair[0]
    if (-not (Test-Path $srcFile)) { throw ('bighead: missing ' + $pair[0]) }
    Copy-Item $srcFile (Join-Path $bhDir $pair[1]) -Force
    Say ('copied ' + $pair[0] + ' -> ' + (Join-Path $bhDir $pair[1]) + ' (' + (Get-Item (Join-Path $bhDir $pair[1])).Length + ' bytes)')
  }
  # InterfaceMgr.cpp and ClientWeapon.cpp include "BigHead.h" from the shared folder
  Copy-Item (Join-Path (Get-Location) 'bighead3-BigHead.h') (Join-Path $sharedDir 'BigHead.h') -Force
  Say ('copied BigHead.h -> ' + (Join-Path $sharedDir 'BigHead.h'))
  if (-not (Test-Path (Join-Path $sharedDir 'BigHead.h'))) { throw 'bighead: BigHead.h missing from the shared folder' }

  $imTxt = [System.IO.File]::ReadAllText((Join-Path $sharedDir 'InterfaceMgr.cpp'))
  if ($imTxt -notmatch 'CBigHeadState::Get\(\)->OnKill') { throw 'bighead: InterfaceMgr.cpp has no OnKill hook' }
  $cwTxt = [System.IO.File]::ReadAllText((Join-Path $sharedDir 'ClientWeapon.cpp'))
  if ($cwTxt -notmatch 'GetScaleForObject') { throw 'bighead: ClientWeapon.cpp does not scale the head sphere' }
  $bhH = [System.IO.File]::ReadAllText((Join-Path $bhDir 'BigHead.h'))
  if ($bhH -notmatch 'AddNodeControlFn|NodeControl') { Say 'WARNING: BigHead.h does not mention the node control path' }
  Say 'bighead: OnKill hook, head sphere scaling and the node control file are all in place'

  # ---- the bighead HUD (level bar): replaces BigHead.* and registers HUDBigHead
  Say '## bighead HUD: apply'
  if (-not (Test-Path 'bighead-hud.zip')) { throw 'bighead-hud.zip missing from the repo root' }
  if (Test-Path 'bhud') { Remove-Item 'bhud' -Recurse -Force }
  Expand-Archive -Path 'bighead-hud.zip' -DestinationPath 'bhud' -Force
  Push-Location 'src'
  & (Join-Path (Get-Location) '..\bhud\apply-bighead-hud.ps1') *>&1 | ForEach-Object { Say $_ }
  $rcHud = $LASTEXITCODE
  Pop-Location
  Say ('bighead HUD apply rc=' + $rcHud)
  $hudH = 'src\Game\ClientShellDLL\sa\HUDBigHead.h'
  $hudC = 'src\Game\ClientShellDLL\sa\HUDBigHead.cpp'
  if (-not (Test-Path $hudH) -or -not (Test-Path $hudC)) { throw 'the HUD sources are not in the sa folder' }
  $hudProj = [System.IO.File]::ReadAllText($env:PROJ)
  if ($hudProj -notmatch 'HUDBigHead\.cpp') { throw 'ClientShellDLL.vcxproj does not list HUDBigHead.cpp' }
  $hudMgr = [System.IO.File]::ReadAllText('src\Game\ClientShellDLL\sa\SAHUDMgr.h')
  if ($hudMgr -notmatch 'HUDBigHead') { throw 'SAHUDMgr.h has no HUDBigHead member' }
  Say 'bighead HUD: sources, project entry and SAHUDMgr registration are all in place'

  # ---- the sa copy of BigHead.* must be the HUD one too
  # HUDBigHead.cpp sits in sa and includes "BigHead.h", so the compiler reads
  # sa\BigHead.h first.  The first package's copy stayed there without Tick and
  # the build stopped at HUDBigHead.cpp(141): error C2039 'Tick'.
  foreach ($bhName in @('BigHead.h', 'BigHead.cpp')) {
    $from = Join-Path (Get-Location) ('bhud\client\' + $bhName)
    if (-not (Test-Path $from)) { throw ('bighead HUD: missing ' + $from) }
    $to = Join-Path 'src\Game\ClientShellDLL\sa' $bhName
    Copy-Item $from $to -Force
    Say ('sa copy: ' + $bhName + ' <- bhud client ' + (Get-Item $from).Length + ' bytes')
  }
  $saH = [System.IO.File]::ReadAllText('src\Game\ClientShellDLL\sa\BigHead.h')
  if ($saH -notmatch 'void\s+Tick') { throw 'bighead HUD: sa\BigHead.h still has no Tick' }
  $shH = [System.IO.File]::ReadAllText('src\Game\ClientShellDLL\clientshellshared\BigHead.h')
  if ($shH -notmatch 'void\s+Tick') { throw 'bighead HUD: clientshellshared\BigHead.h has no Tick' }
  if ($saH -notmatch 'OnKill' -or $saH -notmatch 'GetScaleForObject') { throw 'bighead HUD: sa\BigHead.h lost the OnKill or GetScaleForObject hook' }
  Say 'bighead HUD: both BigHead.h copies carry Tick, OnKill and GetScaleForObject'

  # our project already builds the screens, so add BigHead to it instead of replacing it
  $f = $env:PROJ
  if (-not $f) { throw 'bighead: PROJ is not set' }
  $t = [System.IO.File]::ReadAllText($f)
  # HUDBigHead.cpp also contains the text "BigHead.cpp", so a plain -match found
  # it and the real BigHead.cpp entry was never added.  Match only an entry whose
  # file name is exactly BigHead.cpp.
  if ($t -match '[^A-Za-z]BigHead\.cpp') {
    Say 'bighead: project already lists BigHead.cpp'
    $m0 = [regex]::Match($t, '[^\r\n]*[^A-Za-z]BigHead\.cpp[^\r\n]*')
    Say ('bighead: BigHead entry is ' + $m0.Value.Trim())
  }
  else {
    $m = [regex]::Match($t, '([ \t]*)<ClCompile Include="([^"]*)ScreenRecord\.cpp"\s*/>')
    if (-not $m.Success) { throw 'bighead: ScreenRecord ClCompile entry not found in the project' }
    Say ('bighead: ScreenRecord project entry is ' + $m.Value.Trim())
    $line = $m.Groups[1].Value + '<ClCompile Include="' + $m.Groups[2].Value + 'BigHead.cpp" />'
    $t = $t.Insert($m.Index + $m.Length, "`r`n" + $line)
    [System.IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
    Say 'bighead: BigHead.cpp added to the project'
  }
  if (-not ([System.IO.File]::ReadAllText($f) -match '[^A-Za-z]BigHead\.cpp')) { throw 'bighead: BigHead.cpp is not in the project' }
  $m1 = [regex]::Match([System.IO.File]::ReadAllText($f), '[^\r\n]*[^A-Za-z]BigHead\.cpp[^\r\n]*')
  Say ('bighead: final BigHead entry is ' + $m1.Value.Trim())

  # ---- rebuild
  Say '## bighead: rebuild (Release)'
  $dllBefore = $null
  $prev = Get-ChildItem 'src\Game\Built' -Recurse -Filter 'CShell.dll' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($prev) { $dllBefore = $prev.Length; Say ('CShell.dll before this build: ' + $dllBefore + ' bytes  ' + $prev.FullName) } else { Say 'CShell.dll before this build: not found' }
  & msbuild $env:PROJ /p:Configuration=Release /p:Platform=x86 /p:PlatformToolset=v143 /m /v:normal /nologo 2>&1 | Tee-Object -FilePath build-bighead.log | Out-Null
  $rcBh = $LASTEXITCODE
  $bhLog = Get-Content 'build-bighead.log'
  $bhErr = $bhLog | Select-String -Pattern 'error C|error LNK|error MSB' | Select-Object -First 40
  $bhWarn = $bhLog | Select-String -Pattern 'warning C|warning LNK' | Select-Object -First 40
  Say ('bighead msbuild rc=' + $rcBh)
  $dllNow = Get-ChildItem 'src\Game\Built' -Recurse -Filter 'CShell.dll' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($dllNow) {
    Say ('CShell.dll after this build: ' + $dllNow.Length + ' bytes')
    if ($dllBefore) { Say ('CShell.dll delta: ' + ($dllNow.Length - $dllBefore) + ' bytes') }
  } else { Say 'CShell.dll after this build: not found' }
  Get-ChildItem 'src\Game\Built' -Recurse -Filter 'CShell.dll' -ErrorAction SilentlyContinue | ForEach-Object { Say ('DLL ' + $_.FullName + ' ' + $_.Length + ' ' + $_.LastWriteTime) }
  Say ('bighead error lines: ' + $bhErr.Count + ' ; warning lines: ' + $bhWarn.Count)
  foreach ($l in $bhErr) { Say ('ERR ' + $l.Line) }
  foreach ($l in $bhWarn) { Say ('WARN ' + $l.Line) }
  $bhSum = $bhLog | Select-String -Pattern 'Warning\(s\)|Error\(s\)|Build succeeded|Build FAILED' | Select-Object -Last 6
  foreach ($l in $bhSum) { Say ('SUM ' + $l.Line) }
  if ($rcBh -ne 0) { throw ('bighead: build failed rc=' + $rcBh) }

  $bhDll = Get-ChildItem 'src\Game\Built' -Recurse -Filter 'CShell.dll' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $bhDll) { throw 'bighead: rebuilt dll not found' }
  Say ('bighead dll: ' + $bhDll.Length + ' bytes ' + $bhDll.LastWriteTime)

  # ---- package
  if (Test-Path 'client-bighead') { Remove-Item 'client-bighead' -Recurse -Force }
  Copy-Item 'client' 'client-bighead' -Recurse -Force
  Copy-Item $bhDll.FullName 'client-bighead\Game\CShell.dll' -Force
  if ((Get-Item 'client-bighead\Game\CShell.dll').Length -ne $bhDll.Length) { throw 'bighead: dll was not replaced' }

  # ---- the HUD art has to be in the package too
  # The client folder is assembled before this block runs, so the art that
  # apply-bighead-hud.ps1 copied into src\ is not in it yet.
  $artPairs = @(
    @{ From = 'bhud\assets\SA_INTERFACE\HUD\BIGHEAD';  To = 'client-bighead\Game\SA_INTERFACE\HUD\BIGHEAD' },
    @{ From = 'bhud\assets\SA_INTERFACE2\SND\BIGHEAD'; To = 'client-bighead\Game\SA_INTERFACE2\SND\BIGHEAD' }
  )
  foreach ($ap in $artPairs) {
    if (-not (Test-Path $ap.From)) { throw ('bighead art missing in the package: ' + $ap.From) }
    if (-not (Test-Path $ap.To)) { New-Item -ItemType Directory -Path $ap.To -Force | Out-Null }
    Copy-Item (Join-Path $ap.From '*') $ap.To -Recurse -Force
  }
  $artList = @(
    'client-bighead\Game\SA_INTERFACE\HUD\BIGHEAD\BACK.DTX',
    'client-bighead\Game\SA_INTERFACE\HUD\BIGHEAD\TARG.DTX',
    'client-bighead\Game\SA_INTERFACE\HUD\BIGHEAD\BOX.DTX',
    'client-bighead\Game\SA_INTERFACE2\SND\BIGHEAD\KINGHEAD.WAV',
    'client-bighead\Game\SA_INTERFACE2\SND\BIGHEAD\KINGHEADSTART.WAV',
    'client-bighead\Game\SA_INTERFACE2\SND\BIGHEAD\KINGHEADFRIEND.WAV'
  )
  foreach ($a in $artList) {
    if (-not (Test-Path $a)) { throw ('bighead: art is not in the package: ' + $a) }
    Say ('art ' + $a + ' ' + (Get-Item $a).Length + ' bytes')
  }
  Say 'bighead: the HUD art is in the package'

  # ---- the client needs the same weapon table as the server: 29 weapons
  Say '## weapons table: the three vampire weapons into the client'
  & git apply -p1 --directory=client-bighead 'vp\vampire-weapons.patch' 2>&1 | ForEach-Object { Say $_ }
  if ($LASTEXITCODE -ne 0) { throw 'vampire-weapons.patch does not apply to the client WEAPONS.TXT' }
  $wtPath = 'client-bighead\Game\SA_SCRIPTS\WEAPONS.TXT'
  $wt = [System.IO.File]::ReadAllText($wtPath)
  $wc = ([regex]::Matches($wt, '(?mi)^\[Weapon\d+\]')).Count
  $ac = ([regex]::Matches($wt, '(?mi)^\[Ammo\d+\]')).Count
  Say ('weapons table: ' + $wc + ' weapon sections, ' + $ac + ' ammo sections, ' + (Get-Item $wtPath).Length + ' bytes')
  # 26 numbered weapon sections (Weapon0..Weapon25; the 21st is written
  # [weapon21] in lower case and the bute manager matches case-insensitively)
  # plus the three vampire ones = 29.  The ammo table is 26 + 3.
  if ($wc -ne 29) { throw ('weapons table: expected 29 numbered weapon sections, found ' + $wc) }
  if ($ac -ne 29) { throw ('weapons table: expected 29 ammo sections, found ' + $ac) }
  foreach ($n in @('PILE','VAMPIREKNIFE','SILVER_PILE')) {
    if ($wt -notmatch ('Name\s*=\s*"' + $n + '"')) { throw ('weapons table: ' + $n + ' is not in the file') }
  }
  Say 'weapons table: the three vampire weapons are in the client'

  # ---- the vampire module reads SA_SCRIPTS\VAMPIRE.TXT; without it it runs on
  #      the compiled defaults and the exorcism weapon list is empty
  Say '## vampire config: SA_SCRIPTS\VAMPIRE.TXT into the client'
  $vtText = @'
[VAMPIRE]
HUMAN_HP            = 100
HOST_HP             = 5000
VAMPIRE_HP          = 2000
HOST_SEC            = 10
CONVERT_SEC         = 2
CONVERT_FROM        = 0
ROUND_SEC           = 120
RESPAWN_SEC         = 10
RESPAWN_RANDOM      = 1
HOST_PICK           = 0
HOST_COUNT_MIN      = 1
HOST_COUNT_MAX      = 2
HOST_TWO_FROM       = 9
NO_RETURN_ON_LYCAN  = 1
WIN_ON_ALL_CONVERTED = 1
WIN_ON_TIME_UP      = 1
WIN_ON_ALL_VAMPIRES_DEAD = 1
ROOM_KEY            = "vampire"
MODEL_NAME          = "MultiPlayer_7"
EXORCISM_WEAPON_NAME = "PILE,VAMPIREKNIFE,SILVER_PILE"
VAMPIRE_SPEED_PCT   = 100
VAMPIRE_JUMP_PCT    = 100
'@
  $vtPath = 'client-bighead\Game\SA_SCRIPTS\VAMPIRE.TXT'
  $vtDir = Split-Path $vtPath -Parent
  if (-not (Test-Path $vtDir)) { New-Item -ItemType Directory -Path $vtDir -Force | Out-Null }
  [System.IO.File]::WriteAllText((Join-Path (Get-Location) $vtPath), $vtText, (New-Object System.Text.UTF8Encoding($false)))
  if (-not (Test-Path $vtPath)) { throw 'vampire config: VAMPIRE.TXT was not written' }
  $vtRead = [System.IO.File]::ReadAllText($vtPath)
  if ($vtRead -notmatch '\[VAMPIRE\]') { throw 'vampire config: no [VAMPIRE] section' }
  foreach ($k in @('HUMAN_HP','HOST_HP','VAMPIRE_HP','HOST_SEC','CONVERT_SEC','CONVERT_FROM','ROUND_SEC','RESPAWN_SEC','RESPAWN_RANDOM','HOST_PICK','HOST_COUNT_MIN','HOST_COUNT_MAX','HOST_TWO_FROM','NO_RETURN_ON_LYCAN','WIN_ON_ALL_CONVERTED','WIN_ON_TIME_UP','WIN_ON_ALL_VAMPIRES_DEAD','ROOM_KEY','MODEL_NAME','EXORCISM_WEAPON_NAME','VAMPIRE_SPEED_PCT','VAMPIRE_JUMP_PCT')) {
    if ($vtRead -notmatch ('(?m)^' + $k + '\s*=')) { throw ('vampire config: ' + $k + ' is missing') }
  }
  Say ('vampire config: ' + $vtPath + ' ' + (Get-Item $vtPath).Length + ' bytes, 22 keys in [VAMPIRE]')
  $bhZip = 'bighead-vampire-shop-client.zip'
  if (Test-Path $bhZip) { Remove-Item $bhZip -Force }
  Push-Location 'client-bighead'
  & $sevenZip a -tzip -mx1 ('..\' + $bhZip) '*.*' '-r' '-bso0' '-bsp0'
  $rcBhZip = $LASTEXITCODE
  Pop-Location
  if ($rcBhZip -ne 0) { throw ('bighead: 7z failed rc=' + $rcBhZip) }
  if (-not (Test-Path $bhZip)) { throw 'bighead-vampire-shop-client.zip was not created' }
  Say ('bighead-vampire-shop-client.zip: ' + (Get-Item $bhZip).Length + ' bytes')

  # ---- publish on its own tag
  try {
    $env:GH_TOKEN = $env:GITHUB_TOKEN
    & gh release view bighead-vampire-shop-v1 --repo $env:GITHUB_REPOSITORY 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
      & gh release create bighead-vampire-shop-v1 --repo $env:GITHUB_REPOSITORY --title 'Big head HUD + vampire + shop - one client' --notes 'One client with both: the bighead mode (BigHead.cpp), the level bar HUD (HUDBigHead) with its art, and the vampire client module (Vampire.cpp, the stake packets, the exorcism check and the role hooks), the clan screens, and the shop screen driven by the server (SN_Shop / SN_AddItem: the client adds nothing for free). The client WEAPONS.TXT carries all 29 weapons, the three vampire ones included. The Big_*.ltb / Fat_*.ltb and the vampire weapon models are not in the client yet, so a missing model falls back to the normal one.' 2>&1 | ForEach-Object { Say $_ }
    }
    & gh release upload bighead-vampire-shop-v1 $bhZip --repo $env:GITHUB_REPOSITORY --clobber 2>&1 | ForEach-Object { Say $_ }
    Say ('bighead upload rc=' + $LASTEXITCODE)
    $bhUrl = 'https://github.com/' + $env:GITHUB_REPOSITORY + '/releases/download/bighead-vampire-shop-v1/' + $bhZip
    try {
      $r = Invoke-WebRequest -Uri $bhUrl -Method Head -MaximumRedirection 5 -UseBasicParsing
      Say ('bighead download HEAD: ' + $r.StatusCode + ' length=' + $r.Headers['Content-Length'])
    } catch { Say ('bighead download HEAD failed: ' + $_.Exception.Message) }
    Say ('bighead url: ' + $bhUrl)
  } catch { Say ('bighead publish failed: ' + $_.Exception.Message) }

  Say 'OK: Assemble the full client'
} catch {
  Say 'FAILED: Assemble the full client'
  Say ('error: ' + $_.Exception.Message)
  Say ('line: ' + $_.InvocationInfo.ScriptLineNumber)
  exit 1
}
}
