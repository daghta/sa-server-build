#include "StdAfx.h"

#include "./Lobby.h"
#include "./Ready.h"
#include "../Buff/BuffRoom.h"
#include "../Fin.h"
#include "../CommonProcess/OnWhisper.h"
#include "../CommonProcess/OnFind.h"
#include "../../../IChannel.h"
#include "../../../IServer.h"
#include "../../../IPlayer.h"
#include "../../../IRoom.h"
#include "../../../ICaster.h"
#include "../../../ILog.h"
#include "../../../Player/IResult.h"

#include "../../../../Dispatcher/ITime.h"
#include "../../../../Share/Packet/Builder.h"
#include "../../../../Share/Packet/Service/Player.h"
#include "../../../../Share/Packet/Service/Room.h"
#include "../../../../Share/Packet/Service/Channel.h"
#include "../../../../Dispatcher/IConsole.h"
#include "./ShopPacket.h"
#include "./ShopList.h"

#include <time.h>
#include "./ClanPacket.h"
#include "./ClanMgr.h"
#include "../../../../Dispatcher/IQuery.h"
#include "../../../Query.h"

namespace GameServer {		namespace Player {			namespace State {
namespace Login {

Lobby::Lobby()
{
	this->install();
}

Lobby::~Lobby()
{
	this->uninstall();
}

CBOOL
Lobby::OnPacket( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				R = ::Packet::Service::Room;
	namespace				C = ::Packet::Service::Channel;
	namespace				P = ::Packet::Service::Player;
	switch( i_pPacket->GetCommand() )
	{
	case C::CN_Away::s_nCode :
		this->onAwayChannel( i_pMemento );
		break;

	case C::CQ_QuickJoin::s_nCode :
		this->onQuickChannel( i_pMemento, i_pPacket );
		break;

	case R::CQ_Join::s_nCode :
		this->onJoinRoom( i_pMemento, i_pPacket );
		break;

	case R::CQ_QuickJoin::s_nCode :
		this->onQuickJoinRoom( i_pMemento, i_pPacket );
		break;

	case R::CQ_Create::s_nCode :
		this->onCreateRoom( i_pMemento, i_pPacket );
		break;

	case P::CQ_Find::s_nCode :
		CommonProcess::OnFind::Execute( i_pMemento, i_pPacket );
		break;

	case R::NN_Chat::s_nCode :
		this->onChat( i_pMemento, i_pPacket );
		break;

	case P::NN_Whisper::s_nCode :
		CommonProcess::OnWhisper::Execute( i_pMemento, i_pPacket );
		break;

	case P::CN_Info::s_nCode :
		this->onInfo( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Item::CN_EnterShop::s_nCode :
		this->onEnterShop( i_pMemento );
		break;

	case ::Packet::Service::Item::CN_ExitShop::s_nCode :
		this->onExitShop( i_pMemento );
		break;

	case ::Packet::Service::Item::CQ_Buy::s_nCode :
		this->onBuy( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Clan::CQ_Chat::s_nCode :
		this->onClanChat( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Clan::CQ_ApplyList::s_nCode :
		this->onClanApplyList( i_pMemento );
		break;

	case ::Packet::Service::Clan::CQ_Reject::s_nCode :
		this->onClanReject( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Clan::CQ_ClanProfile::s_nCode :
		this->onClanProfile( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Clan::CQ_Create::s_nCode :
		this->onClanCreate( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Clan::CQ_Info::s_nCode :
		this->onClanInfo( i_pMemento );
		break;

	case ::Packet::Service::Clan::CQ_MemberList::s_nCode :
		this->onClanMemberList( i_pMemento );
		break;

	case ::Packet::Service::Clan::CQ_Search::s_nCode :
		this->onClanSearch( i_pMemento );
		break;

	case ::Packet::Service::Clan::CQ_Apply::s_nCode :
		this->onClanApply( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Clan::CQ_Approve::s_nCode :
		this->onClanApprove( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Clan::CQ_Leave::s_nCode :
		this->onClanLeave( i_pMemento );
		break;

	case ::Packet::Service::Clan::CQ_Notice::s_nCode :
		this->onClanNotice( i_pMemento, i_pPacket );
		break;

	default :
		return TRUE;
	}

	return TRUE;
}

//
// ---- shop -----------------------------------------------------------------
// Phase 1: the catalogue comes from Shop.ini, money lives in the player's
// result (memory only for now) and nothing is written to the database yet.
// Phase 2 replaces the money bookkeeping with SP_GM_INVEN_C.
//
static void
setExpireTime( ::LogicObject::Time & o_stTime, int i_nPeriod )
{
	if( i_nPeriod < 1 )
	{
		i_nPeriod			= 1;
	}
	if( i_nPeriod > 3650 )
	{
		i_nPeriod			= 3650;
	}

	time_t					tNow	= time( NULL );
	struct tm				stNow;
	localtime_s( &stNow, &tNow );

	stNow.tm_mday			+= i_nPeriod;
	stNow.tm_isdst			= -1;

	time_t					tExpire	= mktime( &stNow );
	struct tm				stExpire;
	localtime_s( &stExpire, &tExpire );

	o_stTime.m_byYear		= static_cast< unsigned char >( stExpire.tm_year + 1900 - 2000 );
	o_stTime.m_byMonth		= static_cast< unsigned char >( stExpire.tm_mon + 1 );
	o_stTime.m_byDay		= static_cast< unsigned char >( stExpire.tm_mday );
	o_stTime.m_byHour		= static_cast< unsigned char >( stExpire.tm_hour );
}

//
// The client asks for the shop from the lobby button. It needs SN_EnterShop to
// switch to the shop screen at all, and SN_Shop for the catalogue; the list on
// its own leaves the player on the main screen.
//
void
Lobby::onEnterShop( Memento * i_pMemento )
{
	namespace				I = ::Packet::Service::Item;

	ShopList::EnsureLoaded();

	I::SN_EnterShop * pEnter = ::Packet::Builder::Build< I::SN_EnterShop >();
	ICASTER()->Cast( i_pMemento->GetPlayer(), pEnter );

	//
	// A full catalogue does not fit in one SN_Shop: the table is 4096 bytes and
	// a row is up to 27 bytes, so the rows go out in as many packets as it
	// takes, each one starting where the last one stopped. A row is never
	// split, so every packet carries whole rows only. The client clears its
	// list once, on SN_EnterShop above, and adds every packet on top of it.
	//
	static char				s_szShopTable[ ShopList::s_nMaxTable ];
	static I::SN_Shop		s_stShop;

	int						nFrom	= 0;
	int						nRows	= 0;
	int						nChunks	= 0;

	for( ;; )
	{
		int					nSent = ShopList::Build( s_szShopTable, sizeof( s_szShopTable ), nFrom );
		if( nSent <= 0 )
		{
			break;
		}

		//
		// SN_Shop is 4100 bytes and Packet::Builder only has a 1024 byte
		// buffer, so it is built on a static of its own, not through the
		// builder.
		//
		s_stShop.SetCommand( I::SN_Shop::s_nCode );
		s_stShop.SetTable( s_szShopTable );
		ICASTER()->Cast( i_pMemento->GetPlayer(), & s_stShop );

		nFrom	+= nSent;
		nRows	+= nSent;
		nChunks++;

		STRING				strChunk;
		strChunk.Printf( "Shop\tchunk user=%s from=%d rows=%d bytes=%d\r\n",
						 i_pMemento->GetUserNo().GetCSTR(), nFrom - nSent, nSent,
						 (int)strlen( s_szShopTable ) );
		::Dispatcher::ICONSOLE()->Write( strChunk );
	}

	STRING					strLog;
	strLog.Printf( "Shop\tenter user=%s rows=%d chunks=%d error=%s\r\n",
				   i_pMemento->GetUserNo().GetCSTR(), nRows, nChunks, ShopList::GetError() );
	::Dispatcher::ICONSOLE()->Write( strLog );
}

//
// The default weapons have to reach the player without a purchase: the client
// only fills its inventory from SN_AddItem, and SN_AddItem looks the row up in
// the catalogue it got from SN_Shop, so the table goes first, the items second.
// One row marked default = Y in Shop.ini is one weapon handed out; the periods
// of that weapon collapse into a single permanent item.
//
void
Lobby::sendDefaultItems( Memento * i_pMemento )
{
	namespace				I = ::Packet::Service::Item;

	ShopList::EnsureLoaded();

	//
	// The catalogue goes out first, in as many packets as it needs: SN_AddItem
	// below looks its row up in the list this fills, so a row that is not in
	// the client yet would crash it.
	//
	static char				s_szShopTable[ ShopList::s_nMaxTable ];
	static I::SN_Shop		s_stShop;

	int						nRows	= 0;
	int						nChunks	= 0;
	int						nFrom	= 0;

	for( ;; )
	{
		int					nSent = ShopList::Build( s_szShopTable, sizeof( s_szShopTable ), nFrom );
		if( nSent <= 0 )
		{
			break;
		}

		s_stShop.SetCommand( I::SN_Shop::s_nCode );
		s_stShop.SetTable( s_szShopTable );
		ICASTER()->Cast( i_pMemento->GetPlayer(), & s_stShop );

		nFrom	+= nSent;
		nRows	+= nSent;
		nChunks++;
	}

	int						aGiven[ ShopList::s_nMaxRows ];
	int						nGiven = 0;

	for( int i = 0; i < ShopList::GetRowCount(); ++i )
	{
		const ShopList::Row * pRow = & ShopList::s_stRows[ i ];
		if( pRow->bDefault == false ) continue;
		if( pRow->cClass1 != 'w' ) continue;

		bool				bSeen = false;
		for( int k = 0; k < nGiven; ++k )
		{
			if( aGiven[ k ] == pRow->nItemIndex ) { bSeen = true; break; }
		}
		if( bSeen ) continue;

		I::SN_AddItem * pAdd		= ::Packet::Builder::Build< I::SN_AddItem >();
		pAdd->m_stItem.m_cClass1	= pRow->cClass1;
		pAdd->m_stItem.m_stClass2[0]= pRow->szClass2[0];
		pAdd->m_stItem.m_stClass2[1]= pRow->szClass2[1];
		pAdd->m_stItem.m_byCode		= static_cast< unsigned char >( pRow->nItemIndex );

		// a zero time is what the client shows as unlimited
		memset( & pAdd->m_stExpireTime, 0, sizeof( pAdd->m_stExpireTime ) );

		ICASTER()->Cast( i_pMemento->GetPlayer(), pAdd );

		if( nGiven < ShopList::s_nMaxRows ) { aGiven[ nGiven++ ] = pRow->nItemIndex; }
	}

	STRING					strLog;
	strLog.Printf( "Shop\tdefaults user=%s rows=%d chunks=%d given=%d\r\n",
				   i_pMemento->GetUserNo().GetCSTR(), nRows, nChunks, nGiven );
	::Dispatcher::ICONSOLE()->Write( strLog );
}

//
// The player pressed exit. The client stays on the shop screen until this
// arrives, so it goes out even when the shop is empty.
//
void
Lobby::onExitShop( Memento * i_pMemento )
{
	namespace				I = ::Packet::Service::Item;

	::LogicObject::Player::Result * pResult =
		i_pMemento->GetPlayer()->GetResult()->GetTotalResult();

	I::SN_ExitShop * pAck	= ::Packet::Builder::Build< I::SN_ExitShop >();
	pAck->m_byResult		= static_cast< unsigned char >( I::SN_ExitShop::E_RESULT::SUCCESS );
	pAck->m_llRestMoney		= pResult->m_llMoney;
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
}

//
// Purchase. The period the client sends picks the catalogue row, and the row
// carries the price: one row per weapon per period, four periods at most.
//
void
Lobby::onBuy( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				I = ::Packet::Service::Item;

	I::CQ_Buy * pBuy		= static_cast< I::CQ_Buy * >( i_pPacket );

	::LogicObject::Player::Result * pResult =
		i_pMemento->GetPlayer()->GetResult()->GetTotalResult();

	const ShopList::Row * pRow = ShopList::Find( pBuy->m_stItem.m_cClass1,
												 pBuy->m_stItem.m_stClass2,
												 pBuy->m_stItem.m_byCode,
												 pBuy->m_nPeriod );

	unsigned char			byResult = static_cast< unsigned char >( I::SA_Buy::E_RESULT::SUCCESS );

	if( pRow == NULL || pRow->bBuy == false )
	{
		byResult			= static_cast< unsigned char >( I::SA_Buy::E_RESULT::FAIL_NOT_EXIST );
	}
	else if( pRow->nPrice > 0 && pResult->m_llMoney < pRow->nPrice )
	{
		byResult			= static_cast< unsigned char >( I::SA_Buy::E_RESULT::FAIL_DEFICIT );
	}

	if( byResult == static_cast< unsigned char >( I::SA_Buy::E_RESULT::SUCCESS ) )
	{
		pResult->m_llMoney	-= pRow->nPrice;
		if( pResult->m_llMoney < 0 )
		{
			pResult->m_llMoney = 0;
		}
	}

	I::SA_Buy * pAck		= ::Packet::Builder::Build< I::SA_Buy >();
	pAck->m_byResult		= byResult;
	pAck->m_llRestMoney		= pResult->m_llMoney;
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );

	STRING					strLog;
	if( byResult != static_cast< unsigned char >( I::SA_Buy::E_RESULT::SUCCESS ) )
	{
		strLog.Printf( "Shop\tbuy-fail user=%s %c|%c%c|%d period=%d result=%d money=%I64d\r\n",
					   i_pMemento->GetUserNo().GetCSTR(),
					   pBuy->m_stItem.m_cClass1,
					   pBuy->m_stItem.m_stClass2[ 0 ], pBuy->m_stItem.m_stClass2[ 1 ],
					   pBuy->m_stItem.m_byCode, pBuy->m_nPeriod,
					   byResult, pResult->m_llMoney );
		::Dispatcher::ICONSOLE()->Write( strLog );
		return;
	}

	//
	// SA_Buy only moves the money on the client; SN_AddItem is what puts the
	// weapon in the player's list. Both are required.
	//
	I::SN_AddItem * pAdd	= ::Packet::Builder::Build< I::SN_AddItem >();
	pAdd->m_stItem			= pBuy->m_stItem;
	setExpireTime( pAdd->m_stExpireTime, pRow->nPeriod );
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAdd );

	strLog.Printf( "Shop\tbuy user=%s %c|%c%c|%d period=%d price=%d money=%I64d\r\n",
				   i_pMemento->GetUserNo().GetCSTR(),
				   pBuy->m_stItem.m_cClass1,
				   pBuy->m_stItem.m_stClass2[ 0 ], pBuy->m_stItem.m_stClass2[ 1 ],
				   pBuy->m_stItem.m_byCode, pBuy->m_nPeriod,
				   pRow->nPrice, pResult->m_llMoney );
	::Dispatcher::ICONSOLE()->Write( strLog );
}

//
// ---- clan -----------------------------------------------------------------
// Stage 1: the registry lives in memory (ClanMgr.h). The SP_GS_CLAN_* calls
// are written and will be wired next, so a restart clears clans for now.
//
void
Lobby::sendClanResult( Memento * i_pMemento, unsigned char i_byResult )
{
	namespace				C = ::Packet::Service::Clan;

	C::SN_Result * pAck		= ::Packet::Builder::Build< C::SN_Result >();
	pAck->m_byResult		= i_byResult;

	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
}

void
Lobby::onClanCreate( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	namespace				Q = ::GameServer::Query;

	C::CQ_Create * pReq		= static_cast< C::CQ_Create * >( i_pPacket );
	using namespace			::GameServer::Clan;

	if( FindByUser( i_pMemento->GetUserNo().GetCSTR() ) != NULL )
	{
		this->sendClanResult( i_pMemento, 3 );
		return;
	}

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_CREATE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_C" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 20 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_name" ), STRING( pReq->m_strName ), TRUE, 20 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_max" ), (int)s_nMaxMembers, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_cost" ), (int)s_nCreateCost, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_min_level" ), (int)s_nCreateMinLevel, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_clan_no" ), 0, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		this->sendClanResult( i_pMemento, 9 );
	}
}

//
// Clan chat. The text goes to every online member of the sender's clan, in
// whatever room or channel they are in, and nowhere else: a player who is not
// in a clan sends into nothing.
//
void
Lobby::onClanChat( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	using namespace			::GameServer::Clan;

	C::CQ_Chat * pReq		= static_cast< C::CQ_Chat * >( i_pPacket );
	CClan * pClan			= FindByUser( i_pMemento->GetUserNo().GetCSTR() );
	if( pClan == NULL )
	{
		return;
	}

	typedef					String< ::LogicObject::Player::Type::s_nUserNo >
							USERNO;

	for( int i = 0; i < pClan->nCount; i++ )
	{
		USERNO				strUserNo( pClan->stMembers[ i ].szUserNo );
		IPlayer * pTarget	= IPlayer::ICONTAINER()->FindUserNo( strUserNo );
		if( pTarget == NULL )
		{
			continue;
		}

		C::SN_Chat * pNoti	= ::Packet::Builder::Build< C::SN_Chat >();
		pNoti->Set( i_pMemento->GetStock().GetNick(), pReq->GetText() );
		ICASTER()->Cast( pTarget, pNoti );
	}
}

//
// The application list is for the master and the vice master only: they are
// the ones who decide who joins.
//
void
Lobby::onClanApplyList( Memento * i_pMemento )
{
	namespace				Q = ::GameServer::Query;
	using namespace			::GameServer::Clan;

	const char * pUserNo	= i_pMemento->GetUserNo().GetCSTR();
	CClan * pClan			= FindByUser( pUserNo );
	if( pClan == NULL )		{ this->sendClanResult( i_pMemento, 1 ); return; }

	int nRank				= GetRank( pUserNo );
	if( nRank != E_RANK::MASTER && nRank != E_RANK::VICE_MASTER )
	{
		this->sendClanResult( i_pMemento, 5 );
		return;
	}

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_APPLY_LIST );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_APPLY_R" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_clan_no" ), pClan->nClanNo, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		this->sendClanResult( i_pMemento, 9 );
	}
}

void
Lobby::onClanReject( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	namespace				Q = ::GameServer::Query;
	using namespace			::GameServer::Clan;

	C::CQ_Reject * pReq		= static_cast< C::CQ_Reject * >( i_pPacket );
	const char * pUserNo	= i_pMemento->GetUserNo().GetCSTR();

	CClan * pClan			= FindByUser( pUserNo );
	if( pClan == NULL )		{ this->sendClanResult( i_pMemento, 1 ); return; }

	int nRank				= GetRank( pUserNo );
	if( nRank != E_RANK::MASTER && nRank != E_RANK::VICE_MASTER )
	{
		this->sendClanResult( i_pMemento, 5 );
		return;
	}

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_REJECT );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_APPLY_D" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( pReq->m_strUserNo ), TRUE, 20 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		this->sendClanResult( i_pMemento, 9 );
	}
}

void
Lobby::onClanInfo( Memento * i_pMemento )
{
	namespace				Q = ::GameServer::Query;

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_INFO );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_R" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 20 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		this->sendClanResult( i_pMemento, 9 );
	}
}

