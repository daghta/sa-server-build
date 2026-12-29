#include "StdAfx.h"

#include "./OnShop.h"

#include "../../../ICaster.h"
#include "../../../IPlayer.h"
#include "../../../Query.h"
#include "../../../Player/IResult.h"
#include "../Login/ShopPacket.h"

#include "../../../../Dispatcher/IQuery.h"
#include "../../../../Dispatcher/IConsole.h"

#include "../../../../Share/Packet/Builder.h"

#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

namespace GameServer {		namespace Player {			namespace State {
namespace CommonProcess {

namespace {

//
// The catalogue is 4 KB and Packet::Builder carries a 1024 byte static buffer,
// so the packet is built in its own static and cast directly.
//
::Packet::Service::Item::SN_Shop
							s_stShop;

//
// The strings SP_GM_SHOP_STATE_R returns. They are copied out of the response
// at once, because ReadRawString hands back a pointer that the next read
// invalidates.
//
enum						{ s_nMaxShopTable = 4096, s_nMaxInvenTable = 8192 };
char						s_szShopTable[ s_nMaxShopTable ];
char						s_szInvenTable[ s_nMaxInvenTable ];

//
// The database's own clock, from the same call that built the strings: the
// inventory header carries it and the expiries were computed by it.
//
int							s_nClockYear	= 0;
int							s_nClockMonth	= 0;
int							s_nClockDate	= 0;
int							s_nClockHour	= 0;
int							s_nClockMinute	= 0;

//
// The equipped set, filled by SP_GM_ITEM_EQUIP_R: the item index in each slot,
// -1 for an empty one. Twelve slots, the width of the client's SN_Equipment.
//
int							s_nEquipCode[ 12 ]	=	{ -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1 };

//
// CS_Inven asks for the inventory on its own. The state query answers with the
// whole shop, so this flag makes that answer cast the inventory and the
// equipped set without sending the catalogue again.
//
BOOL						s_bInvenOnly		=	FALSE;

//
// What a buy was for, so the answer can be turned into the item packet. One
// entry per player, because a buy is one round trip at a time.
//
struct PendingBuy
{
	DWORD					dwPlayer;
	BOOL					bUsed;
	char					cClass1;
	char					szClass2[ 3 ];
	unsigned short			wIndex;
	int						nPeriod;
	unsigned char			bySlot;
};
PendingBuy					s_stPending[ 64 ];

void
copyTable( char * i_szDest, int i_nDestSize, const char * i_szSource )
{
	int i;
	if( i_szSource == NULL )
	{
		i_szDest[ 0 ]		= '\0';
		return;
	}
	for( i = 0; i < i_nDestSize - 1; i++ )
	{
		i_szDest[ i ]		= i_szSource[ i ];
		if( i_szDest[ i ] == '\0' )
		{
			return;
		}
	}
	i_szDest[ i_nDestSize - 1 ] = '\0';
}

__int64
playerMoney( Memento * i_pMemento )
{
	return i_pMemento->GetPlayer()->GetResult()->GetTotalResult()->m_llMoney;
}

PendingBuy *
findPending( DWORD i_dwPlayer, CBOOL i_bCreate )
{
	int						i;
	PendingBuy *			pFree	= NULL;

	for( i = 0; i < 64; i++ )
	{
		if( s_stPending[ i ].bUsed == TRUE && s_stPending[ i ].dwPlayer == i_dwPlayer )
		{
			return & s_stPending[ i ];
		}
		if( s_stPending[ i ].bUsed == FALSE && pFree == NULL )
		{
			pFree			= & s_stPending[ i ];
		}
	}

	if( i_bCreate == FALSE || pFree == NULL )
	{
		return NULL;
	}

	pFree->bUsed			= TRUE;
	pFree->dwPlayer			= i_dwPlayer;
	pFree->cClass1			= 'w';
	pFree->szClass2[ 0 ]	= '\0';
	pFree->szClass2[ 1 ]	= '\0';
	pFree->szClass2[ 2 ]	= '\0';
	pFree->wIndex			= 0;
	pFree->nPeriod			= 0;
	return pFree;
}

} /* namespace */

CBOOL
OnShop::Handles( SHORT i_nCommand )
{
	return ( i_nCommand >= ::Packet::Service::Item::s_nItemCode &&
			 i_nCommand <= ::Packet::Service::Item::s_nItemCode + 38 ) ? TRUE : FALSE;
}

void
OnShop::Execute( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				I = ::Packet::Service::Item;

	switch( i_pPacket->GetCommand() )
	{
	case I::CN_EnterShop::s_nCode :
		OnShop::onEnter( i_pMemento, i_pPacket );
		break;

	case I::SN_ExitShop::s_nCode :
		OnShop::onExit( i_pMemento, i_pPacket );
		break;

	case I::CQ_Buy::s_nCode :
		OnShop::onBuy( i_pMemento, i_pPacket );
		break;

	case I::CQ_Discard::s_nCode :
		OnShop::onDiscard( i_pMemento, i_pPacket );
		break;

	case I::CS_Inven::s_nCode :
		OnShop::onInven( i_pMemento, i_pPacket );
		break;

	case I::CQ_AddEquipment::s_nCode :
		OnShop::onEquip( i_pMemento, i_pPacket );
		break;

	case I::CQ_RemoveEquipment::s_nCode :
		OnShop::onUnequip( i_pMemento, i_pPacket );
		break;

	default :
		//
		// A command in the item range whose layout has not been measured yet.
		// It is logged rather than answered with an invented struct: the client
		// would act on a wrong answer, and a log line costs nothing.
		//
		OnShop::log( i_pMemento, "Shop\tunhandled\t%s\tcmd=%d\tlen=%d",
					 i_pMemento->GetUserNo().GetCSTR(),
					 i_pPacket->GetCommand(),
					 i_pPacket->GetLength() );
		break;
	}
}

CBOOL
OnShop::OnResponse( Memento * i_pMemento, IQUERY * i_pQuery )
{
	typedef					Query::Shop
							SHOP;

	switch( i_pQuery->GetCode() )
	{
	case SHOP::E_CODE::REQ_STATE :
		OnShop::onStateResponse( i_pMemento, i_pQuery );
		return TRUE;

	case SHOP::E_CODE::REQ_BUY :
		OnShop::onBuyResponse( i_pMemento, i_pQuery );
		return TRUE;

	case SHOP::E_CODE::REQ_DISCARD :
		OnShop::onDiscardResponse( i_pMemento, i_pQuery );
		return TRUE;

	case SHOP::E_CODE::REQ_EQUIP :
		OnShop::onEquipResponse( i_pMemento, i_pQuery );
		return TRUE;

	case SHOP::E_CODE::REQ_UNEQUIP :
		OnShop::onUnequipResponse( i_pMemento, i_pQuery );
		return TRUE;

	case SHOP::E_CODE::REQ_EQUIPPED :
		OnShop::onEquippedResponse( i_pMemento, i_pQuery );
		return TRUE;

	default :
		break;
	}

	return FALSE;
}

void
OnShop::onEnter( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				I = ::Packet::Service::Item;

	int						nTraining = 0;
	if( i_pPacket->GetLength() >= static_cast< SHORT >( sizeof( I::CN_EnterShop ) ) )
	{
		I::CN_EnterShop * pReq	= static_cast< I::CN_EnterShop * >( i_pPacket );
		nTraining			= pReq->m_byFromTraining;
	}

	OnShop::log( i_pMemento, "Shop\tenter\t%s\tfromTraining=%d",
				 i_pMemento->GetUserNo().GetCSTR(), nTraining );

	OnShop::requestState( i_pMemento );
}

void
OnShop::onExit( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				I = ::Packet::Service::Item;

	I::SN_ExitShop * pAck	= ::Packet::Builder::Build< I::SN_ExitShop >();

	pAck->m_byResult		= static_cast< unsigned char >( I::SN_ExitShop::E_RESULT::SUCCESS );
	pAck->m_abPad[ 0 ]		= 0;
	pAck->m_abPad[ 1 ]		= 0;
	pAck->m_abPad[ 2 ]		= 0;
	pAck->m_llMoney			= playerMoney( i_pMemento );
	// the second int64 is cash, and this database has one currency: it goes out
	// as zero rather than as the same number twice
	pAck->m_llCash			= 0;
	// the client names the screen it wants to return to in the request and the
	// answer confirms it; a short request leaves it at zero
	pAck->m_byReturnScreen	= 0;
	if( i_pPacket->GetLength() >= static_cast< SHORT >( sizeof( I::SN_ExitShop ) ) )
	{
		I::SN_ExitShop * pReq	= static_cast< I::SN_ExitShop * >( i_pPacket );
		pAck->m_byReturnScreen	= pReq->m_byReturnScreen;
	}
	pAck->m_abTail[ 0 ]		= 0;
	pAck->m_abTail[ 1 ]		= 0;
	pAck->m_abTail[ 2 ]		= 0;
	pAck->m_abTail[ 3 ]		= 0;
	pAck->m_abTail[ 4 ]		= 0;
	pAck->m_abTail[ 5 ]		= 0;
	pAck->m_abTail[ 6 ]		= 0;

	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );

