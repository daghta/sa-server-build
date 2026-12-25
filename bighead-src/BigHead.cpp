#include "StdAfx.h"

#include "./BigHead.h"
#include "./CharacterFX.h"
#include "./GameClientShell.h"
#include "./SFXMgr.h"
#include "./GameDocument.h"
#include "./MissionMgr.h"

// ---------------------------------------------------------------------------
// bighead - client side.
//
// The room is a bighead room when its name says so.  That is the same switch
// the original BIG_FAT_MODE_TEST used (ScreenMain checked the channel name),
// and it keeps the mode off in every other room without touching the shared
// room option.  When the server grows a real room option, IsActive() is the
// one function that changes.
// ---------------------------------------------------------------------------

CBigHeadState *
CBigHeadState::Get()
{
	static CBigHeadState s_State;
	return &s_State;
}

CBigHeadState::CBigHeadState()
{
	m_nRound		= -1;
	m_bRoundKnown	= false;
	Reset();
}

bool
CBigHeadState::IsActive()
{
	const char * pName = g_GameDoc.GetChannelName();
	if( pName == LTNULL || pName[ 0 ] == 0 )
	{
		return false;
	}

	for( const char * p = pName; *p != 0; ++ p )
	{
		if( ( p[ 0 ] == 'b' || p[ 0 ] == 'B' ) &&
			( p[ 1 ] == 'i' || p[ 1 ] == 'I' ) &&
			( p[ 2 ] == 'g' || p[ 2 ] == 'G' ) &&
			( p[ 3 ] == 'h' || p[ 3 ] == 'H' ) &&
			( p[ 4 ] == 'e' || p[ 4 ] == 'E' ) &&
			( p[ 5 ] == 'a' || p[ 5 ] == 'A' ) &&
			( p[ 6 ] == 'd' || p[ 6 ] == 'D' ) )
		{
			return true;
		}
	}
	return false;
}

void
CBigHeadState::Reset()
{
	for( int i = 0; i < MAX_PLAYERS; ++ i )
	{
		ResetPlayer( i );
	}
}

void
CBigHeadState::ResetPlayer( int nPlayer )
{
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return;
	}
	m_nLevel[ nPlayer ]	= 0;
	m_nReach[ nPlayer ]	= 0;
}

void
CBigHeadState::OnKill( int nKiller, int nVictim, HOBJECT hKillerObj, HOBJECT hVictimObj )
{
	if( LTFALSE == IsActive() )
	{
		return;
	}
	if( nKiller < 0 || nKiller >= MAX_PLAYERS || nVictim < 0 || nVictim >= MAX_PLAYERS )
	{
		return;
	}

	// a new round starts everyone at 0 again.  This is the only resync the
	// client does; between rounds the level is derived from the same kills
	// every other client receives.
	const int nRound = (int)g_pMissionMgr->GetCurrentRound();
	if( m_bRoundKnown == false || nRound != m_nRound )
	{
		Reset();
		m_nRound		= nRound;
		m_bRoundKnown	= true;
	}

	if( nKiller == nVictim )
	{
		// suicide: the victim drops a level, nobody climbs
		if( m_nLevel[ nVictim ] > LEVEL_MIN )
		{
			-- m_nLevel[ nVictim ];
		}
		ApplyLook( hVictimObj, nVictim );
		return;
	}

	// killer up by one, but a killer coming from a negative level lands on 1
	int nLevel = m_nLevel[ nKiller ];
	if( nLevel < 0 )
	{
		nLevel = 1;
	}
	else if( nLevel < LEVEL_MAX )
	{
		++ nLevel;
	}
	m_nLevel[ nKiller ] = nLevel;

	if( nLevel >= REACH_LEVEL )
	{
		++ m_nReach[ nKiller ];
	}

	// victim down by one, floored at the minimum
	if( m_nLevel[ nVictim ] > LEVEL_MIN )
	{
		-- m_nLevel[ nVictim ];
	}

	// the head has to grow on the kill, not on the next respawn, so both
	// objects are updated here and now
	ApplyLook( hKillerObj, nKiller );
	ApplyLook( hVictimObj, nVictim );
}

int
CBigHeadState::GetLevel( int nPlayer ) const
{
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return 0;
	}
	return m_nLevel[ nPlayer ];
}

uint32
CBigHeadState::GetReach( int nPlayer ) const
{
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return 0;
	}
	return m_nReach[ nPlayer ];
}

int
CBigHeadState::GetLook( int nPlayer ) const
{
	const int nLevel = GetLevel( nPlayer );
	if( nLevel >= LEVEL_MAX )
	{
		return 2;			// fat model = king bighead
	}
	if( nLevel >= 1 )
	{
		return 1;			// big model
	}
	return 0;				// normal
}

void
CBigHeadState::ApplyLook( HOBJECT hObject, int nPlayer )
{
	if( hObject == LTNULL || g_pGameClientShell == LTNULL )
	{
		return;
	}

	CCharacterFX * pFX = g_pGameClientShell->GetSFXMgr()->GetCharacterFX( hObject );
	if( pFX == LTNULL )
	{
		return;
	}

	ModelLoadType eWant = eModelNormal;
	switch( GetLook( nPlayer ) )
	{
	case 2 :	eWant = eModelFat;	break;
	case 1 :	eWant = eModelBig;	break;
	default :	eWant = eModelNormal;	break;
	}

	// SetModelLoadType returns at once when nothing changed, and otherwise
	// swaps the model file, the skeleton and the head hit sphere together.
	pFX->SetModelLoadType( eWant );
}
