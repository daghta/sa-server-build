#include "StdAfx.h"

#include "./Provider.h"

#include "../IRoom.h"

#include "../../Dispatcher/IConsole.h"
#include "../../Dispatcher/IHandler.h"

namespace GameServer {		namespace BigHead {

Provider &
Provider::Instance()
{
	static Provider s_Instance;
	return s_Instance;
}

Provider::Provider()
{
	m_bInited					= FALSE;

	m_stConfig.bEnable			= TRUE;
	m_stConfig.nLevelMin		= -5;
	m_stConfig.nLevelMax		= 3;
	m_stConfig.nReachLevel		= 3;
	m_stConfig.nImmuneSec		= 20;
	m_stConfig.nMedalReach		= 350;
	m_stConfig.bHammerOnly		= TRUE;
	m_stConfig.nHammerWeapon	= 0;

	strcpy( m_stConfig.strRoomKey, "bighead" );

	memset( m_aEntry, 0, sizeof( m_aEntry ) );
}

CINT
Provider::ReadInt( const char * i_strKey, CINT i_nDefault )
{
	// Table.ini, [BIGHEAD] section.  Same reader the rest of the server uses.
	CSTRING & strValue		= ::Dispatcher::ICONSOLE()->ReadTable( STRING( "BIGHEAD" ), STRING( i_strKey ) );
	const char * pValue		= strValue.GetCSTR();
	if( pValue == NULL || pValue[ 0 ] == 0 )
	{
		return i_nDefault;
	}
	return atoi( pValue );
}

void
Provider::Init()
{
	if( m_bInited != FALSE )
	{
		return;
	}
	m_bInited				= TRUE;

	m_stConfig.bEnable		= ( ReadInt( "ENABLE",		m_stConfig.bEnable ? 1 : 0 ) != 0 ) ? TRUE : FALSE;

	m_stConfig.nLevelMin	= ReadInt( "LEVEL_MIN",		m_stConfig.nLevelMin );
	m_stConfig.nLevelMax	= ReadInt( "LEVEL_MAX",		m_stConfig.nLevelMax );
	m_stConfig.nReachLevel	= ReadInt( "REACH_LEVEL",	m_stConfig.nReachLevel );
	m_stConfig.nImmuneSec	= ReadInt( "IMMUNE_SEC",	m_stConfig.nImmuneSec );
	m_stConfig.nMedalReach	= ReadInt( "MEDAL_REACH",	m_stConfig.nMedalReach );
	m_stConfig.bHammerOnly	= ( ReadInt( "HAMMER_ONLY",	m_stConfig.bHammerOnly ? 1 : 0 ) != 0 ) ? TRUE : FALSE;
	m_stConfig.nHammerWeapon= ReadInt( "HAMMER_WEAPON",	m_stConfig.nHammerWeapon );

	if( m_stConfig.nLevelMax < m_stConfig.nLevelMin )
	{
		m_stConfig.nLevelMax = m_stConfig.nLevelMin;
	}
	if( m_stConfig.nReachLevel > m_stConfig.nLevelMax )
	{
		m_stConfig.nReachLevel = m_stConfig.nLevelMax;
	}

	{
		CSTRING & strKey	= ::Dispatcher::ICONSOLE()->ReadTable( STRING( "BIGHEAD" ), STRING( "ROOM_KEY" ) );
		const char * pKey	= strKey.GetCSTR();
		if( pKey != NULL && pKey[ 0 ] != 0 )
		{
			strncpy( m_stConfig.strRoomKey, pKey, MAX_KEY - 1 );
			m_stConfig.strRoomKey[ MAX_KEY - 1 ] = 0;
		}
	}
}

ULONG
Provider::Now() const
{
	return ::Dispatcher::IHANDLER()->GetTickCount();
}

CINT
Provider::RoomSlot( IRoom * i_pRoom ) const
{
	if( i_pRoom == NULL )
	{
		return -1;
	}
	const CINT nSlot		= i_pRoom->GetIndex();
	if( nSlot < 0 || nSlot >= MAX_ROOM )
	{
		return -1;
	}
	return nSlot;
}

CBOOL
Provider::IsActive( IRoom * i_pRoom ) const
{
	if( m_stConfig.bEnable == FALSE || i_pRoom == NULL )
	{
		return FALSE;
	}

	// the same switch the client uses: the room name carries the keyword
	IRoom::CNAME & strName	= i_pRoom->GetName();
	const char * pName		= strName.GetCSTR();
	if( pName == NULL || pName[ 0 ] == 0 )
	{
		return FALSE;
	}

	const char * pFound		= strstr( pName, m_stConfig.strRoomKey );
	if( pFound == NULL )
	{
		return FALSE;
	}
	return TRUE;
}

Provider::ENTRY *
Provider::Find( IRoom * i_pRoom, CINT i_nPlayer, CBOOL i_bCreate )
{
	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 || i_nPlayer < 0 || i_nPlayer >= MAX_PLAYER )
	{
		return NULL;
	}

	ENTRY * pEntry			= & m_aEntry[ nRoom ][ i_nPlayer ];
	if( pEntry->bUsed == FALSE && i_bCreate != FALSE )
	{
		pEntry->bUsed		= TRUE;
		pEntry->nLevel		= 0;
		pEntry->nReach		= 0;
		pEntry->ulImmuneEnd	= 0;
		pEntry->nWeapon		= 0;
	}
	return pEntry;
}

void
Provider::ResetRoom( IRoom * i_pRoom )
{
	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 )
	{
		return;
	}
	memset( & m_aEntry[ nRoom ][ 0 ], 0, sizeof( m_aEntry[ nRoom ] ) );
}

