$ErrorActionPreference = 'Stop'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## client: the login screen with the two fields and CQ_LoginEx'

$sa = 'src\Game\ClientShellDLL\sa'
Copy-Item 'cf\ScreenLogin.h'   (Join-Path $sa 'ScreenLogin.h')   -Force
Copy-Item 'cf\ScreenLogin.cpp' (Join-Path $sa 'ScreenLogin.cpp') -Force
Copy-Item 'cf\LoginExClient.h' (Join-Path $sa 'LoginExClient.h') -Force
Say 'OK: the three screen files copied'

$lp = Get-ChildItem src -Recurse -Filter 'Login.h' -File | Where-Object { $_.FullName -like '*Lib_Packet*Login.h' } | Select-Object -First 1
if (-not $lp) { Say 'STOP: Lib_Packet\Login.h not found'; exit 1 }
Say ('Login.h: ' + $lp.FullName)
$t = [System.IO.File]::ReadAllText($lp.FullName)
if ($t -notmatch 'CQ_LoginEx') {
  $struct = @(
    'struct CQ_LoginEx : public CPacket',
    '{',
    '	enum { s_nCode = 110 };',
    '	enum { s_nAccount = 120, s_nDigest = 32 };',
    '	void Set( const char * i_szAccount, const unsigned char * i_pDigest )',
    '	{',
    '		int i;',
    '		for( i = 0; i < s_nAccount; i++ ) { m_strAccount[ i ] = i_szAccount[ i ]; if( m_strAccount[ i ] == 0 ) break; }',
    '		m_strAccount[ s_nAccount - 1 ] = 0;',
    '		for( i = 0; i < s_nDigest; i++ ) { m_byDigest[ i ] = i_pDigest[ i ]; }',
    '		this->SetLength( sizeof( CQ_LoginEx ) );',
    '	}',
    '	const char * GetAccount() const { return m_strAccount; }',
    '	const unsigned char * GetDigest() const { return m_byDigest; }',
    'private:',
    '	char m_strAccount[ s_nAccount ];',
    '	unsigned char m_byDigest[ s_nDigest ];',
    '};',
    ''
  ) -join "`r`n"
  $anchor = 'struct CQ_Login : public CPacket'
  if ($t -notmatch [regex]::Escape($anchor)) { Say 'STOP: the CQ_Login anchor is not in Login.h'; exit 1 }
  $t = $t.Replace($anchor, $struct + $anchor)
  [System.IO.File]::WriteAllText($lp.FullName, $t)
  Say 'OK: Login.h has CQ_LoginEx'
} else { Say 'OK: Login.h already had CQ_LoginEx' }

$nh = Get-ChildItem src -Recurse -Filter 'Network.h' -File | Select-Object -First 1
if (-not $nh) { Say 'STOP: Network.h not found'; exit 1 }
Say ('Network.h: ' + $nh.FullName)
$t = [System.IO.File]::ReadAllText($nh.FullName)
if ($t -notmatch 'CS_LoginEx\(') {
  $anchor = 'void CS_LoginNetmarble();'
  if ($t -notmatch [regex]::Escape($anchor)) { Say 'STOP: the CS_LoginNetmarble anchor is not in Network.h'; exit 1 }
  $t = $t.Replace($anchor, $anchor + "`r`n	void CS_LoginEx( const char * i_szAccount, const unsigned char * i_pDigest );")
  Say 'OK: Network.h declares CS_LoginEx'
} else { Say 'OK: Network.h already declared it' }
if ($t -notmatch 'CS_LoginEx CS_LoginEx;') {
  $anchor2 = '__P_L::CQ_LoginNetmarble CS_LoginNetmarble;'
  if ($t -match [regex]::Escape($anchor2)) {
    $t = $t.Replace($anchor2, $anchor2 + "`r`n	__P_L::CQ_LoginEx CS_LoginEx;")
    Say 'OK: Network.h has the packet member'
  } else { Say 'WARN: the packet struct anchor is not in Network.h' }
}
[System.IO.File]::WriteAllText($nh.FullName, $t)

$nc = Get-ChildItem src -Recurse -Filter 'Network.cpp' -File | Select-Object -First 1
if (-not $nc) { Say 'STOP: Network.cpp not found'; exit 1 }
Say ('Network.cpp: ' + $nc.FullName)
$t = [System.IO.File]::ReadAllText($nc.FullName)
if ($t -notmatch 'CNetwork::CS_LoginEx') {
  $fn = @(
    'void CNetwork::CS_LoginEx( const char * i_szAccount, const unsigned char * i_pDigest )',
    '{',
    '	m_Packets.CS_LoginEx.SetCommand( __P_L::CQ_LoginEx::s_nCode );',
    '	m_Packets.CS_LoginEx.Set( i_szAccount, i_pDigest );',
    '	SendPacket( &m_Packets.CS_LoginEx );',
    '	g_pLTClient->CPrint( "LoginEx sent" );',
    '}',
    ''
  ) -join "`r`n"
  $anchor = 'void CNetwork::CS_LoginNetmarble()'
  if ($t -notmatch [regex]::Escape($anchor)) { Say 'STOP: the CNetwork::CS_LoginNetmarble anchor is not in Network.cpp'; exit 1 }
  $t = $t.Replace($anchor, $fn + $anchor)
  [System.IO.File]::WriteAllText($nc.FullName, $t)
  Say 'OK: Network.cpp sends CQ_LoginEx'
} else { Say 'OK: Network.cpp already sent it' }

$found = $false
foreach ($f in (Get-ChildItem src -Recurse -Filter 'LAYOUT*.TXT' -File)) {
  $lines = Get-Content $f.FullName
  $hit = ($lines | Select-String -Pattern '^\s*\[ScreenLogin\]' | Select-Object -First 1)
  if (-not $hit) { continue }
  $found = $true
  Say ('LAYOUT ' + $f.FullName + ' section at line ' + $hit.LineNumber)
  $s0 = $hit.LineNumber
  for ($k = $s0 - 1; $k -lt [Math]::Min($s0 + 20, $lines.Count); $k++) { Say ('   ' + $lines[$k]) }
  if (-not (($lines -join "`n").Contains('EdtIDRect'))) {
    $all = New-Object System.Collections.Generic.List[string]
    foreach ($l in $lines) { $all.Add($l) }
    $all.Insert($s0, 'EdtIDRect = 290 205 200 20')
    $all.Insert($s0 + 1, 'EdtPwRect = 290 235 200 20')
    Set-Content -Path $f.FullName -Value $all -Encoding UTF8
    Say 'OK: EdtIDRect and EdtPwRect added'
  } else { Say 'OK: the two rects were already there' }
}
if (-not $found) { Say 'WARN: no LAYOUT.TXT with a [ScreenLogin] section in the tree' }
Say 'DONE: the login patch'