void
Lobby::onClanMemberList( Memento * i_pMemento )
{
	namespace				Q = ::GameServer::Query;
	using namespace			::GameServer::Clan;

	CClan * pClan			= FindByUser( i_pMemento->GetUserNo().GetCSTR() );
	if( pClan == NULL )		{ this->sendClanResult( i_pMemento, 1 ); return; }

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_MEMBERS );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_MEMBER_R" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_clan_no" ), pClan->nClanNo, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		this->sendClanResult( i_pMemento, 9 );
	}
}

void
Lobby::onClanSearch( Memento * i_pMemento )
{
	namespace				C = ::Packet::Service::Clan;
	using namespace			::GameServer::Clan;

	static char				s_szTable[ 2048 ];
	static C::SN_ClanList	s_stList;

	BuildClanList( s_szTable, sizeof( s_szTable ) );

	s_stList.SetCommand( C::SN_ClanList::s_nCode );
	s_stList.SetTable( s_szTable );
	ICASTER()->Cast( i_pMemento->GetPlayer(), & s_stList );
}

void
Lobby::onClanApply( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	namespace				Q = ::GameServer::Query;
	using namespace			::GameServer::Clan;

	C::CQ_Apply * pReq		= static_cast< C::CQ_Apply * >( i_pPacket );

	if( FindByUser( i_pMemento->GetUserNo().GetCSTR() ) != NULL ) { this->sendClanResult( i_pMemento, 3 ); return; }

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_APPLY );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_APPLY_C" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 20 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_clan_no" ), pReq->m_nClanNo, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		this->sendClanResult( i_pMemento, 9 );
	}
}