	OnShop::log( i_pMemento, "Shop\texit\t%s\tmoney=%I64d\tscreen=%d",
				 i_pMemento->GetUserNo().GetCSTR(),
				 pAck->m_llMoney,
				 pAck->m_byReturnScreen );
}

void
OnShop::onDiscard( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				I = ::Packet::Service::Item;

	if( i_pPacket->GetLength() < static_cast< SHORT >( sizeof( I::CQ_Discard ) ) )
	{
		OnShop::log( i_pMemento, "Shop\tdiscard-short\t%s\tlen=%d",
					 i_pMemento->GetUserNo().GetCSTR(), i_pPacket->GetLength() );
		return;
	}

	I::CQ_Discard * pReq	= static_cast< I::CQ_Discard * >( i_pPacket );

	char					szClass2[ 3 ];
	szClass2[ 0 ]			= pReq->m_cClass2[ 0 ];
	szClass2[ 1 ]			= pReq->m_cClass2[ 1 ];
	szClass2[ 2 ]			= '\0';

	OnShop::log( i_pMemento, "Shop\tdiscard\t%s\t%c|%s|%d",
				 i_pMemento->GetUserNo().GetCSTR(),
				 pReq->m_cClass1, szClass2, pReq->m_wIndex );

	OnShop::requestDiscard( i_pMemento, pReq->m_cClass1, szClass2, pReq->m_wIndex );
}

void
OnShop::onBuy( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				I = ::Packet::Service::Item;

	if( i_pPacket->GetLength() < static_cast< SHORT >( sizeof( I::CQ_Buy ) ) )
	{
		OnShop::log( i_pMemento, "Shop\tbuy-short\t%s\tlen=%d",
					 i_pMemento->GetUserNo().GetCSTR(), i_pPacket->GetLength() );
		return;
	}

	I::CQ_Buy * pReq		= static_cast< I::CQ_Buy * >( i_pPacket );

	char					szClass2[ 3 ];
	szClass2[ 0 ]			= pReq->m_cClass2[ 0 ];
	szClass2[ 1 ]			= pReq->m_cClass2[ 1 ];
	szClass2[ 2 ]			= '\0';

	OnShop::log( i_pMemento, "Shop\tbuy\t%s\t%c|%s|%d\tperiod=%d\tprice=%d\tdefault=%c\tdisplay=%c\tcash=%c",
				 i_pMemento->GetUserNo().GetCSTR(),
				 pReq->m_cClass1, szClass2, pReq->m_wIndex,
				 pReq->m_dwPeriod, pReq->m_dwPrice,
				 pReq->m_cDefault, pReq->m_cDisplay, pReq->m_cCash );

	// the price in the request is the client's claim; the price that is charged
	// is the catalogue's, looked up inside SP_GM_SHOP_BUY
	OnShop::requestBuy( i_pMemento, pReq->m_cClass1, szClass2, pReq->m_wIndex, static_cast< int >( pReq->m_dwPeriod ) );
}

void
OnShop::requestState( Memento * i_pMemento )
{
	typedef					Query::Shop
							SHOP;

	try
	{
		INT					nRtn	= -99;
		INT64				nMoney	= 0;
		INT					nYear	= 0;
		INT					nMonth	= 0;
		INT					nDate	= 0;
		INT					nHour	= 0;
		INT					nMin	= 0;

		IQUERY * pQuery			= IQUERY::IFACTORY()->Create( SHOP::E_CODE::REQ_STATE );

		pQuery->GetLog().Printf( "%s\tshop-state\r\n", i_pMemento->GetUserNo().GetCSTR() );

		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GM_SHOP_STATE_R" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 12 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_shop_table" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_inven_table" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_user_money" ), nMoney, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_srv_year" ), nYear, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_srv_month" ), nMonth, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_srv_date" ), nDate, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_srv_hour" ), nHour, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_srv_min" ), nMin, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), nRtn, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( _com_error &e )
	{
		::_bstr_t clsSource( e.Source() );
		::_bstr_t clsDetail( e.Description() );

		OnShop::log( i_pMemento, "Shop\t[REQ_ERR] %s %s",
					 static_cast< CHAR * >( clsSource ),
					 static_cast< CHAR * >( clsDetail ) );
	}
	catch( ... )
	{
		OnShop::log( i_pMemento, "Shop\t[REQ_ERR] unknown" );
	}
}

void
OnShop::requestBuy( Memento * i_pMemento, char i_cClass1, const char * i_szClass2, int i_nIndex, int i_nPeriod )
{
	typedef					Query::Shop
							SHOP;

	PendingBuy * pPending	= findPending( i_pMemento->GetPlayer()->GetIndex(), TRUE );
	if( pPending == NULL )
	{
		OnShop::log( i_pMemento, "Shop\tbuy-busy\t%s", i_pMemento->GetUserNo().GetCSTR() );
		return;
	}
	pPending->cClass1		= i_cClass1;
	pPending->szClass2[ 0 ]	= i_szClass2[ 0 ];
	pPending->szClass2[ 1 ]	= i_szClass2[ 1 ];
	pPending->szClass2[ 2 ]	= '\0';
	pPending->wIndex		= static_cast< unsigned short >( i_nIndex );
	pPending->nPeriod		= i_nPeriod;

	try
	{
		INT					nRtn	= -99;
		INT64				nMoney	= 0;
		INT					nYear	= 0;
		INT					nMonth	= 0;
		INT					nDate	= 0;
		INT					nHour	= 0;

		IQUERY * pQuery			= IQUERY::IFACTORY()->Create( SHOP::E_CODE::REQ_BUY );

		pQuery->GetLog().Printf( "%s\tshop-buy\t%s\t%d\t%d\r\n",
								 i_pMemento->GetUserNo().GetCSTR(),
								 i_szClass2, i_nIndex, i_nPeriod );

		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GM_SHOP_BUY" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 12 );
		// the CHAR overload of Build is not used anywhere else in this server and
		// throws inside ADO, so a one-character string is what goes out
		char szClass1[ 2 ];
		szClass1[ 0 ] = pPending->cClass1;
		szClass1[ 1 ] = '\0';

		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_class1" ), STRING( szClass1 ), TRUE, 1 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_class2" ), STRING( pPending->szClass2 ), TRUE, 2 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_item_index" ), i_nIndex, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_period" ), i_nPeriod, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_user_money" ), nMoney, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_exp_year" ), nYear, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_exp_month" ), nMonth, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_exp_date" ), nDate, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_exp_hour" ), nHour, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), nRtn, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		pPending->bUsed		= FALSE;
		OnShop::log( i_pMemento, "Shop\t[REQ_ERR] buy" );
	}
}