void
Provider::ReleasePlayer( IRoom * i_pRoom, CINT i_nPlayer )
{
	ENTRY * pEntry			= Find( i_pRoom, i_nPlayer, FALSE );
	if( pEntry != NULL )
	{
		memset( pEntry, 0, sizeof( ENTRY ) );
	}
}

CBOOL
Provider::IsImmune( IRoom * i_pRoom, CINT i_nPlayer ) const
{
	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 || i_nPlayer < 0 || i_nPlayer >= MAX_PLAYER )
	{
		return FALSE;
	}

	const ENTRY * pEntry	= & m_aEntry[ nRoom ][ i_nPlayer ];
	if( pEntry->bUsed == FALSE || pEntry->ulImmuneEnd == 0 )
	{
		return FALSE;
	}
	return ( Now() < pEntry->ulImmuneEnd ) ? TRUE : FALSE;
}

CINT
Provider::GetLevel( IRoom * i_pRoom, CINT i_nPlayer ) const
{
	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 || i_nPlayer < 0 || i_nPlayer >= MAX_PLAYER )
	{
		return 0;
	}
	return m_aEntry[ nRoom ][ i_nPlayer ].nLevel;
}

CINT
Provider::GetReach( IRoom * i_pRoom, CINT i_nPlayer ) const
{
	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 || i_nPlayer < 0 || i_nPlayer >= MAX_PLAYER )
	{
		return 0;
	}
	return m_aEntry[ nRoom ][ i_nPlayer ].nReach;
}

CBOOL
Provider::OnKill( IRoom * i_pRoom, CINT i_nKiller, CINT i_nVictim, CBOOL i_bHeadShot )
{
	Init();

	if( IsActive( i_pRoom ) == FALSE )
	{
		return TRUE;
	}

	ENTRY * pKiller			= Find( i_pRoom, i_nKiller, TRUE );
	ENTRY * pVictim			= Find( i_pRoom, i_nVictim, TRUE );
	if( pKiller == NULL || pVictim == NULL )
	{
		return TRUE;
	}

	// an immune victim does not die: the kill is dropped here, so it is never
	// counted and never relayed to the clients
	if( IsImmune( i_pRoom, i_nVictim ) != FALSE )
	{
		::Dispatcher::ICONSOLE()->Output( STRING( "BigHead : kill refused, victim immune\n" ) );
		return FALSE;
	}

	// the king may only kill with the hammer, when a hammer weapon id is set
	if( m_stConfig.bHammerOnly != FALSE &&
		m_stConfig.nHammerWeapon > 0 &&
		IsImmune( i_pRoom, i_nKiller ) != FALSE &&
		pKiller->nWeapon != m_stConfig.nHammerWeapon )
	{
		::Dispatcher::ICONSOLE()->Output( STRING( "BigHead : kill refused, king used another weapon\n" ) );
		return FALSE;
	}

	if( i_nKiller != i_nVictim )
	{
		INT nLevel			= pKiller->nLevel;
		if( nLevel < 0 )
		{
			nLevel			= 1;
		}
		else if( nLevel < m_stConfig.nLevelMax )
		{
			++ nLevel;
		}
		pKiller->nLevel		= nLevel;

		if( nLevel >= m_stConfig.nReachLevel )
		{
			++ pKiller->nReach;
			pKiller->ulImmuneEnd = Now() + ( (ULONG)m_stConfig.nImmuneSec * 1000 );

			if( m_stConfig.nMedalReach > 0 && pKiller->nReach == m_stConfig.nMedalReach )
			{
				::Dispatcher::ICONSOLE()->Output( STRING( "BigHead : medal reach count hit\n" ) );
			}
		}
	}

	// the victim drops a level, and dying ends the immunity
	if( pVictim->nLevel > m_stConfig.nLevelMin )
	{
		-- pVictim->nLevel;
	}
	pVictim->ulImmuneEnd	= 0;

	return TRUE;
}

CBOOL
Provider::OnSuicide( IRoom * i_pRoom, CINT i_nPlayer )
{
	Init();

	if( IsActive( i_pRoom ) == FALSE )
	{
		return TRUE;
	}

	ENTRY * pEntry			= Find( i_pRoom, i_nPlayer, TRUE );
	if( pEntry == NULL )
	{
		return TRUE;
	}

	if( pEntry->nLevel > m_stConfig.nLevelMin )
	{
		-- pEntry->nLevel;
	}
	pEntry->ulImmuneEnd		= 0;

	return TRUE;
}

CBOOL
Provider::OnWeaponChange( IRoom * i_pRoom, CINT i_nPlayer, CINT i_nWeapon )
{
	Init();

	if( IsActive( i_pRoom ) == FALSE )
	{
		return TRUE;
	}

	ENTRY * pEntry			= Find( i_pRoom, i_nPlayer, TRUE );
	if( pEntry == NULL )
	{
		return TRUE;
	}

	// the king may not put the hammer down while the immunity runs.  The relay
	// is dropped, so the other clients keep seeing the hammer; the king's own
	// client can still show what it likes until the client patch enforces it.
	if( m_stConfig.bHammerOnly != FALSE &&
		m_stConfig.nHammerWeapon > 0 &&
		IsImmune( i_pRoom, i_nPlayer ) != FALSE &&
		i_nWeapon != m_stConfig.nHammerWeapon )
	{
		::Dispatcher::ICONSOLE()->Output( STRING( "BigHead : weapon change refused, king keeps the hammer\n" ) );
		return FALSE;
	}

	pEntry->nWeapon			= i_nWeapon;
	return TRUE;
}

} /* BigHead */			} /* GameServer */