void
Lobby::onClanApprove( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	namespace				Q = ::GameServer::Query;
	using namespace			::GameServer::Clan;

	C::CQ_Approve * pReq	= static_cast< C::CQ_Approve * >( i_pPacket );
	const char * pUserNo	= i_pMemento->GetUserNo().GetCSTR();

	CClan * pClan			= FindByUser( pUserNo );
	if( pClan == NULL )						{ this->sendClanResult( i_pMemento, 1 ); return; }

	//
	// Only the master and the vice master decide who joins, per the user's call.
	//
	int nRank				= GetRank( pUserNo );
	if( nRank != E_RANK::MASTER && nRank != E_RANK::VICE_MASTER )
	{
		this->sendClanResult( i_pMemento, 5 );
		return;
	}

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_JOIN );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_MEMBER_I" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( pReq->m_strUserNo ), TRUE, 20 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_clan_no" ), pClan->nClanNo, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_rank" ), (int)E_RANK::MEMBER, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		this->sendClanResult( i_pMemento, 9 );
	}
}

void
Lobby::onClanLeave( Memento * i_pMemento )
{
	namespace				Q = ::GameServer::Query;
	using namespace			::GameServer::Clan;

	const char * pUserNo	= i_pMemento->GetUserNo().GetCSTR();
	CClan * pClan			= FindByUser( pUserNo );
	if( pClan == NULL )		{ this->sendClanResult( i_pMemento, 1 ); return; }

	if( GetRank( pUserNo ) == E_RANK::MASTER )	{ this->sendClanResult( i_pMemento, 8 ); return; }

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_LEAVE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_MEMBER_D" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( pUserNo ), TRUE, 20 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		this->sendClanResult( i_pMemento, 9 );
	}
}

