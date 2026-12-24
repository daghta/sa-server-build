#include "StdAfx.h"

#include "./BigHead.h"
#include "./CharacterFX.h"

CBigHeadState *
CBigHeadState::Get()
{
	static CBigHeadState s_State;
	return &s_State;
}

CBigHeadState::CBigHeadState()
{
	Reset();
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
	m_nLevel[ nPlayer ]			= 0;
	m_nReach[ nPlayer ]			= 0;
	m_nImmuneEnd[ nPlayer ]		= 0;
	m_bImmuneEnded[ nPlayer ]	= false;
}

void
CBigHeadState::OnKill( int nKiller, int nVictim, uint32 nNow )
{
	if( nKiller == nVictim )
	{
		return;
	}
	if( nKiller < 0 || nKiller >= MAX_PLAYERS || nVictim < 0 || nVictim >= MAX_PLAYERS )
	{
		return;
	}

	// killer up by one, but a killer coming from a negative level lands on 1
	int nLevel		= m_nLevel[ nKiller ];
	if( nLevel < 0 )
	{
		nLevel		= 1;
	}
	else if( nLevel < LEVEL_MAX )
	{
		++ nLevel;
	}
	m_nLevel[ nKiller ]	= nLevel;

	if( nLevel >= REACH_LEVEL )
	{
		++ m_nReach[ nKiller ];
		m_nImmuneEnd[ nKiller ] = nNow + IMMUNE_MS;
	}

	// victim down by one, floored at the minimum
	int nVictimLevel	= m_nLevel[ nVictim ];
	if( nVictimLevel > LEVEL_MIN )
	{
		-- nVictimLevel;
	}
	m_nLevel[ nVictim ]	= nVictimLevel;

	// dying ends the immunity
	if( m_nImmuneEnd[ nVictim ] != 0 )
	{
		m_nImmuneEnd[ nVictim ]		= 0;
		m_bImmuneEnded[ nVictim ]	= true;
	}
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
	int nLevel = GetLevel( nPlayer );
	if( nLevel >= LEVEL_MAX )
	{
		return 2;			// fat model = wang bighead
	}
	if( nLevel >= 1 )
	{
		return 1;			// big model
	}
	return 0;				// normal
}

bool
CBigHeadState::IsImmune( int nPlayer, uint32 nNow ) const
{
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return false;
	}
	if( m_nImmuneEnd[ nPlayer ] == 0 )
	{
		return false;
	}
	return nNow < m_nImmuneEnd[ nPlayer ];
}

void
CBigHeadState::Tick( uint32 nNow )
{
	for( int i = 0; i < MAX_PLAYERS; ++ i )
	{
		if( m_nImmuneEnd[ i ] != 0 && nNow >= m_nImmuneEnd[ i ] )
		{
			m_nImmuneEnd[ i ]		= 0;
			m_bImmuneEnded[ i ]		= true;
		}
	}
}

bool
CBigHeadState::ConsumeImmunityEnded( int nPlayer )
{
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return false;
	}
	if( m_bImmuneEnded[ nPlayer ] == false )
	{
		return false;
	}
	m_bImmuneEnded[ nPlayer ]	= false;
	return true;
}

void
CBigHeadState::ApplyLook( HLOCALOBJ hObject, int nPlayer )
{
	if( hObject == LTNULL )
	{
		return;
	}
	CCharacterFX * pFX = CCharacterFX::FindByServerObject( hObject );
	if( pFX == LTNULL )
	{
		return;
	}

	int nLook = GetLook( nPlayer );
	ModelLoadType eWant = eModelNormal;
	if( nLook >= 2 )
	{
		eWant = eModelFat;			// wang bighead
	}
	else if( nLook == 1 )
	{
		eWant = eModelBig;
	}

	if( pFX->GetModelLoadType() == eWant )
	{
		return;						// nothing to do
	}
	pFX->SetModelLoadType( eWant );
	pFX->ChangeModel( pFX->GetModelId(), 0, 0 );
}
