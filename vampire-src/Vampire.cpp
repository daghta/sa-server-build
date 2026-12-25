#include "StdAfx.h"

#include "./Vampire.h"
#include "./CharacterFX.h"
#include "./GameClientShell.h"
#include "./SFXMgr.h"
#include "./GameDocument.h"
#include "./MissionMgr.h"
#include "./InterfaceMgr.h"
#include "./PlayerInfoMgr.h"

#include "ModelButeMgr.h"
#include "ButeMgr.h"

// ---------------------------------------------------------------------------
// vampire - client side.
//
// The room is a vampire room when its name says so, the same switch bighead
// uses and the same one the server reads.  When the server grows a real room
// option, IsActive() is the one function that changes.
// ---------------------------------------------------------------------------

CVampireState *
CVampireState::Get()
{
	static CVampireState s_State;
	return &s_State;
}

CVampireState::CVampireState()
{
	m_bHostPicked		= false;
	m_fHostAt			= 0.0f;
	m_nRound			= -1;
	m_bRoundKnown		= false;
	m_bConfigRead		= false;
	m_nVampireModel		= -1;

	m_nHostSec			= 10;
	m_nConvertSec		= 2;
	strcpy( m_strRoomKey, "vampire" );
	strcpy( m_strModelName, "MultiPlayer_7" );

	Reset();
}

void
CVampireState::ReadConfig()
{
	if( m_bConfigRead )
	{
		return;
	}
	m_bConfigRead		= true;

	CButeMgr bute;
	bute.Init();
	if( bute.Parse( CString( "SA_SCRIPTS\\VAMPIRE.TXT" ) ) )
	{
		m_nHostSec		= bute.GetInt( "VAMPIRE", "HOST_SEC",		m_nHostSec );
		m_nConvertSec	= bute.GetInt( "VAMPIRE", "CONVERT_SEC",	m_nConvertSec );

		const char * pRoomKey = bute.GetString( "VAMPIRE", "ROOM_KEY", m_strRoomKey );
		if( pRoomKey != LTNULL && pRoomKey[ 0 ] != 0 )
		{
			strncpy( m_strRoomKey, pRoomKey, sizeof( m_strRoomKey ) - 1 );
			m_strRoomKey[ sizeof( m_strRoomKey ) - 1 ] = 0;
		}

		const char * pModelName = bute.GetString( "VAMPIRE", "MODEL_NAME", m_strModelName );
		if( pModelName != LTNULL && pModelName[ 0 ] != 0 )
		{
			strncpy( m_strModelName, pModelName, sizeof( m_strModelName ) - 1 );
			m_strModelName[ sizeof( m_strModelName ) - 1 ] = 0;
		}
	}
	bute.Term();

	if( m_nHostSec < 0 )		m_nHostSec		= 0;
	if( m_nConvertSec < 0 )		m_nConvertSec	= 0;
}

float
CVampireState::Now() const
{
	return g_pLTClient->GetTime();
}

bool
CVampireState::IsActive()
{
	ReadConfig();

	const char * pName = g_GameDoc.GetChannelName();
	if( pName == LTNULL || pName[ 0 ] == 0 )
	{
		return false;
	}

	// the room name carries the keyword, case insensitive
	const int nKeyLen	= (int)strlen( m_strRoomKey );
	if( nKeyLen <= 0 )
	{
		return false;
	}

	for( const char * p = pName; *p != 0; ++ p )
	{
		int i			= 0;
		while( i < nKeyLen && p[ i ] != 0 &&
				tolower( (unsigned char)p[ i ] ) == tolower( (unsigned char)m_strRoomKey[ i ] ) )
		{
			++ i;
		}
		if( i == nKeyLen )
		{
			return true;
		}
	}
	return false;
}

void
CVampireState::Reset()
{
	for( int i = 0; i < MAX_PLAYERS; ++ i )
	{
		m_nRole[ i ]		= HUNTER;
		m_fConvertAt[ i ]	= 0.0f;
	}
	m_bHostPicked			= false;
	m_fHostAt				= Now() + (float)m_nHostSec;
}

int
CVampireState::GetRole( int nPlayer ) const
{
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return HUNTER;
	}
	return m_nRole[ nPlayer ];
}

int
CVampireState::FindVampireModel()
{
	if( m_nVampireModel < 0 )
	{
		ModelId eModel		= g_pModelButeMgr->GetModelId( m_strModelName );
		if( eModel != eModelIdInvalid )
		{
			m_nVampireModel	= (int)eModel;
		}
	}
	return m_nVampireModel;
}

void
CVampireState::TrackRound()
{
	const int nRound		= (int)g_pMissionMgr->GetCurrentRound();
	if( m_bRoundKnown == false || nRound != m_nRound )
	{
		m_nRound			= nRound;
		m_bRoundKnown		= true;

		// a new round starts everyone as a hunter again, so every model goes
		// back to the one the player picked
		Reset();
		ApplyAllLooks();
	}
}

