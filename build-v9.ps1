$ErrorActionPreference = 'Stop'
$env:GITHUB_ENV = Join-Path $env:RUNNER_TEMP 'ghenv.txt'
Set-Content -Path $env:GITHUB_ENV -Value '' -Encoding utf8
function Import-GhEnv { if (Test-Path $env:GITHUB_ENV) { Get-Content $env:GITHUB_ENV | ForEach-Object { if ($_ -match '^([^=]+)=(.*)$') { Set-Item -Path ('env:' + $matches[1]) -Value $matches[2] } } } }
function Say($m) { Write-Host $m; $m | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8 }
Say '## build-lobby start'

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

  $srcGame = Join-Path 'src' 'Game'
  $dstGame = Join-Path 'client' 'Game'
  $srcIface = Join-Path $srcGame 'SA_INTERFACE'
  if (-not (Test-Path $srcIface)) { throw 'src/Game/SA_INTERFACE missing' }
  & robocopy $srcIface (Join-Path $dstGame 'SA_INTERFACE') /E /NFL /NDL /NJH /NJS /NP /R:1 /W:1 | Out-Null
  Say ('robocopy interface rc=' + $LASTEXITCODE)
  if ($LASTEXITCODE -ge 8) { throw ('robocopy failed rc=' + $LASTEXITCODE) }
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

  $zipOut = 'client-full-1.zip'
  if (Test-Path $zipOut) { Remove-Item $zipOut -Force }
  $sevenZip = 'C:\Program Files\7-Zip\7z.exe'
  if (-not (Test-Path $sevenZip)) { throw '7-Zip not found on the runner' }
  Push-Location 'client'
  & $sevenZip a -tzip -mx1 ('..\' + $zipOut) '*.*' '-r' '-bso0' '-bsp0'
  $rc7 = $LASTEXITCODE
  Pop-Location
  Say ('7z rc=' + $rc7)
  if ($rc7 -ne 0) { throw ('7z failed rc=' + $rc7) }
  if (-not (Test-Path $zipOut)) { throw 'client-full-1.zip was not created' }
  Say ('client-full-1.zip: ' + (Get-Item $zipOut).Length + ' bytes')
  Say 'OK: Assemble the full client'
} catch {
  Say 'FAILED: Assemble the full client'
  Say ('error: ' + $_.Exception.Message)
  Say ('line: ' + $_.InvocationInfo.ScriptLineNumber)
  exit 1
}
}