void
Lobby::onClanNotice( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	namespace				Q = ::GameServer::Query;
	using namespace			::GameServer::Clan;

	C::CQ_Notice * pReq		= static_cast< C::CQ_Notice * >( i_pPacket );
	const char * pUserNo	= i_pMemento->GetUserNo().GetCSTR();

	CClan * pClan			= FindByUser( pUserNo );
	if( pClan == NULL )						{ this->sendClanResult( i_pMemento, 1 ); return; }

	int nRank				= GetRank( pUserNo );
	if( nRank != E_RANK::MASTER && nRank != E_RANK::VICE_MASTER )
	{
		this->sendClanResult( i_pMemento, 5 );
		return;
	}

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_NOTICE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_NOTICE_U" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_clan_no" ), pClan->nClanNo, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_notice" ), STRING( pReq->m_strNotice ), TRUE, 200 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		this->sendClanResult( i_pMemento, 9 );
	}
}

//
// The profile window. Any clan member can look at any other member, online or
// not, so the numbers come from the database and not from a live player object.
//
void
Lobby::onClanProfile( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	namespace				Q = ::GameServer::Query;
	using namespace			::GameServer::Clan;

	C::CQ_ClanProfile * pReq	= static_cast< C::CQ_ClanProfile * >( i_pPacket );

	if( pReq->m_strUserNo[ 0 ] == '\0' )	{ this->sendClanResult( i_pMemento, 9 ); return; }

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_PROFILE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_PROFILE_R" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( pReq->m_strUserNo ), TRUE, 20 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 2000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
	}
	catch( ... )
	{
		this->sendClanResult( i_pMemento, 9 );
	}
}

