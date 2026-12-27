<#
  dump-106.ps1 - read the client transcript and print the 106 (SN_MyProperty) the
  server sent, field by field at the offsets the SAREVO client parses.

  A 106 is over 256 bytes, so the server sends it as cmd-3 fragments. This joins
  the fragment bodies back into the packet and then reads each field at its
  absolute offset, which is the only way to see whether a field really landed
  where the client looks for it.

  The layout is the client's, not the server's: grade 0x1C, nick 0x1D, clan 0x46,
  emblems 0x60..0x73, exp 0x78, money 0x80, cash 0x88, kill 0x90, death 0x94,
  win 0xA0, lose 0xA4, draw 0xA8, dwords 0xBC/0xC0/0xF8, a delimited skill-name
  string at 0xFC, age 0x128, real 0x129, server name 0x12B (64 bytes). The frame
  ends at 0x12B + 64 = 363 bytes.
#>
param(
  [Parameter(Mandatory = $true)][string] $TranscriptPath,
  [int] $MaxHex = 96
)

$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Note($m) { Write-Host $m; if ($sum) { $m | Out-File -FilePath $sum -Append -Encoding utf8 } }

if (-not (Test-Path $TranscriptPath)) { Note ('no transcript at ' + $TranscriptPath); exit 1 }

function HexToBytes([string] $h) {
  $clean = ($h -replace '[^0-9a-fA-F]', '')
  if ($clean.Length -lt 2) { return ,@() }
  $out = New-Object byte[] ($clean.Length / 2)
  for ($i = 0; $i -lt $out.Length; $i++) { $out[$i] = [Convert]::ToByte($clean.Substring($i * 2, 2), 16) }
  return ,$out
}

$lines = Get-Content $TranscriptPath
$buffer = New-Object System.Collections.Generic.List[byte]
$script:fragments = @()
$found = $null

for ($i = 0; $i -lt $lines.Count; $i++) {
  $l = [string]$lines[$i]
  if ($l -notmatch '^\s*hex:\s*([0-9a-fA-F ]+)\s*$') { continue }
  $hex = $Matches[1]
  $prev = ''
  for ($j = $i - 1; $j -ge 0 -and $j -ge ($i - 3); $j--) {
    if ([string]$lines[$j] -match '^(in|out)\b') { $prev = [string]$lines[$j]; break }
  }
  if ($prev -notmatch '^in\b') { continue }

  $b = HexToBytes $hex
  if ($b.Length -lt 6) { continue }
  $cmd = [BitConverter]::ToUInt16($b, 2)
  $len = [BitConverter]::ToUInt16($b, 0)

  if ($cmd -eq 3) {
    # CPacketAssemble: 4-byte packet header, then a 2-byte type (1 = More,
    # 2 = End) and a 2-byte body size, then that many bytes of the payload
    if ($b.Length -lt 8) { continue }
    $type = [BitConverter]::ToUInt16($b, 4)
    $size = [BitConverter]::ToUInt16($b, 6)
    if ($size -gt ($b.Length - 8)) { $size = $b.Length - 8 }
    for ($k = 0; $k -lt $size; $k++) { $buffer.Add($b[8 + $k]) }
    $script:fragments += ('type=' + $type + ' size=' + $size)
    if ($type -eq 2) { $found = $buffer.ToArray(); break }
    continue
  }
  if ($cmd -eq 106) {
    $body = New-Object byte[] $len
    [Array]::Copy($b, 0, $body, 0, [Math]::Min($len, $b.Length))
    $found = $body
    break
  }
}

if (-not $found) {
  Note '--- 106 field dump: no 106 found in the transcript ---'
  exit 1
}

$p = $found
function U8([int] $o) { return [int]$p[$o] }
function I32([int] $o) { return [BitConverter]::ToInt32($p, $o) }
function I64([int] $o) { return [BitConverter]::ToInt64($p, $o) }
function Str([int] $o, [int] $n) {
  $end = $o
  while ($end -lt ($o + $n) -and $end -lt $p.Length -and $p[$end] -ne 0) { $end++ }
  if ($end -le $o) { return '' }
  return [System.Text.Encoding]::ASCII.GetString($p, $o, $end - $o)
}
function Row([string] $name, [int] $off, [int] $size, [string] $value) {
  Note ('  ' + $name.PadRight(14) + ('0x' + $off.ToString('x3')).PadRight(8) + ([string]$size).PadRight(6) + $value)
}

$head = [Math]::Min($MaxHex, $p.Length)
Note ('  fragments: ' + ($script:fragments -join ', '))
Note ('--- 106 field dump (' + $p.Length + ' bytes, cmd=' + [BitConverter]::ToUInt16($p, 2) + ', declared len=' + [BitConverter]::ToUInt16($p, 0) + ') ---')
Note ('  hex: ' + ((($p[0..($head - 1)]) | ForEach-Object { $_.ToString('x2') }) -join ' '))
Note '  field         offset  size  value'

Row 'red model'   0x04  4   ([string](I32 0x04))
Row 'red head'    0x08  4   ([string](I32 0x08))
Row 'red body'    0x0C  4   ([string](I32 0x0C))
Row 'blue model'  0x10  4   ([string](I32 0x10))
Row 'blue head'   0x14  4   ([string](I32 0x14))
Row 'blue body'   0x18  4   ([string](I32 0x18))
Row 'grade'       0x1C  1   ([string](U8 0x1C))
Row 'nick'        0x1D  41  ('"' + (Str 0x1D 41) + '"')
Row 'clan'        0x46  26  ('"' + (Str 0x46 26) + '"')
for ($e = 0; $e -lt 5; $e++) { $o = 0x60 + $e * 4; Row ('emblem' + ($e + 1)) $o 4 ([string](I32 $o)) }
Row 'exp'         0x78  8   ([string](I64 0x78))
Row 'money'       0x80  8   ([string](I64 0x80))
Row 'cash'        0x88  8   ([string](I64 0x88))
Row 'kill'        0x90  4   ([string](I32 0x90))
Row 'death'       0x94  4   ([string](I32 0x94))
Row 'win'         0xA0  4   ([string](I32 0xA0))
Row 'lose'        0xA4  4   ([string](I32 0xA4))
Row 'draw'        0xA8  4   ([string](I32 0xA8))
Row 'dword BC'    0xBC  4   ('0x' + (I32 0xBC).ToString('x8'))
Row 'dword C0'    0xC0  4   ('0x' + (I32 0xC0).ToString('x8'))
Row 'dword F8'    0xF8  4   ('0x' + (I32 0xF8).ToString('x8'))
Row 'age'         0x128 1   ([string](U8 0x128))
Row 'real'        0x129 1   ([string](U8 0x129))
Row 'skill string' 0xFC 44  ('"' + (Str 0xFC 44) + '"')
Row 'server name' 0x12B 64  ('"' + (Str 0x12B 64) + '"')

$set = @()
for ($k = 0; $k -lt $p.Length; $k++) { if ($p[$k] -ne 0) { $set += ('0x' + $k.ToString('x3')) } }
Note ('  non-zero bytes: ' + $set.Count + ' of ' + $p.Length)
if ($set.Count -le 80) { Note ('  at: ' + ($set -join ' ')) }
exit 0