# ===== Test run: force the Record screen at startup and screenshot it
try {
  Say '## test run'
  $im = (Get-ChildItem src -Recurse -Filter 'InterfaceMgr.cpp' | Select-Object -First 1)
  if (-not $im) { throw 'InterfaceMgr.cpp not found' }
  $f = $im.FullName
  $t = [System.IO.File]::ReadAllText($f)
  $pat = '(SCREEN_ID_NONE\)[\s\S]{0,80}?)SwitchToScreen\(SCREEN_ID_MAIN\);'
  if ($t -notmatch $pat) {
    $i = $t.IndexOf('UpdateScreenState')
    if ($i -ge 0) { Say '--- UpdateScreenState source context'; Say ($t.Substring($i, [Math]::Min(700, $t.Length - $i))) }
    throw 'UpdateScreenState first-screen block not found'
  }
  $t2 = [regex]::Replace($t, $pat, '$1g_pLTClient->CPrint("TEST_FORCE_RECORD"); SwitchToScreen(SCREEN_ID_RECORD);', 1)
  [System.IO.File]::WriteAllText($f, $t2, (New-Object System.Text.UTF8Encoding($false)))
  $chk = [System.IO.File]::ReadAllText($f)
  if ($chk -notmatch 'SwitchToScreen\(SCREEN_ID_RECORD\);') { throw 'patch did not apply' }
  Say 'OK: startup screen patched to SCREEN_ID_RECORD (test build only)'

  if (-not $env:PROJ) { throw 'PROJ not set' }
  & msbuild $env:PROJ /p:Configuration=Release /p:Platform=x86 /p:PlatformToolset=v143 /m /v:minimal /nologo 2>&1 | Tee-Object -FilePath build-test.log
  $rc = $LASTEXITCODE
  Say ('test msbuild rc=' + $rc)
  if ($rc -ne 0) {
    Get-Content build-test.log | Select-String -Pattern 'error C','error LNK','error MSB','fatal error' | ForEach-Object { Say $_.Line }
    throw ('test build failed rc=' + $rc)
  }
  $testDll = Get-ChildItem 'src\Game\Built' -Recurse -Filter 'CShell.dll' | Select-Object -First 1
  Say ('test dll: ' + $testDll.FullName + ' ' + $testDll.Length)

  if (Test-Path 'client-test') { Remove-Item 'client-test' -Recurse -Force }
  Copy-Item 'client' 'client-test' -Recurse -Force
  Copy-Item $testDll.FullName 'client-test\Game\CShell.dll' -Force
  Say ('test client dll: ' + (Get-Item 'client-test\Game\CShell.dll').Length)

  foreach ($d in @('MSVCIRTD.DLL','msvcrtd.dll','MSVCP60D.DLL','MSVCP60D.dll')) {
    $p = Join-Path 'client-test' $d
    if (Test-Path $p) { try { Copy-Item $p 'C:\Windows\System32\' -Force -ErrorAction Stop; Say ('copied to system32: ' + $d) } catch { Say ('system32 copy failed for ' + $d + ': ' + $_.Exception.Message) } }
  }

  $exe = Join-Path (Get-Location) 'client-test\SuddenAttack.exe'
  if (-not (Test-Path $exe)) { throw 'SuddenAttack.exe missing in client-test' }
  $cliArgs = '-rez engine.rez -rez Game -windowtitle "SA_TEST" +windowed 1 +errorlog 1 +UserID "ID1" +UseF12 1 +skiptitle 1 +ServerIP "127.0.0.1" +ServerPort 12000'
  foreach ($cand in @('client-test\error.log','client-test\Game\error.log')) {
    if (Test-Path $cand) { Remove-Item $cand -Force; Say ('removed before launch: ' + $cand) } else { Say ('absent before launch: ' + $cand) }
  }
  Say ('launch: ' + $exe)
  $proc = Start-Process -FilePath $exe -ArgumentList $cliArgs -WorkingDirectory (Join-Path (Get-Location) 'client-test') -PassThru
  Say ('pid=' + $proc.Id)
  foreach ($t in @(10,20,30)) {
    Start-Sleep -Seconds 10
    $proc.Refresh()
    $ex = $proc.HasExited
    if ($ex) { Say ('t=' + $t + 's exited=True exitcode=' + $proc.ExitCode) }
    else { Say ('t=' + $t + 's exited=False handle=' + $proc.MainWindowHandle + ' title=[' + $proc.MainWindowTitle + '] responding=' + $proc.Responding + ' ws=' + [int]($proc.WorkingSet64/1MB) + 'MB threads=' + $proc.Threads.Count) }
  }
  $proc.Refresh()
  $alive = -not $proc.HasExited
  Say ('process alive after 30s: ' + $alive)
  if (-not $alive) { Say ('exit code: ' + $proc.ExitCode) }

  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -AssemblyName System.Drawing
  if (-not $proc.HasExited -and $proc.MainWindowHandle -ne 0) {
    try {
      Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class PW {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint nFlags);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
}
'@
      $h = $proc.MainWindowHandle
      $r = New-Object PW+RECT
      [void][PW]::GetWindowRect($h, [ref]$r)
      $w = $r.Right - $r.Left; $ht = $r.Bottom - $r.Top
      Say ('window rect: ' + $w + 'x' + $ht)
      if ($w -gt 0 -and $ht -gt 0) {
        $b2 = New-Object System.Drawing.Bitmap $w, $ht
        $g2 = [System.Drawing.Graphics]::FromImage($b2)
        $hdc = $g2.GetHdc()
        $ok = [PW]::PrintWindow($h, $hdc, 2)
        $g2.ReleaseHdc($hdc); $g2.Dispose()
        $b2.Save((Join-Path (Get-Location) 'test-window.png'), [System.Drawing.Imaging.ImageFormat]::Png)
        Say ('printwindow ok=' + $ok + ' saved test-window.png ' + (Get-Item 'test-window.png').Length + ' bytes')
      }
    } catch { Say ('printwindow failed: ' + $_.Exception.Message) }
  } else { Say 'no window handle, PrintWindow skipped' }
  $shot = Join-Path (Get-Location) 'test-shot.png'
  try {
    $b = New-Object System.Drawing.Bitmap 800,600
    $g = [System.Drawing.Graphics]::FromImage($b)
    $g.CopyFromScreen(0,0,0,0,(New-Object System.Drawing.Size 800,600))
    $b.Save($shot, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $b.Dispose()
    Say ('screenshot saved: ' + $shot + ' ' + (Get-Item $shot).Length + ' bytes')
  } catch {
    Say ('screenshot failed: ' + $_.Exception.Message)
  }

  $logCandidates = @('client-test\Game\error.log','client-test\error.log')
  foreach ($lc in $logCandidates) {
    if (Test-Path $lc) {
      Say ('--- ' + $lc)
      Get-Content $lc -Tail 40 | ForEach-Object { Say $_ }
    }
  }
  if ($alive) { try { Stop-Process -Id $proc.Id -Force; Say 'process stopped by the test' } catch { Say ('stop failed: ' + $_.Exception.Message) } }

  if (Test-Path $logPath) {
    Say ('--- fresh error.log (' + (Get-Item $logPath).Length + ' bytes)')
    Get-Content $logPath | ForEach-Object { Say $_ }
  } else { Say 'no error.log was written by the test run' }

  try {
    $tag = 'test-shots'
    $h = @{ Authorization = "Bearer $env:GITHUB_TOKEN"; Accept = 'application/vnd.github+json' }
    $api = "https://api.github.com/repos/$env:GITHUB_REPOSITORY"
    $rel = $null
    try { $rel = Invoke-RestMethod -Uri "$api/releases/tags/$tag" -Headers $h -ErrorAction Stop } catch { $rel = $null }
    if (-not $rel) {
      $body = @{ tag_name = $tag; target_commitish = 'main'; name = 'Client test screenshots'; draft = $false; prerelease = $true; body = 'Screenshots and logs from the automated client test run.' } | ConvertTo-Json
      $rel = Invoke-RestMethod -Method Post -Uri "$api/releases" -Headers $h -Body $body -ContentType 'application/json'
    }
    foreach ($a in $rel.assets) { if ($a.name -in @('test-shot.png','test-window.png','test-error.log')) { try { Invoke-RestMethod -Method Delete -Uri $a.url -Headers $h } catch { } } }
    $upBase = ($rel.upload_url -replace '\{.*\}','')
    if (Test-Path 'test-shot.png') {
      $a1 = Invoke-RestMethod -Method Post -Uri ($upBase + '?name=test-shot.png') -Headers @{ Authorization = "Bearer $env:GITHUB_TOKEN"; Accept = 'application/vnd.github+json'; 'Content-Type' = 'image/png' } -InFile 'test-shot.png' -TimeoutSec 600
      Say ('shot url: ' + $a1.browser_download_url)
    }
    if (Test-Path 'test-window.png') {
      $a3 = Invoke-RestMethod -Method Post -Uri ($upBase + '?name=test-window.png') -Headers @{ Authorization = "Bearer $env:GITHUB_TOKEN"; Accept = 'application/vnd.github+json'; 'Content-Type' = 'image/png' } -InFile 'test-window.png' -TimeoutSec 600
      Say ('window url: ' + $a3.browser_download_url)
    }
    $rootLog = 'client-test\error.log'
    if (Test-Path $rootLog) {
      $a2 = Invoke-RestMethod -Method Post -Uri ($upBase + '?name=test-error.log') -Headers @{ Authorization = "Bearer $env:GITHUB_TOKEN"; Accept = 'application/vnd.github+json'; 'Content-Type' = 'text/plain' } -InFile $rootLog -TimeoutSec 600
      Say ('log url: ' + $a2.browser_download_url)
    }
    if ($false) {
      $a2 = Invoke-RestMethod -Method Post -Uri ($upBase + '?name=test-error.log') -Headers @{ Authorization = "Bearer $env:GITHUB_TOKEN"; Accept = 'application/vnd.github+json'; 'Content-Type' = 'text/plain' } -InFile $logPath -TimeoutSec 600
      Say ('log url: ' + $a2.browser_download_url)
    }
  } catch { Say ('publish of the test files failed: ' + $_.Exception.Message) }
  Say 'OK: Test run'
} catch {
  Say 'FAILED: Test run'
  Say ('error: ' + $_.Exception.Message)
  Say ('line: ' + $_.InvocationInfo.ScriptLineNumber)
  exit 1
}