//
// Responses. The query layer hands them back on the player's current state, so
// every clan answer lands here while the player is in the lobby.
//
void
Lobby::OnResponse( Memento * i_pMemento, IQUERY * i_pQuery )
{
	namespace				Q = ::GameServer::Query;
	namespace				C = ::Packet::Service::Clan;
	using namespace			::GameServer::Clan;

	int nRtn				= -99;
	const char * pRows		= NULL;

	try
	{
		nRtn				= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_sp_rtn" ) );
		if( nRtn == 0 )
		{
			pRows			= IQUERY::IRESPONSER()->ReadRawString( i_pQuery, STRING( "@o_result_str" ) );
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

	switch( i_pQuery->GetCode() )
	{
	case Q::Clan::E_CODE::REQ_CREATE :
		{
			if( nRtn == 0 )
			{
				this->sendClanResult( i_pMemento, 0 );
				this->onClanInfo( i_pMemento );
			}
			else if( nRtn == -6 )	this->sendClanResult( i_pMemento, 10 );
			//
			// 11 = rank too low. Only produced when the server passes a non-zero
			// minimum level; the client clan window will map it when it is built.
			//
			else if( nRtn == -7 )	this->sendClanResult( i_pMemento, 11 );
			else if( nRtn == -3 )	this->sendClanResult( i_pMemento, 2 );
			else if( nRtn == -2 )	this->sendClanResult( i_pMemento, 3 );
			else					this->sendClanResult( i_pMemento, 9 );
		}
		break;

	case Q::Clan::E_CODE::REQ_INFO :
		{
			if( nRtn != 0 || pRows == NULL )	{ this->sendClanResult( i_pMemento, 1 ); return; }

			//
			// clanNo|name|leader|notice|mark|maxMember|myRank
			//
			char szWork[ 1024 ];
			CopyStr( szWork, pRows, sizeof( szWork ) );

			char * pTok		= strtok( szWork, "|" );
			if( pTok == NULL ) { this->sendClanResult( i_pMemento, 9 ); return; }
			int nClanNo		= atoi( pTok );
			char * pName	= strtok( NULL, "|" );
			char * pLeader	= strtok( NULL, "|" );
			char * pNotice	= strtok( NULL, "|" );
			char * pMark	= strtok( NULL, "|" );
			char * pMax		= strtok( NULL, "|" );
			char * pRank	= strtok( NULL, "\r" );
			if( pName == NULL || pRank == NULL ) { this->sendClanResult( i_pMemento, 9 ); return; }

			CClan * pClan	= FindByNo( nClanNo );
			if( pClan == NULL )
			{
				pClan		= ::GameServer::Clan::Create( pName, pLeader ? pLeader : "", pLeader ? pLeader : "", pMax ? atoi( pMax ) : s_nMaxMembers );
				if( pClan == NULL ) { this->sendClanResult( i_pMemento, 9 ); return; }
				pClan->nClanNo = nClanNo;
			}
			if( pNotice )	CopyStr( pClan->szNotice, pNotice, s_nNoticeLen );
			if( pMark )		pClan->nMarkIndex = atoi( pMark );

			if( FindMember( pClan, i_pMemento->GetUserNo().GetCSTR() ) == NULL )
			{
				AddMember( pClan, i_pMemento->GetUserNo().GetCSTR(), i_pMemento->GetUserNo().GetCSTR(), atoi( pRank ) );
			}

			static char			s_szInfo[ 512 ];
			static C::SN_Info	s_stInfo;
			BuildInfo( pClan, atoi( pRank ), s_szInfo, sizeof( s_szInfo ) );
			s_stInfo.SetCommand( C::SN_Info::s_nCode );
			s_stInfo.SetTable( s_szInfo );
			ICASTER()->Cast( i_pMemento->GetPlayer(), & s_stInfo );
		}
		break;

	case Q::Clan::E_CODE::REQ_MEMBERS :
		{
			if( nRtn != 0 || pRows == NULL )	{ this->sendClanResult( i_pMemento, 9 ); return; }

			static char				s_szTable[ 4096 ];
			static C::SN_MemberList	s_stList;

			CopyStr( s_szTable, pRows, sizeof( s_szTable ) );
			s_stList.SetCommand( C::SN_MemberList::s_nCode );
			s_stList.SetTable( s_szTable );
			ICASTER()->Cast( i_pMemento->GetPlayer(), & s_stList );
		}
		break;

	case Q::Clan::E_CODE::REQ_PROFILE :
		{
			if( nRtn != 0 || pRows == NULL )	{ this->sendClanResult( i_pMemento, 9 ); return; }

			static char					s_szProfile[ 2048 ];
			static C::SN_ClanProfile	s_stProfile;

			CopyStr( s_szProfile, pRows, sizeof( s_szProfile ) );
			s_stProfile.SetCommand( C::SN_ClanProfile::s_nCode );
			s_stProfile.SetTable( s_szProfile );
			ICASTER()->Cast( i_pMemento->GetPlayer(), & s_stProfile );
		}
		break;

	case Q::Clan::E_CODE::REQ_APPLY_LIST :
		{
			if( nRtn != 0 || pRows == NULL )	{ this->sendClanResult( i_pMemento, 9 ); return; }

			static char				s_szApply[ 4096 ];
			static C::SN_ApplyList	s_stApply;

			CopyStr( s_szApply, pRows, sizeof( s_szApply ) );
			s_stApply.SetCommand( C::SN_ApplyList::s_nCode );
			s_stApply.SetTable( s_szApply );
			ICASTER()->Cast( i_pMemento->GetPlayer(), & s_stApply );
		}
		break;

	case Q::Clan::E_CODE::REQ_REJECT :
		{
			if( nRtn == 0 )
			{
				this->sendClanResult( i_pMemento, 0 );
				this->onClanApplyList( i_pMemento );
			}
			else
			{
				this->sendClanResult( i_pMemento, 9 );
			}
		}
		break;

	case Q::Clan::E_CODE::REQ_JOIN :
		{
			if( nRtn == 0 )				this->sendClanResult( i_pMemento, 0 );
			else if( nRtn == -4 )		this->sendClanResult( i_pMemento, 4 );
			else if( nRtn == -2 )		this->sendClanResult( i_pMemento, 3 );
			else						this->sendClanResult( i_pMemento, 9 );
		}
		break;

	case Q::Clan::E_CODE::REQ_LEAVE :
		{
			if( nRtn == 0 )
			{
				RemoveMember( FindByUser( i_pMemento->GetUserNo().GetCSTR() ), i_pMemento->GetUserNo().GetCSTR() );
				this->sendClanResult( i_pMemento, 0 );
			}
			else						this->sendClanResult( i_pMemento, 9 );
		}
		break;

	case Q::Clan::E_CODE::REQ_NOTICE :
		{
			if( nRtn == 0 )				{ this->sendClanResult( i_pMemento, 0 ); this->onClanInfo( i_pMemento ); }
			else						this->sendClanResult( i_pMemento, 9 );
		}
		break;

	case Q::Clan::E_CODE::REQ_APPLY :
		{
			if( nRtn == 0 )				this->sendClanResult( i_pMemento, 7 );
			else						this->sendClanResult( i_pMemento, 9 );
		}
		break;

	default :
		DEBUG_BREAK;
		break;
	}
}

void
Lobby::OnClose( Memento * i_pMemento )
{
	IChannel * pChannel		= i_pMemento->GetChannel();
	pChannel->GetLobby()->RemovePlayer( i_pMemento->GetPlayer() );
	i_pMemento->SetRoom( NULL );
	i_pMemento->SetChannel( NULL );

	i_pMemento->GetPlayer()->LogoutProcess();
	i_pMemento->SetState( FIN() );
}

inline void
Lobby::onAwayChannel( Memento * i_pMemento )
{
	namespace				C = ::Packet::Service::Channel;

	IChannel * pChannel		= i_pMemento->GetChannel();
	pChannel->GetLobby()->RemovePlayer( i_pMemento->GetPlayer() );
	i_pMemento->SetRoom( NULL );
	i_pMemento->SetChannel( NULL );
	i_pMemento->SetState( READY() );

	C::SN_Info * pInfo		= ::Packet::Builder::Build<C::SN_Info>();
	pInfo->m_byChannelCount	= ISERVER()->GetChannelCount();
	ICASTER()->Cast( i_pMemento->GetPlayer(), pInfo );

	pChannel				= ISERVER()->GetFirstChannel();
	while( pChannel != NULL )
	{
		C::SN_Enter * pNoti		= ::Packet::Builder::Build<C::SN_Enter>();
		pNoti->m_byIndex		= pChannel->GetIndex();
		pNoti->m_nMaxUser		= pChannel->GetMaxUser();
		pNoti->m_nCurrentUser	= pChannel->GetCurrentUser();
		ICASTER()->Cast( i_pMemento->GetPlayer(), pNoti );
		
		pChannel				= ISERVER()->GetNextChannel();
	}
}

inline void
Lobby::onJoinRoom( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				R = ::Packet::Service::Room;
	namespace				P = ::Packet::Service::Player;
	R::CQ_Join * pReq		= static_cast<R::CQ_Join *>( i_pPacket );
	R::SA_Join * pAck		= ::Packet::Builder::Build<R::SA_Join>();

	IRoom * pRoom			= i_pMemento->GetChannel()->Search( pReq->m_nRoomIndex );

	if( pRoom == NULL )
	{
		pAck->m_byResult	= R::SA_Join::E_RESULT::NOT_EXIST;
		pAck->m_nRoomIndex	= pReq->m_nRoomIndex;
		ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
		return;
	}

	switch( pRoom->IsJoinable( pReq->m_strPass ) )
	{
	case IRoom::E_JOIN::SUCCESS :
		break;

	case IRoom::E_JOIN::FULL :
		pAck->m_byResult	= R::SA_Join::E_RESULT::FULL;
		pAck->m_nRoomIndex	= pReq->m_nRoomIndex;
		ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
		return;

	case IRoom::E_JOIN::WRONG_PASS :
		pAck->m_byResult	= R::SA_Join::E_RESULT::WRONG_PASS;
		pAck->m_nRoomIndex	= pReq->m_nRoomIndex;
		ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
		return;

	case IRoom::E_JOIN::PLAYING :
		pAck->m_byResult	= R::SA_Join::E_RESULT::PLAYING;
		pAck->m_nRoomIndex	= pReq->m_nRoomIndex;
		ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
		return;

	default :
		DEBUG_BREAK;
		break;
	}

	i_pMemento->SetTeam( this->choiceTeam( pRoom ) );

	pAck->m_byResult		= R::SA_Join::E_RESULT::SUCCESS;
	pAck->m_nRoomIndex		= pRoom->GetIndex();
	pAck->m_byPlayerCount	= pRoom->GetPlayerCount();
	pAck->m_byTeam			= i_pMemento->GetTeam();
	pAck->m_stOption		= pRoom->GetOption();
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );

	i_pMemento->SetReady( FALSE );
	pRoom->AddPlayer( i_pMemento->GetPlayer() );	
	pRoom->GetChannel()->GetLobby()->RemovePlayer( i_pMemento->GetPlayer() );
	i_pMemento->SetRoom( pRoom );

	i_pMemento->SetState( Buff::BUFFROOM() );
}

inline void
Lobby::onQuickJoinRoom( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				R = ::Packet::Service::Room;
	namespace				P = ::Packet::Service::Player;
	R::CQ_QuickJoin * pReq	= static_cast<R::CQ_QuickJoin *>( i_pPacket );
	R::SA_QuickJoin * pAck	= ::Packet::Builder::Build<R::SA_QuickJoin>();

	IRoom * pRoom			= this->findFreeRoom( i_pMemento );

	if( pRoom == NULL )
	{
		pAck->m_byResult	= R::SA_QuickJoin::E_RESULT::FULL;
		ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
		return;
	}

	i_pMemento->SetTeam( this->choiceTeam( pRoom ) );

	pAck->m_byResult		= R::SA_QuickJoin::E_RESULT::SUCCESS;
	pAck->m_nRoomIndex		= pRoom->GetIndex();
	pAck->m_byPlayerCount	= pRoom->GetPlayerCount();
	pAck->m_byTeam			= i_pMemento->GetTeam();
	pAck->m_stOption		= pRoom->GetOption();
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );

	i_pMemento->SetReady( FALSE );
	pRoom->AddPlayer( i_pMemento->GetPlayer() );	
	pRoom->GetChannel()->GetLobby()->RemovePlayer( i_pMemento->GetPlayer() );
	i_pMemento->SetRoom( pRoom );

	i_pMemento->SetState( Buff::BUFFROOM() );
}