void
CVampireState::PickHost()
{
	CPlayerInfoMgr * pInfo	= g_pInterfaceMgr->GetPlayerInfoMgr();
	if( pInfo == LTNULL )
	{
		return;
	}

	// the host is the player with the lowest server index who is in the game,
	// the same rule the server uses
	T_PLAYER_INFOptr pFound	= LTNULL;
	const uint32 nCount		= pInfo->GetNumPlayers();
	for( uint32 i = 0; i < nCount; ++ i )
	{
		T_PLAYER_INFOptr p	= pInfo->GetPlayerByIndex( i );
		if( p == LTNULL || p->bInGame == LTFALSE )
		{
			continue;
		}
		if( pFound == LTNULL || p->nServerIndex < pFound->nServerIndex )
		{
			pFound			= p;
		}
	}
	if( pFound == LTNULL )
	{
		return;
	}

	const int nPlayer		= pFound->nServerIndex;
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return;
	}
	m_nRole[ nPlayer ]		= HOST;
	ApplyLook( pFound->hObject, nPlayer );
}

void
CVampireState::ResolvePending()
{
	CPlayerInfoMgr * pInfo	= g_pInterfaceMgr->GetPlayerInfoMgr();
	if( pInfo == LTNULL )
	{
		return;
	}

	const float fNow		= Now();
	for( int i = 0; i < MAX_PLAYERS; ++ i )
	{
		if( m_nRole[ i ] != HUNTER || m_fConvertAt[ i ] <= 0.0f )
		{
			continue;
		}
		if( fNow < m_fConvertAt[ i ] )
		{
			continue;
		}

		m_fConvertAt[ i ]	= 0.0f;
		m_nRole[ i ]		= VAMPIRE;

		T_PLAYER_INFOptr p	= pInfo->GetPlayerByServerIndex( i );
		if( p != LTNULL )
		{
			ApplyLook( p->hObject, i );
		}
	}
}

void
CVampireState::ApplyAllLooks()
{
	CPlayerInfoMgr * pInfo	= g_pInterfaceMgr->GetPlayerInfoMgr();
	if( pInfo == LTNULL )
	{
		return;
	}

	const uint32 nCount		= pInfo->GetNumPlayers();
	for( uint32 i = 0; i < nCount; ++ i )
	{
		T_PLAYER_INFOptr p	= pInfo->GetPlayerByIndex( i );
		if( p == LTNULL )
		{
			continue;
		}
		ApplyLook( p->hObject, p->nServerIndex );
	}
}

void
CVampireState::Update()
{
	if( IsActive() == false )
	{
		return;
	}

	TrackRound();

	if( m_bHostPicked == false && Now() >= m_fHostAt )
	{
		PickHost();
		m_bHostPicked		= true;
	}

	ResolvePending();
}

void
CVampireState::OnKill( int nKiller, int nVictim, HOBJECT hKillerObj, HOBJECT hVictimObj )
{
	if( IsActive() == false )
	{
		return;
	}
	if( nKiller < 0 || nKiller >= MAX_PLAYERS || nVictim < 0 || nVictim >= MAX_PLAYERS )
	{
		return;
	}

	TrackRound();

	if( m_bHostPicked == false && Now() >= m_fHostAt )
	{
		PickHost();
		m_bHostPicked		= true;
	}

	ResolvePending();

	if( nKiller == nVictim )
	{
		return;
	}

	// a hunter killed by a vampire turns after CONVERT_SEC
	if( m_nRole[ nVictim ] == HUNTER && m_nRole[ nKiller ] != HUNTER )
	{
		if( m_nConvertSec <= 0 )
		{
			m_nRole[ nVictim ]		= VAMPIRE;
			m_fConvertAt[ nVictim ]	= 0.0f;
			ApplyLook( hVictimObj, nVictim );
		}
		else
		{
			m_fConvertAt[ nVictim ]	= Now() + (float)m_nConvertSec;
		}
	}
}

void
CVampireState::ApplyLook( HOBJECT hObject, int nPlayer )
{
	if( hObject == LTNULL || g_pGameClientShell == LTNULL )
	{
		return;
	}

	CCharacterFX * pFX		= g_pGameClientShell->GetSFXMgr()->GetCharacterFX( hObject );
	if( pFX == LTNULL )
	{
		return;
	}

	if( GetRole( nPlayer ) != HUNTER )
	{
		const int nModel	= FindVampireModel();
		if( nModel >= 0 )
		{
			pFX->ChangeModel( (ModelId)nModel, 0, 0 );
		}
		return;
	}

	// back to the model the player picked.  This is the same call the game
	// makes when a player changes team, so the skin indices stay 0 as there.
	CPlayerInfoMgr * pInfo	= g_pInterfaceMgr->GetPlayerInfoMgr();
	if( pInfo == LTNULL )
	{
		return;
	}
	T_PLAYER_INFOptr p		= pInfo->GetPlayerByServerIndex( nPlayer );
	if( p == LTNULL )
	{
		return;
	}

	int nTeam				= (int)p->nTeamID;
	if( nTeam < 0 || nTeam > 1 )
	{
		nTeam				= 0;
	}
	pFX->ChangeModel( (ModelId)p->nModelID[ nTeam ], 0, 0 );
}
