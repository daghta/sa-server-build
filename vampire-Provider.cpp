#include "StdAfx.h"

#include "./Provider.h"

#include "../IRoom.h"
#include "../IPlayer.h"

#include "../../Dispatcher/IConsole.h"
#include "../../Dispatcher/IHandler.h"

namespace GameServer {		namespace Vampire {

Provider &
Provider::Instance()
{
	static Provider s_Instance;
	return s_Instance;
}

Provider::Provider()
{
	m_bInited						= FALSE;

	m_stConfig.bEnable				= TRUE;
	m_stConfig.nHostSec				= 10;
	m_stConfig.nConvertSec			= 2;
	m_stConfig.nExorcismWeapon		= 0;
	m_stConfig.bNoReturnOnExorcism	= TRUE;

	strcpy( m_stConfig.strRoomKey, "vampire" );

	memset( m_aEntry, 0, sizeof( m_aEntry ) );
	memset( m_bHostPicked, 0, sizeof( m_bHostPicked ) );
	memset( m_ulHostAt, 0, sizeof( m_ulHostAt ) );
}

CINT
Provider::ReadInt( const char * i_strKey, CINT i_nDefault )
{
	// Table.ini, [VAMPIRE] section.  Same reader the rest of the server uses.
	CSTRING & strValue		= ::Dispatcher::ICONSOLE()->ReadTable( STRING( "VAMPIRE" ), STRING( i_strKey ) );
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
	m_bInited						= TRUE;

	m_stConfig.bEnable				= ( ReadInt( "ENABLE",					m_stConfig.bEnable ? 1 : 0 ) != 0 ) ? TRUE : FALSE;
	m_stConfig.nHostSec				= ReadInt( "HOST_SEC",					m_stConfig.nHostSec );
	m_stConfig.nConvertSec			= ReadInt( "CONVERT_SEC",				m_stConfig.nConvertSec );
	m_stConfig.nExorcismWeapon		= ReadInt( "EXORCISM_WEAPON",			m_stConfig.nExorcismWeapon );
	m_stConfig.bNoReturnOnExorcism	= ( ReadInt( "NO_RETURN_ON_EXORCISM",	m_stConfig.bNoReturnOnExorcism ? 1 : 0 ) != 0 ) ? TRUE : FALSE;

	if( m_stConfig.nHostSec < 0 )
	{
		m_stConfig.nHostSec = 0;
	}
	if( m_stConfig.nConvertSec < 0 )
	{
		m_stConfig.nConvertSec = 0;
	}

	{
		CSTRING & strKey	= ::Dispatcher::ICONSOLE()->ReadTable( STRING( "VAMPIRE" ), STRING( "ROOM_KEY" ) );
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
		pEntry->nRole		= E_ROLE::HUNTER;
		pEntry->ulConvertAt	= 0;
		pEntry->bOut		= FALSE;
	}
	return pEntry;
}

void
Provider::ResetRoom( IRoom * i_pRoom )
{
	// a round can start before the first kill, so the config is read here too
	Init();

	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 )
	{
		return;
	}

	memset( & m_aEntry[ nRoom ][ 0 ], 0, sizeof( m_aEntry[ nRoom ] ) );

	// a new round clears the roles and restarts the host countdown
	m_bHostPicked[ nRoom ]	= FALSE;
	m_ulHostAt[ nRoom ]		= Now() + ( (ULONG)m_stConfig.nHostSec * 1000 );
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

CINT
Provider::GetRole( IRoom * i_pRoom, CINT i_nPlayer ) const
{
	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 || i_nPlayer < 0 || i_nPlayer >= MAX_PLAYER )
	{
		return E_ROLE::HUNTER;
	}
	if( m_aEntry[ nRoom ][ i_nPlayer ].bUsed == FALSE )
	{
		return E_ROLE::HUNTER;
	}
	return m_aEntry[ nRoom ][ i_nPlayer ].nRole;
}

CBOOL
Provider::IsOut( IRoom * i_pRoom, CINT i_nPlayer ) const
{
	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 || i_nPlayer < 0 || i_nPlayer >= MAX_PLAYER )
	{
		return FALSE;
	}
	return ( m_aEntry[ nRoom ][ i_nPlayer ].bOut != FALSE ) ? TRUE : FALSE;
}

void
Provider::PickHost( IRoom * i_pRoom )
{
	if( i_pRoom == NULL )
	{
		return;
	}

	// the host is the player with the lowest index who is in the round.  The
	// client patch has to pick the same one, so the rule stays this simple.
	IPlayer * pFound		= NULL;
	IPlayer * pPlayer		= i_pRoom->GetFirstPlayer();
	while( pPlayer != NULL )
	{
		if( pPlayer->GetState() >= IPlayer::E_STATE::PLAY_READY )
		{
			if( pFound == NULL || pPlayer->GetIndex() < pFound->GetIndex() )
			{
				pFound		= pPlayer;
			}
		}
		pPlayer				= i_pRoom->GetNextPlayer();
	}

	if( pFound == NULL )
	{
		return;
	}

	ENTRY * pEntry			= Find( i_pRoom, (CINT)pFound->GetIndex(), TRUE );
	if( pEntry == NULL )
	{
		return;
	}
	pEntry->nRole			= E_ROLE::HOST;

	STRING strLog;
	strLog.Printf( "Vampire\tHost\tR(%d)\tP(%d)\n", (int)i_pRoom->GetIndex(), (int)pFound->GetIndex() );
	::Dispatcher::ICONSOLE()->Output( strLog );
}