inline void
Lobby::onCreateRoom( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				R = ::Packet::Service::Room;
	namespace				P = ::Packet::Service::Player;
	R::CQ_Create * pReq		= static_cast<R::CQ_Create *>( i_pPacket );

	typedef					::LogicObject::Room::Option::E_MODE
							E_MODE;

	switch( pReq->m_stOption.GetMode() )
	{
	case E_MODE::RESPAWN :
	case E_MODE::BOMB :
		break;

	default :
		{
			R::SA_Create * pAck	= ::Packet::Builder::Build<R::SA_Create>();
			pAck->m_byResult	= R::SA_Create::E_RESULT::FAIL;
			ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
		}
		return;
	}

	i_pMemento->GetChannel()->GetLobby()->RemovePlayer( i_pMemento->GetPlayer() );

	IRoom * pRoom			= IRoom::IFACTORY()->Create( i_pMemento->GetChannel(), i_pMemento->GetPlayer(), pReq->m_strName, pReq->m_strPass, pReq->m_stOption );
	if( pRoom == NULL )
	{
		R::SA_Create * pAck	= ::Packet::Builder::Build<R::SA_Create>();
		pAck->m_byResult	= R::SA_Create::E_RESULT::FAIL;
		ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
		return;
	}
	i_pMemento->SetRoom( pRoom );

	i_pMemento->GetChannel()->AddRoom( pRoom );

//	i_pMemento->SetTeam( this->choiceTeam( pRoom ) );
	i_pMemento->SetTeam( IPlayer::E_TEAM::RED );
	i_pMemento->SetReady( FALSE );

	R::SA_Create * pAck		= ::Packet::Builder::Build<R::SA_Create>();
	pAck->m_byResult		= R::SA_Create::E_RESULT::SUCCESS;
	pAck->m_nIndex			= pRoom->GetIndex();
	pAck->m_byTeam			= i_pMemento->GetTeam();
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );

	i_pMemento->SetState( Buff::BUFFROOM() );
}