void
OnShop::onStateResponse( Memento * i_pMemento, IQUERY * i_pQuery )
{
	INT						nRtn	= -99;
	INT64					nMoney	= 0;
	INT						nYear	= 0;
	INT						nMonth	= 0;
	INT						nDate	= 0;
	INT						nHour	= 0;
	INT						nMin	= 0;

	s_szShopTable[ 0 ]		= '\0';
	s_szInvenTable[ 0 ]		= '\0';

	try
	{
		nRtn				= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_sp_rtn" ) );
		if( nRtn == 0 )
		{
			copyTable( s_szShopTable, s_nMaxShopTable,
					   IQUERY::IRESPONSER()->ReadRawString( i_pQuery, STRING( "@o_shop_table" ) ) );
			copyTable( s_szInvenTable, s_nMaxInvenTable,
					   IQUERY::IRESPONSER()->ReadRawString( i_pQuery, STRING( "@o_inven_table" ) ) );
			nMoney			= IQUERY::IRESPONSER()->ReadInt64( i_pQuery, STRING( "@o_user_money" ) );
			nYear			= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_srv_year" ) );
			nMonth			= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_srv_month" ) );
			nDate			= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_srv_date" ) );
			nHour			= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_srv_hour" ) );
			nMin			= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_srv_min" ) );

			s_nClockYear	= nYear;
			s_nClockMonth	= nMonth;
			s_nClockDate	= nDate;
			s_nClockHour	= nHour;
			s_nClockMinute	= nMin;
		}
	}
	catch( ... )
	{
		nRtn				= -99;
	}

	if( i_pQuery->GetResult() == IQUERY::E_RESULT::FAIL )
	{
		nRtn				= -99;
	}

	OnShop::log( i_pMemento, "Shop\tstate\t%s\trtn=%d\tshop=%d\tinven=%d\tmoney=%I64d\tclock=%d-%02d-%02d %02d:%02d",
				 i_pMemento->GetUserNo().GetCSTR(),
				 nRtn,
				 static_cast< int >( strlen( s_szShopTable ) ),
				 static_cast< int >( strlen( s_szInvenTable ) ),
				 nMoney, nYear, nMonth, nDate, nHour, nMin );

	if( nRtn != 0 )
	{
		s_bInvenOnly		= FALSE;
		return;
	}

	if( s_bInvenOnly == TRUE )
	{
		s_bInvenOnly		= FALSE;
		OnShop::castInventory( i_pMemento );
		OnShop::requestEquipped( i_pMemento );
		return;
	}

	OnShop::castShopTable( i_pMemento );
}