void
Provider::ResolvePending( IRoom * i_pRoom )
{
	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 )
	{
		return;
	}

	const ULONG ulNow		= Now();
	for( int i = 0; i < MAX_PLAYER; ++ i )
	{
		ENTRY * pEntry		= & m_aEntry[ nRoom ][ i ];
		if( pEntry->bUsed == FALSE || pEntry->ulConvertAt == 0 )
		{
			continue;
		}
		if( ulNow < pEntry->ulConvertAt )
		{
			continue;
		}

		pEntry->ulConvertAt	= 0;
		pEntry->nRole		= E_ROLE::VAMPIRE;

		STRING strLog;
		strLog.Printf( "Vampire\tConvert\tR(%d)\tP(%d)\n", (int)nRoom, i );
		::Dispatcher::ICONSOLE()->Output( strLog );
	}
}

CBOOL
Provider::OnKill( IRoom * i_pRoom, CINT i_nKiller, CINT i_nVictim, CBOOL i_bHeadShot, CINT i_nWeapon )
{
	Init();

	if( IsActive( i_pRoom ) == FALSE )
	{
		return TRUE;
	}

	// a conversion that came due is applied before this kill is looked at
	ResolvePending( i_pRoom );

	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 )
	{
		return TRUE;
	}

	if( m_bHostPicked[ nRoom ] == FALSE && Now() >= m_ulHostAt[ nRoom ] )
	{
		PickHost( i_pRoom );
		m_bHostPicked[ nRoom ] = TRUE;
	}

	ENTRY * pKiller			= Find( i_pRoom, i_nKiller, TRUE );
	ENTRY * pVictim			= Find( i_pRoom, i_nVictim, TRUE );
	if( pKiller == NULL || pVictim == NULL )
	{
		return TRUE;
	}

	// a player who is out for the round is not in the round: a kill he reports
	// is dropped, and so is a kill on him, so a client that respawns anyway
	// cannot score
	if( m_stConfig.bNoReturnOnExorcism != FALSE )
	{
		if( pKiller->bOut != FALSE )
		{
			STRING strLog;
			strLog.Printf( "Vampire : kill refused, P(%d) is out for the round\n", (int)i_nKiller );
			::Dispatcher::ICONSOLE()->Output( strLog );
			return FALSE;
		}
		if( pVictim->bOut != FALSE )
		{
			STRING strLog;
			strLog.Printf( "Vampire : kill refused, P(%d) is already out\n", (int)i_nVictim );
			::Dispatcher::ICONSOLE()->Output( strLog );
			return FALSE;
		}
	}

	if( i_nKiller == i_nVictim )
	{
		return TRUE;
	}

	// exorcism: a vampire killed with the exorcism weapon does not return
	if( m_stConfig.nExorcismWeapon > 0 &&
		i_nWeapon == m_stConfig.nExorcismWeapon &&
		pVictim->nRole != E_ROLE::HUNTER )
	{
		pVictim->bOut			= TRUE;
		pVictim->ulConvertAt	= 0;

		STRING strLog;
		strLog.Printf( "Vampire\tExorcism\tR(%d)\tP(%d)\tP(%d)\n", (int)nRoom, (int)i_nKiller, (int)i_nVictim );
		::Dispatcher::ICONSOLE()->Output( strLog );
		return TRUE;
	}

	// conversion: a hunter killed by a vampire turns after CONVERT_SEC
	if( pVictim->nRole == E_ROLE::HUNTER && pKiller->nRole != E_ROLE::HUNTER )
	{
		if( m_stConfig.nConvertSec <= 0 )
		{
			pVictim->nRole		= E_ROLE::VAMPIRE;
			pVictim->ulConvertAt= 0;

			STRING strLog;
			strLog.Printf( "Vampire\tConvert\tR(%d)\tP(%d)\n", (int)nRoom, (int)i_nVictim );
			::Dispatcher::ICONSOLE()->Output( strLog );
		}
		else
		{
			pVictim->ulConvertAt= Now() + ( (ULONG)m_stConfig.nConvertSec * 1000 );

			STRING strLog;
			strLog.Printf( "Vampire\tConvert\tR(%d)\tP(%d)\t%d\n", (int)nRoom, (int)i_nVictim, (int)m_stConfig.nConvertSec );
			::Dispatcher::ICONSOLE()->Output( strLog );
		}
	}

	return TRUE;
}

} /* Vampire */			} /* GameServer */