inline Lobby::E_TEAM::ENUM
Lobby::choiceTeam( IRoom * i_pRoom )
{
	INT nRed				= 0;
	INT nBlue				= 0;
	IPlayer * pPlayer		= i_pRoom->GetFirstPlayer();
	while( pPlayer != NULL )
	{
		if( pPlayer->GetMemento()->GetTeam() == E_TEAM::RED )
		{
			nRed ++;
		}
		else
		{
			nBlue ++;
		}
		pPlayer				= i_pRoom->GetNextPlayer();
	}
	if( nRed <= nBlue )
	{
		return E_TEAM::RED;
	}
	else
	{
		return E_TEAM::BLUE;
	}
}

inline IRoom *
Lobby::findFreeRoom( Memento * i_pMemento )
{
	IChannel * pChannel		= i_pMemento->GetChannel();
	IRoom * pRoom			= pChannel->GetFirstRoom();
	while( pRoom != NULL )
	{
		if( pRoom->GetOption().CanRunnableInBattle() == FALSE )
		{
			pRoom			= pChannel->GetNextRoom();
			continue;
		}
		if( pRoom->IsJoinable( IRoom::CPASS( "" ) ) == IRoom::E_JOIN::SUCCESS )
		{
			return pRoom;
		}

		pRoom				= pChannel->GetNextRoom();
	}

	pRoom			= pChannel->GetFirstRoom();
	while( pRoom != NULL )
	{
		if( pRoom->IsJoinable( IRoom::CPASS( "" ) ) == IRoom::E_JOIN::SUCCESS )
		{
			return pRoom;
		}

		pRoom				= pChannel->GetNextRoom();
	}
	return NULL;
}