void
OnShop::castShopTable( Memento * i_pMemento )
{
	namespace				I = ::Packet::Service::Item;

	// 701 first: 702's handler waits for the catalogue and does nothing while
	// the item count is zero
	s_stShop.SetCommand( I::SN_Shop::s_nCode );
	s_stShop.SetTable( s_szShopTable );
	ICASTER()->Cast( i_pMemento->GetPlayer(), & s_stShop );

	I::SN_EnterShop * pEnter	= ::Packet::Builder::Build< I::SN_EnterShop >();
	ICASTER()->Cast( i_pMemento->GetPlayer(), pEnter );

	OnShop::castInventory( i_pMemento );

	// the equipped set comes from GM_EQUIP, one more round trip: without it the
	// client draws every slot empty until the player equips something in this
	// session, which is what made equip vanish when the screen was reopened
	OnShop::requestEquipped( i_pMemento );
}

void
OnShop::castInventory( Memento * i_pMemento )
{
	namespace				I = ::Packet::Service::Item;

	//
	// The rows are class1|class2|itemIndex|year|month|day|hour|daysLeft with a
	// CR after each, built by SP_GM_SHOP_STATE_R.
	//
	int						nRows	= 0;
	int						i;
	for( i = 0; s_szInvenTable[ i ] != '\0'; i++ )
	{
		if( s_szInvenTable[ i ] == '\r' )
		{
			nRows++;
		}
	}

	I::SN_Inven * pInven	= ::Packet::Builder::Build< I::SN_Inven >();
	pInven->m_nCount		= static_cast< short >( nRows );
	pInven->m_byYear		= static_cast< unsigned char >( s_nClockYear - 2000 );
	pInven->m_byMonth		= static_cast< unsigned char >( s_nClockMonth );
	pInven->m_byDay			= static_cast< unsigned char >( s_nClockDate );
	pInven->m_byHour		= static_cast< unsigned char >( s_nClockHour );
	pInven->m_byMinute		= static_cast< unsigned char >( s_nClockMinute );
	ICASTER()->Cast( i_pMemento->GetPlayer(), pInven );

	const char *			p		= s_szInvenTable;
	while( *p != '\0' )
	{
		char				szRow[ 128 ];
		int					n		= 0;
		while( *p != '\0' && *p != '\r' && n < 127 )
		{
			szRow[ n++ ]	= *p++;
		}
		szRow[ n ]			= '\0';
		if( *p == '\r' )
		{
			p++;
		}
		if( n == 0 )
		{
			continue;
		}

		char *				aTok[ 8 ];
		int					nTok	= 0;
		char *				pTok	= szRow;
		aTok[ nTok++ ]		= pTok;
		while( *pTok != '\0' )
		{
			if( *pTok == '|' )
			{
				*pTok		= '\0';
				if( nTok < 8 )
				{
					aTok[ nTok++ ] = pTok + 1;
				}
			}
			pTok++;
		}
		if( nTok < 8 )
		{
			continue;
		}

		I::SN_AddItem * pRow	= ::Packet::Builder::Build< I::SN_AddItem >();
		pRow->m_cClass1			= aTok[ 0 ][ 0 ];
		pRow->m_cClass2			= aTok[ 1 ][ 0 ];
		pRow->m_cClass3			= aTok[ 1 ][ 1 ];
		pRow->m_byPad1			= 0;
		pRow->m_wIndex			= static_cast< unsigned short >( atoi( aTok[ 2 ] ) );
		pRow->m_byYear			= static_cast< unsigned char >( atoi( aTok[ 3 ] ) - 2000 );
		pRow->m_byMonth			= static_cast< unsigned char >( atoi( aTok[ 4 ] ) );
		pRow->m_byDay			= static_cast< unsigned char >( atoi( aTok[ 5 ] ) );
		pRow->m_byHour			= static_cast< unsigned char >( atoi( aTok[ 6 ] ) );
		pRow->m_byPad2			= 0;
		pRow->m_byPad3			= 0;
		pRow->m_dwDays			= static_cast< unsigned int >( atoi( aTok[ 7 ] ) );
		pRow->m_byFlag			= 0;
		ICASTER()->Cast( i_pMemento->GetPlayer(), pRow );
	}

	OnShop::log( i_pMemento, "Shop\tinven\t%s\trows=%d", i_pMemento->GetUserNo().GetCSTR(), nRows );
}

