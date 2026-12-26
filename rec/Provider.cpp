#include "StdAfx.h"

#include <stdlib.h>
#include <string.h>

#include "./Provider.h"

#include "../IRoom.h"
#include "../IPlayer.h"
#include "../IServer.h"
#include "../Query.h"
#include "../Player/Memento.h"

#include "../../Dispatcher/IConsole.h"
#include "../../Dispatcher/IQuery.h"

namespace GameServer {		namespace Record {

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
	m_stConfig.bFlushOnRoundEnd	= TRUE;

	strcpy( m_stConfig.strRoomKey, "" );
	strcpy( m_stConfig.strSpName, "SP_GS_GM_ACH_PROGRESS_U" );

	memset( m_aEntry, 0, sizeof( m_aEntry ) );
}

CINT
Provider::ReadInt( const char * i_strKey, CINT i_nDefault )
{
	// Table.ini, [RECORD] section.  Same reader the rest of the server uses.
	CSTRING & strValue		= ::Dispatcher::ICONSOLE()->ReadTable( STRING( "RECORD" ), STRING( i_strKey ) );
	const char * pValue		= strValue.GetCSTR();
	if( pValue == NULL || pValue[ 0 ] == 0 )
	{
		return i_nDefault;
	}
	return atoi( pValue );
}

void
Provider::ReadStr( const char * i_strKey, const char * i_strDefault, char * o_strOut, CINT i_nOutSize )
{
	CSTRING & strValue		= ::Dispatcher::ICONSOLE()->ReadTable( STRING( "RECORD" ), STRING( i_strKey ) );
	const char * pValue		= strValue.GetCSTR();
	if( pValue == NULL || pValue[ 0 ] == 0 )
	{
		pValue				= i_strDefault;
	}
	if( pValue == NULL || o_strOut == NULL || i_nOutSize <= 0 )
	{
		return;
	}
	strncpy( o_strOut, pValue, i_nOutSize - 1 );
	o_strOut[ i_nOutSize - 1 ]	= 0;
}

void
Provider::Init()
{
	if( m_bInited != FALSE )
	{
		return;
	}
	m_bInited					= TRUE;

	m_stConfig.bEnable			= ( ReadInt( "ENABLE",				m_stConfig.bEnable ? 1 : 0 ) != 0 ) ? TRUE : FALSE;
	m_stConfig.bFlushOnRoundEnd	= ( ReadInt( "FLUSH_ON_ROUND_END",	m_stConfig.bFlushOnRoundEnd ? 1 : 0 ) != 0 ) ? TRUE : FALSE;

	char strKey[ MAX_KEY ];
	strcpy( strKey, m_stConfig.strRoomKey );
	ReadStr( "ROOM_KEY", strKey, m_stConfig.strRoomKey, MAX_KEY );

	char strSp[ MAX_SP ];
	strcpy( strSp, m_stConfig.strSpName );
	ReadStr( "SP_NAME", strSp, m_stConfig.strSpName, MAX_SP );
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

	// bighead and vampire are modes, so they gate on the room name.  The record
	// is not a mode: a kill in any room is a kill.  ROOM_KEY is empty by
	// default, which means every room counts; set it in Table.ini to limit the
	// record to rooms whose name carries that keyword.
	if( m_stConfig.strRoomKey[ 0 ] == 0 )
	{
		return TRUE;
	}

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
		memset( pEntry->ausKill, 0, sizeof( pEntry->ausKill ) );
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

void
Provider::OnKill( IRoom * i_pRoom, CINT i_nKiller, CINT i_nVictim, CBOOL i_bHeadShot, CINT i_nWeapon )
{
	(void)i_nVictim;
	(void)i_bHeadShot;

	if( IsActive( i_pRoom ) == FALSE )
	{
		return;
	}

	if( i_nWeapon < 0 || i_nWeapon >= MAX_WEAPON )
	{
		STRING strLog;
		strLog.Printf( "Record : kill not counted, weapon id %d is out of range\n", (int)i_nWeapon );
		::Dispatcher::ICONSOLE()->Output( strLog );
		return;
	}

	ENTRY * pEntry			= Find( i_pRoom, i_nKiller, TRUE );
	if( pEntry == NULL )
	{
		return;
	}

	// the weapon id is what the SP maps to an ach_item; nothing is decided here
	if( pEntry->ausKill[ i_nWeapon ] < 0xFFFF )
	{
		pEntry->ausKill[ i_nWeapon ] ++;
	}
}

void
Provider::FlushPlayer( IRoom * i_pRoom, CINT i_nPlayer )
{
	if( IsActive( i_pRoom ) == FALSE )
	{
		return;
	}

	ENTRY * pEntry			= Find( i_pRoom, i_nPlayer, FALSE );
	if( pEntry == NULL )
	{
		return;
	}

	for( INT i = 0; i < MAX_WEAPON; i++ )
	{
		if( pEntry->ausKill[ i ] == 0 )
		{
			continue;
		}
		const CINT nDelta	= (CINT)pEntry->ausKill[ i ];
		pEntry->ausKill[ i ]= 0;
		Send( i_pRoom, i_nPlayer, i, nDelta );
	}
}

void
Provider::FlushRoom( IRoom * i_pRoom )
{
	const CINT nRoom		= RoomSlot( i_pRoom );
	if( nRoom < 0 )
	{
		return;
	}
	for( INT i = 0; i < MAX_PLAYER; i++ )
	{
		if( m_aEntry[ nRoom ][ i ].bUsed == FALSE )
		{
			continue;
		}
		FlushPlayer( i_pRoom, i );
	}
}

void
Provider::Send( IRoom * i_pRoom, CINT i_nPlayer, CINT i_nWeapon, CINT i_nDelta )
{
	typedef					::Dispatcher::IQuery
							IQUERY;
	typedef					Query::Result
							RESULT;

	IPlayer * pPlayer		= i_pRoom->FindPlayer( i_nPlayer );
	if( pPlayer == NULL )
	{
		return;
	}
	IPlayer::MEMENTO * pMemento = pPlayer->GetMemento();
	if( pMemento == NULL )
	{
		return;
	}

	try
	{
		INT nInt			= -99;
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( RESULT::E_CODE::REQ_RECORD );

		pQuery->GetLog().Printf( "%s\t%s\tR(%d)\tW(%d)\t%d\r\n",
					pMemento->GetUserNo().GetCSTR(),
					ISERVER()->GetID().GetCSTR(),
					i_pRoom->GetIndex(),
					(int)i_nWeapon,
					(int)i_nDelta );

		IQUERY::IBUILDER()->Build( pQuery, STRING( m_stConfig.strSpName ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( pMemento->GetUserNo().GetCSTR() ), TRUE, 12 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_weapon_id" ), i_nWeapon, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_delta" ), i_nDelta, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_player_count" ), i_pRoom->GetPlayerCount(), TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_server_id" ), ISERVER()->GetID(), TRUE, 4 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_room_no" ), i_pRoom->GetIndex(), TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), nInt, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery );
	}
	catch(_com_error &e)
	{
		::_bstr_t clsSource( e.Source() );
		::_bstr_t clsDetail( e.Description() );

		STRING strSource;
		STRING strDetail;
		strSource.Printf( "Dev\t[REQ_ERR] Source: %s\r\n", static_cast<CHAR *>( clsSource ) );
		strDetail.Printf( "Dev\t[REQ_ERR] Detail: %s\r\n", static_cast<CHAR *>( clsDetail ) );

		::Dispatcher::ICONSOLE()->Write( strSource );
		::Dispatcher::ICONSOLE()->Write( strDetail );
	}
	catch( ... )
	{
	}
}

} /* Record */				} /* GameServer */