inline void
Lobby::onChat( Memento * i_pMemento, PACKET * i_pPacket )
{
	typedef					::Packet::Service::Room::NN_Chat
							NN_CHAT;
	NN_CHAT * pRelay		= static_cast<NN_CHAT *>( i_pPacket );

	ICASTER()->Cast( i_pMemento->GetRoom(), i_pMemento->GetPlayer(), pRelay );

	STRING					strLog;
	strLog.Printf( "%s\tLOBBY CHAT\t%s\t%s\r\n",
							::Dispatcher::ITIME()->GetTime().GetCSTR(),
							i_pMemento->GetStock().GetNick(),
							pRelay->GetMessage() );
	ILog::IFACADE()->Chatting( strLog );

}

inline void
Lobby::onInfo( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				P = ::Packet::Service::Player;
	Assert( i_pPacket->GetCommand() == P::CN_Info::s_nCode );

	P::CN_Info * pReq		= static_cast<P::CN_Info *>( i_pPacket );
	IPlayer * pPlayer		= i_pMemento->GetRoom()->FindPlayer( pReq->m_nIndex );
	if( pPlayer == NULL )
	{
		return;
	}

	typedef					::LogicObject::Player::Type::E_TEAM
							E_TEAM;

	P::SN_Info * pAck		= ::Packet::Builder::Build<P::SN_Info>();
	pAck->m_nIndex			= pPlayer->GetIndex();
	pAck->m_stRed			= pPlayer->GetMemento()->GetCharacters()[ E_TEAM::RED ];
	pAck->m_stBlue			= pPlayer->GetMemento()->GetCharacters()[ E_TEAM::BLUE ];
	pAck->m_stResult		= * pPlayer->GetResult()->GetTotalResult();

	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
}

inline void
Lobby::onQuickChannel( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Channel;
	C::CQ_QuickJoin * pReq	= static_cast<C::CQ_QuickJoin *>( i_pPacket );
	C::SA_QuickJoin * pAck	= ::Packet::Builder::Build<C::SA_QuickJoin>();

	IChannel * pChannel		= ISERVER()->Search( pReq->m_byChannelIndex );
	if( pChannel == NULL )
	{
		pAck->m_byResult	= C::SA_QuickJoin::E_RESULT::FAIL_WRONG_CHANNEL;
		ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
		return;
	}

	if( pChannel->GetMaxUser() == pChannel->GetCurrentUser() )
	{
		pAck->m_byResult	= C::SA_QuickJoin::E_RESULT::FAIL_CHANNEL_FULL;
		ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );
		return;
	}

	pAck->m_byResult		= C::SA_QuickJoin::E_RESULT::SUCCESS;
	pAck->m_nRoomCount		= pChannel->GetRoomCount();
	pAck->m_nUserCount		= pChannel->GetLobby()->GetPlayerCount();
	ICASTER()->Cast( i_pMemento->GetPlayer(), pAck );

	i_pMemento->GetChannel()->GetLobby()->RemovePlayer( i_pMemento->GetPlayer() );
	pChannel->GetLobby()->AddPlayer( i_pMemento->GetPlayer() );
	i_pMemento->SetRoom( pChannel->GetLobby() );
	i_pMemento->SetChannel( pChannel );

}

} /* Login */
} /* State */				} /* Player */				} /* GameServer */