void
OnShop::onBuyResponse( Memento * i_pMemento, IQUERY * i_pQuery )
{
	namespace				I = ::Packet::Service::Item;

	INT						nRtn	= -99;
	INT64					nMoney	= 0;

	try
	{
		nRtn				= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_sp_rtn" ) );
		if( nRtn == 0 )
		{
			nMoney			= IQUERY::IRESPONSER()->ReadInt64( i_pQuery, STRING( "@o_user_money" ) );
		}
	}
	catch( ... )
	{
		nRtn				= -99;
	}

	if( i_pQuery->GetResult() == IQUERY::E_RESULT::FAIL )
	{
		nRtn				= -99;
	}

	PendingBuy * pPending	= findPending( i_pMemento->GetPlayer()->GetIndex(), FALSE );
	if( pPending != NULL )
	{
		pPending->bUsed		= FALSE;
	}

	unsigned char			byResult = static_cast< unsigned char >( I::SA_Buy::E_RESULT::FAIL_DB2 );

	switch( nRtn )
	{
	case 0 :
		byResult			= static_cast< unsigned char >( I::SA_Buy::E_RESULT::SUCCESS );
		break;

	case -1 :
		byResult			= static_cast< unsigned char >( I::SA_Buy::E_RESULT::FAIL_NOT_EXIST );
		break;

	case -2 :
		byResult			= static_cast< unsigned char >( I::SA_Buy::E_RESULT::FAIL_OWN );
		break;

	case -4 :
		byResult			= static_cast< unsigned char >( I::SA_Buy::E_RESULT::FAIL_DEFICIT );
		break;

	case -3 :
		byResult			= static_cast< unsigned char >( I::SA_Buy::E_RESULT::FAIL_DB1 );
		break;

	default :
		byResult			= static_cast< unsigned char >( I::SA_Buy::E_RESULT::FAIL_DB2 );
		break;
	}

	if( byResult == static_cast< unsigned char >( I::SA_Buy::E_RESULT::SUCCESS ) )
	{
		i_pMemento->GetPlayer()->GetResult()->GetTotalResult()->m_llMoney = nMoney;
	}

	I::SA_Buy * pAck		= ::Packet::Builder::Build< I::SA_Buy >();
	pAck->m_byResult		= byResult;
	pAck->m_abPad[ 0 ]		= 0;
	pAck->m_abPad[ 1 ]		= 0;
	pAck->m_abPad[ 2 ]		= 0;
	pAck->m_llMoney			= i_pMemento->GetPlayer()->GetResult()->GetTotalResult()->m_llMoney;
	pAck->m_llCash			= 0;
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );

	OnShop::log( i_pMemento, "Shop\tbuy-db\t%s\trtn=%d\tresult=%d\tmoney=%I64d",
				 i_pMemento->GetUserNo().GetCSTR(),
				 nRtn, byResult,
				 i_pMemento->GetPlayer()->GetResult()->GetTotalResult()->m_llMoney );
}

void
OnShop::requestDiscard( Memento * i_pMemento, char i_cClass1, const char * i_szClass2, int i_nIndex )
{
	typedef					Query::Shop
							SHOP;

	PendingBuy * pPending	= findPending( i_pMemento->GetPlayer()->GetIndex(), TRUE );
	if( pPending == NULL )
	{
		OnShop::log( i_pMemento, "Shop\tdiscard-busy\t%s", i_pMemento->GetUserNo().GetCSTR() );
		return;
	}
	pPending->cClass1		= i_cClass1;
	pPending->szClass2[ 0 ]	= i_szClass2[ 0 ];
	pPending->szClass2[ 1 ]	= i_szClass2[ 1 ];
	pPending->szClass2[ 2 ]	= '\0';
	pPending->wIndex		= static_cast< unsigned short >( i_nIndex );
	pPending->nPeriod		= 0;

	try
	{
		INT					nRtn	= -99;

		char				szClass1[ 2 ];
		szClass1[ 0 ]		= i_cClass1;
		szClass1[ 1 ]		= '\0';

		IQUERY * pQuery			= IQUERY::IFACTORY()->Create( SHOP::E_CODE::REQ_DISCARD );

		pQuery->GetLog().Printf( "%s\tshop-discard\t%s\t%d\r\n",
								 i_pMemento->GetUserNo().GetCSTR(),
								 i_szClass2, i_nIndex );

		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GM_ITEM_DISCARD" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 12 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_class1" ), STRING( szClass1 ), TRUE, 1 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_class2" ), STRING( pPending->szClass2 ), TRUE, 2 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_item_index" ), i_nIndex, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), nRtn, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		pPending->bUsed		= FALSE;
		OnShop::log( i_pMemento, "Shop\t[REQ_ERR] discard" );
	}
}

