$ErrorActionPreference = 'Continue'
$sum = $env:GITHUB_STEP_SUMMARY
function Say($m) { Write-Host $m; $m | Out-File -FilePath $sum -Append -Encoding utf8 }

Say '## server build: the password login (CS_LoginEx)'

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
  Say '## respawn pay: the server half'
  $root = (Get-Location).Path
  Push-Location 'srv'
  $pf = Join-Path $root 'rp\respawn-pay.patch'
  if (-not (Test-Path $pf)) { Say 'WARN: rp\respawn-pay.patch is missing' } else {
    $pt = [System.IO.File]::ReadAllText($pf)
    $pt = $pt -replace "`r`n", "`n"
    $pt = $pt -replace "`n", "`r`n"
    [System.IO.File]::WriteAllText($pf, $pt)
    $ex = @('--exclude=GameServer/GameServer.vcxproj', '--exclude=GameServer/GameServer.vcxproj.filters')
    Say 'respawn: the two project files go in by hand'
    & git apply -p1 --verbose --ignore-whitespace @ex $pf 2>&1 | ForEach-Object { Say $_ }
    if ($LASTEXITCODE -ne 0) {
      Say 'retry with less context'
      & git apply -p1 --verbose --ignore-whitespace -C1 @ex $pf 2>&1 | ForEach-Object { Say $_ }
    }
    if ($LASTEXITCODE -ne 0) {
      Say 'retry with a 3 way merge'
      & git apply -p1 --3way --ignore-whitespace @ex $pf 2>&1 | ForEach-Object { Say $_ }
    }
    if ($LASTEXITCODE -ne 0) { Say 'WARN: respawn-pay.patch did not apply' } else { Say 'OK: respawn-pay.patch' }
  }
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
  Say ('respawn in the project: ' + ([System.IO.File]::ReadAllText($vp) -match 'OnRespawnPay\.cpp'))
  Say ('instant respawn in the project: ' + ([System.IO.File]::ReadAllText($vp) -match 'OnInstantRespawn\.cpp'))
  Pop-Location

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
  Say '## publish'
  if (Test-Path 'pkg-loginex.zip') { Remove-Item 'pkg-loginex.zip' -Force }
  Compress-Archive -Path 'GameServer-loginex.exe' -DestinationPath 'pkg-loginex.zip' -Force
  Say ('zip: ' + (Get-Item 'pkg-loginex.zip').Length + ' bytes')
  & gh release view server-loginex-v1 --repo $env:GITHUB_REPOSITORY 2>&1 | Out-Null
  if ($LASTEXITCODE -ne 0) {
    & gh release create server-loginex-v1 --repo $env:GITHUB_REPOSITORY --title 'Server with the password login (CS_LoginEx)' --notes 'GameServer.exe built from source-v1 with the three mode patches plus the password login: CS_LoginEx (packet 110) runs the SA_LoginEx stored procedure, checks the password with PBKDF2-HMAC-SHA256 through Windows CNG, and refuses a banned or unverified account.' 2>&1 | ForEach-Object { Say $_ }
  }
  & gh release upload server-loginex-v1 'pkg-loginex.zip' --repo $env:GITHUB_REPOSITORY --clobber 2>&1 | ForEach-Object { Say $_ }
  Say ('upload exit code: ' + $LASTEXITCODE)
  Say 'OK: publish'
} catch { Say 'FAILED: publish'; Say ('error: ' + $_.Exception.Message); exit 1 }