void
OnShop::onDiscardResponse( Memento * i_pMemento, IQUERY * i_pQuery )
{
	namespace				I = ::Packet::Service::Item;

	INT						nRtn	= -99;

	try
	{
		nRtn				= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_sp_rtn" ) );
	}
	catch( ... )
	{
		nRtn				= -99;
	}

	if( i_pQuery->GetResult() == IQUERY::E_RESULT::FAIL )
	{
		nRtn				= -99;
	}

	PendingBuy * pPending	= findPending( i_pMemento->GetPlayer()->GetIndex(), FALSE );

	unsigned char			byResult = 2;
	if( nRtn == 0 )
	{
		byResult			= 0;
	}
	else if( nRtn == -1 )
	{
		byResult			= 1;
	}

	I::SA_Discard * pAck	= ::Packet::Builder::Build< I::SA_Discard >();
	pAck->m_byResult		= byResult;
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );

	if( byResult == 0 && pPending != NULL )
	{
		I::SN_RemoveItem * pRemove	= ::Packet::Builder::Build< I::SN_RemoveItem >();
		pRemove->m_cClass1			= pPending->cClass1;
		pRemove->m_cClass2			= pPending->szClass2[ 0 ];
		pRemove->m_cClass3			= pPending->szClass2[ 1 ];
		pRemove->m_byPad			= 0;
		pRemove->m_wIndex			= pPending->wIndex;
		ICASTER()->Cast( i_pMemento->GetPlayer(), pRemove );
	}

	if( pPending != NULL )
	{
		pPending->bUsed		= FALSE;
	}

	OnShop::log( i_pMemento, "Shop\tdiscard-db\t%s\trtn=%d\tresult=%d",
				 i_pMemento->GetUserNo().GetCSTR(), nRtn, byResult );
}

//
// CS_Inven (706): the client opened the inventory screen.
//
void
OnShop::onInven( Memento * i_pMemento, PACKET * i_pPacket )
{
	OnShop::log( i_pMemento, "Shop\tinven\t%s\tlen=%d",
				 i_pMemento->GetUserNo().GetCSTR(), i_pPacket->GetLength() );

	// the body is not read: the screen flag in it is not measurable from the
	// client modules shipped here, and the answer is the same either way
	s_bInvenOnly			= TRUE;
	OnShop::requestState( i_pMemento );
}

//
// CQ_AddEquipment (715).
//
void
OnShop::onEquip( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				I = ::Packet::Service::Item;

	if( i_pPacket->GetLength() < static_cast< SHORT >( sizeof( I::CQ_AddEquipment ) ) )
	{
		OnShop::log( i_pMemento, "Shop\tequip-short\t%s\tlen=%d",
					 i_pMemento->GetUserNo().GetCSTR(), i_pPacket->GetLength() );
		return;
	}

	I::CQ_AddEquipment * pReq	= static_cast< I::CQ_AddEquipment * >( i_pPacket );

	char					szClass2[ 3 ];
	szClass2[ 0 ]			= pReq->m_cClass2;
	szClass2[ 1 ]			= pReq->m_cClass3;
	szClass2[ 2 ]			= '\0';

	OnShop::log( i_pMemento, "Shop\tequip\t%s\tslot=%d\t%c|%s|%d",
				 i_pMemento->GetUserNo().GetCSTR(),
				 pReq->m_byIndex, pReq->m_cClass1, szClass2, pReq->m_wIndex );

	OnShop::requestEquip( i_pMemento, pReq->m_cClass1, szClass2, pReq->m_wIndex, pReq->m_byIndex );
}

//
// CQ_RemoveEquipment (717). The shipped client never sends it; it is handled
// so the namespace is complete, and it is the only way to prove the unequip
// path until a client calls it.
//
void
OnShop::onUnequip( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				I = ::Packet::Service::Item;

	if( i_pPacket->GetLength() < static_cast< SHORT >( sizeof( I::CQ_RemoveEquipment ) ) )
	{
		OnShop::log( i_pMemento, "Shop\tunequip-short\t%s\tlen=%d",
					 i_pMemento->GetUserNo().GetCSTR(), i_pPacket->GetLength() );
		return;
	}

	I::CQ_RemoveEquipment * pReq	= static_cast< I::CQ_RemoveEquipment * >( i_pPacket );

	OnShop::log( i_pMemento, "Shop\tunequip\t%s\tslot=%d",
				 i_pMemento->GetUserNo().GetCSTR(), pReq->m_byIndex );

	OnShop::requestUnequip( i_pMemento, pReq->m_byIndex );
}

void
OnShop::requestEquip( Memento * i_pMemento, char i_cClass1, const char * i_szClass2, int i_nIndex, int i_nSlot )
{
	typedef					Query::Shop
							SHOP;

	PendingBuy * pPending	= findPending( i_pMemento->GetPlayer()->GetIndex(), TRUE );
	if( pPending == NULL )
	{
		OnShop::log( i_pMemento, "Shop\tequip-busy\t%s", i_pMemento->GetUserNo().GetCSTR() );
		return;
	}
	pPending->cClass1		= i_cClass1;
	pPending->szClass2[ 0 ]	= i_szClass2[ 0 ];
	pPending->szClass2[ 1 ]	= i_szClass2[ 1 ];
	pPending->szClass2[ 2 ]	= '\0';
	pPending->wIndex		= static_cast< unsigned short >( i_nIndex );
	pPending->nPeriod		= 0;
	pPending->bySlot		= static_cast< unsigned char >( i_nSlot );

	try
	{
		INT					nRtn	= -99;

		char				szClass1[ 2 ];
		szClass1[ 0 ]		= i_cClass1;
		szClass1[ 1 ]		= '\0';

		IQUERY * pQuery			= IQUERY::IFACTORY()->Create( SHOP::E_CODE::REQ_EQUIP );

		pQuery->GetLog().Printf( "%s\tshop-equip\t%s\t%d\tslot=%d\r\n",
								 i_pMemento->GetUserNo().GetCSTR(),
								 i_szClass2, i_nIndex, i_nSlot );

		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GM_ITEM_EQUIP_C" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 12 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_class1" ), STRING( szClass1 ), TRUE, 1 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_class2" ), STRING( pPending->szClass2 ), TRUE, 2 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_item_index" ), i_nIndex, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_slot_no" ), i_nSlot, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), nRtn, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		pPending->bUsed		= FALSE;
		OnShop::log( i_pMemento, "Shop\t[REQ_ERR] equip" );
	}
}

void
OnShop::requestUnequip( Memento * i_pMemento, int i_nSlot )
{
	typedef					Query::Shop
							SHOP;

	PendingBuy * pPending	= findPending( i_pMemento->GetPlayer()->GetIndex(), TRUE );
	if( pPending == NULL )
	{
		OnShop::log( i_pMemento, "Shop\tunequip-busy\t%s", i_pMemento->GetUserNo().GetCSTR() );
		return;
	}
	pPending->bySlot		= static_cast< unsigned char >( i_nSlot );
	pPending->wIndex		= 0;

	try
	{
		INT					nRtn	= -99;

		IQUERY * pQuery			= IQUERY::IFACTORY()->Create( SHOP::E_CODE::REQ_UNEQUIP );

		pQuery->GetLog().Printf( "%s\tshop-unequip\tslot=%d\r\n",
								 i_pMemento->GetUserNo().GetCSTR(), i_nSlot );

		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GM_ITEM_EQUIP_D" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 12 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_slot_no" ), i_nSlot, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), nRtn, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		OnShop::log( i_pMemento, "Shop\t[REQ_ERR] unequip" );
	}
}

void
OnShop::requestEquipped( Memento * i_pMemento )
{
	typedef					Query::Shop
							SHOP;

	try
	{
		INT					nRtn	= -99;

		IQUERY * pQuery			= IQUERY::IFACTORY()->Create( SHOP::E_CODE::REQ_EQUIPPED );

		pQuery->GetLog().Printf( "%s\tshop-equipped\r\n", i_pMemento->GetUserNo().GetCSTR() );

		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GM_ITEM_EQUIP_R" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 12 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_equip_table" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), nRtn, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		OnShop::log( i_pMemento, "Shop\t[REQ_ERR] equipped" );
	}
}

void
OnShop::onEquipResponse( Memento * i_pMemento, IQUERY * i_pQuery )
{
	namespace				I = ::Packet::Service::Item;

	INT						nRtn	= -99;

	try
	{
		nRtn				= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_sp_rtn" ) );
	}
	catch( ... )
	{
		nRtn				= -99;
	}

	if( i_pQuery->GetResult() == IQUERY::E_RESULT::FAIL )
	{
		nRtn				= -99;
	}

	PendingBuy * pPending	= findPending( i_pMemento->GetPlayer()->GetIndex(), FALSE );

	unsigned char			byResult = static_cast< unsigned char >( I::SA_AddEquipment::E_RESULT::FAIL_WRONG_INDEX );
	if( nRtn == 0 )
	{
		byResult			= static_cast< unsigned char >( I::SA_AddEquipment::E_RESULT::SUCCESS );
	}
	else if( nRtn == -1 )
	{
		byResult			= static_cast< unsigned char >( I::SA_AddEquipment::E_RESULT::FAIL_NO_INVEN );
	}

	I::SA_AddEquipment * pAck	= ::Packet::Builder::Build< I::SA_AddEquipment >();
	pAck->m_byResult			= byResult;
	pAck->m_byIndex				= ( pPending != NULL ) ? pPending->bySlot : 0;
	pAck->m_wCode				= ( pPending != NULL ) ? pPending->wIndex : 0;
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );

	OnShop::log( i_pMemento, "Shop\tequip-db\t%s\trtn=%d\tresult=%d\tslot=%d",
				 i_pMemento->GetUserNo().GetCSTR(), nRtn, byResult, pAck->m_byIndex );

	if( pPending != NULL )
	{
		pPending->bUsed		= FALSE;
	}

	// the answer only carries one slot; the set the client draws comes from
	// SN_Equipment, so a successful equip is followed by the set as the
	// database now holds it
	if( byResult == static_cast< unsigned char >( I::SA_AddEquipment::E_RESULT::SUCCESS ) )
	{
		OnShop::requestEquipped( i_pMemento );
	}
}

void
OnShop::onUnequipResponse( Memento * i_pMemento, IQUERY * i_pQuery )
{
	namespace				I = ::Packet::Service::Item;

	INT						nRtn	= -99;

	try
	{
		nRtn				= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_sp_rtn" ) );
	}
	catch( ... )
	{
		nRtn				= -99;
	}

	if( i_pQuery->GetResult() == IQUERY::E_RESULT::FAIL )
	{
		nRtn				= -99;
	}

	PendingBuy * pPending	= findPending( i_pMemento->GetPlayer()->GetIndex(), FALSE );

	unsigned char			byResult = static_cast< unsigned char >( I::SA_RemoveEquipment::E_RESULT::FAIL_DB );
	if( nRtn == 0 )
	{
		byResult			= static_cast< unsigned char >( I::SA_RemoveEquipment::E_RESULT::SUCCESS );
	}
	else if( nRtn == -1 )
	{
		byResult			= static_cast< unsigned char >( I::SA_RemoveEquipment::E_RESULT::FAIL_NOT_EQUIPPED );
	}

	I::SA_RemoveEquipment * pAck	= ::Packet::Builder::Build< I::SA_RemoveEquipment >();
	pAck->m_byResult				= byResult;
	pAck->m_byIndex					= ( pPending != NULL ) ? pPending->bySlot : 0;
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );

	OnShop::log( i_pMemento, "Shop\tunequip-db\t%s\trtn=%d\tresult=%d\tslot=%d",
				 i_pMemento->GetUserNo().GetCSTR(), nRtn, byResult, pAck->m_byIndex );

	if( pPending != NULL )
	{
		pPending->bUsed		= FALSE;
	}

	if( byResult == static_cast< unsigned char >( I::SA_RemoveEquipment::E_RESULT::SUCCESS ) )
	{
		OnShop::requestEquipped( i_pMemento );
	}
}

//
// The set comes back as one row per equipped slot, "slot|item index" with a
// CR after each, the same shape the shop and inventory tables use.
//
void
OnShop::onEquippedResponse( Memento * i_pMemento, IQUERY * i_pQuery )
{
	INT						nRtn	= -99;
	char					szTable[ 1024 ];

	szTable[ 0 ]			= '\0';

	try
	{
		nRtn				= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_sp_rtn" ) );
		if( nRtn == 0 )
		{
			copyTable( szTable, sizeof( szTable ),
					   IQUERY::IRESPONSER()->ReadRawString( i_pQuery, STRING( "@o_equip_table" ) ) );
		}
	}
	catch( ... )
	{
		nRtn				= -99;
	}

	if( i_pQuery->GetResult() == IQUERY::E_RESULT::FAIL )
	{
		nRtn				= -99;
	}

	OnShop::log( i_pMemento, "Shop\tequipped\t%s\trtn=%d\trows=%d\t%s",
				 i_pMemento->GetUserNo().GetCSTR(), nRtn,
				 static_cast< int >( strlen( szTable ) ), szTable );

	if( nRtn != 0 )
	{
		return;
	}

	int i;
	for( i = 0; i < 12; i++ )
	{
		s_nEquipCode[ i ]	= -1;
	}

	const char * p			= szTable;
	while( * p != '\0' )
	{
		int					nSlot	= atoi( p );
		const char *	pBar	= strchr( p, '|' );
		if( pBar != NULL && nSlot >= 0 && nSlot < 12 )
		{
			s_nEquipCode[ nSlot ]	= atoi( pBar + 1 );
		}
		const char * pCr	= strchr( p, '\r' );
		if( pCr == NULL )
		{
			break;
		}
		p					= pCr + 1;
	}

	OnShop::castEquipment( i_pMemento );
}

//
// SN_Equipment (713). Twelve slots, the item index in each as a word, 0xFFFF
// for an empty one. The sentinel is inferred: the codes are words now and item
// index 0 is a real item in this catalogue, so empty cannot be 0 or 0x0000.
//
void
OnShop::castEquipment( Memento * i_pMemento )
{
	namespace				I = ::Packet::Service::Item;

	I::SN_Equipment * pEquip	= ::Packet::Builder::Build< I::SN_Equipment >();
	pEquip->m_byCount			= 12;
	pEquip->m_byPad				= 0;

	int i;
	for( i = 0; i < 12; i++ )
	{
		pEquip->m_wCode[ i ]	= ( s_nEquipCode[ i ] < 0 )
								? 0xFFFF
								: static_cast< unsigned short >( s_nEquipCode[ i ] );
	}

	ICASTER()->Cast( i_pMemento->GetPlayer(), pEquip );
}

void
OnShop::log( Memento * i_pMemento, const char * i_szFormat, ... )
{
	char					szBuffer[ 512 ];
	va_list					args;

	va_start( args, i_szFormat );
	_vsnprintf_s( szBuffer, sizeof( szBuffer ), _TRUNCATE, i_szFormat, args );
	va_end( args );

	STRING					strLog;
	strLog.Printf( "%s\r\n", szBuffer );
	::Dispatcher::ICONSOLE()->Write( strLog );
}

} /* CommonProcess */
} /* State */				} /* Player */				} /* GameServer */
