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

#include "../../../../Dispatcher/IConsole.h"
#include <stdarg.h>
#include "../../../../Dispatcher/ITime.h"
#include "../../../../Share/Packet/Builder.h"
#include "../../../../Share/Packet/Service/Player.h"
#include "../../../../Share/Packet/Service/Room.h"
#include "../../../../Share/Packet/Service/Channel.h"
#include "./ShopPacket.h"
#include "./ShopList.h"
#include "./ClanPacket.h"
#include "./ClanMgr.h"
#include "../../../../Dispatcher/IQuery.h"
#include "../../../Query.h"

namespace GameServer {		namespace Player {			namespace State {
namespace {

//
// A line per clan request while the namespace is being proven on the wire.
//
void						ClanTrace( const char * i_szFormat, ... )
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

//
// Splits one pipe separated row in place and keeps the empty fields. strtok
// drops them, and the clan info row has one: a clan that never set a notice
// returns "...|leader||0|50|0", so strtok shifts every field after the
// notice left and the rank comes back as a missing token.
//
int							ClanSplit( char * i_szRow, char * o_pFields[], int i_nMax )
{
	int						nCount		= 0;
	char *					p			= i_szRow;

	while( p != NULL && nCount < i_nMax )
	{
		char *				pCr			= strchr( p, '\r' );
		if( pCr != NULL ) *pCr = '\0';

		o_pFields[ nCount++ ]	= p;

		char *				pBar		= strchr( p, '|' );
		if( pBar == NULL ) break;

		*pBar					= '\0';
		p						= pBar + 1;
	}

	return nCount;
}

} /* anonymous */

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

	//
	// The SAREVO client's own clan commands, outside 800-818 (ClanPacket.h).
	//
	case ::Packet::Service::Clan::CQ_Page::s_nCode :
		this->onClanPage( i_pMemento );
		break;

	case ::Packet::Service::Clan::CQ_ExitA::s_nCode :
	case ::Packet::Service::Clan::CQ_ExitB::s_nCode :
		this->onClanExit( i_pMemento );
		break;

	case ::Packet::Service::Clan::CQ_LeaveByName::s_nCode :
		this->onClanLeaveByName( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Clan::CQ_Kick::s_nCode :
		this->onClanKick( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Clan::CQ_SearchText::s_nCode :
		this->onClanSearchText( i_pMemento, i_pPacket );
		break;

	case ::Packet::Service::Clan::CQ_MemberListB::s_nCode :
		this->onClanMemberList( i_pMemento );
		break;

	case ::Packet::Service::Clan::CQ_EmblemUpdate::s_nCode :
		this->onClanEmblemUpdate( i_pMemento );
		break;

	case ::Packet::Service::Clan::CQ_Rename::s_nCode :
		this->onClanRename( i_pMemento, i_pPacket );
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
// Shop list. The client asks for it when the player presses the shop button in
// the lobby; the answer is the table the client's ParseItemList eats.
// The catalogue lives in Shop.ini next to the executable, so prices and
// durations are data, not code.
//
void
Lobby::onEnterShop( Memento * i_pMemento )
{
	namespace				I = ::Packet::Service::Item;

	static char				s_szShopTable[ 4096 ];
	static I::SN_Shop		s_stShop;

	int nRows				= ShopList::Build( s_szShopTable, sizeof( s_szShopTable ) );

	s_stShop.SetCommand( I::SN_Shop::s_nCode );
	s_stShop.SetTable( s_szShopTable );

	ICASTER()->Cast( i_pMemento->GetPlayer(), &s_stShop );

	//
	// Shop.ini is missing or empty: send the empty list rather than a
	// malformed one, so the client shows an empty shop instead of a crash.
	// The reason is kept in ShopList::GetError() for the admin page.
	//
	if( nRows < 0 )
	{
		nRows = 0;
	}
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

//
// A clan list travels as one or more frames, each carrying at most
// s_nTableBudget bytes of table, because a frame over 300 bytes gets no 0x1010
// trailer and the session drops the whole connection. Every frame starts with
// "#<firstRow>|<totalRows>", so the client can tell a page from a list that was
// cut off: nothing is truncated, the rest is in the next frame.
//
template< class T >
void
Lobby::sendClanPages( Memento * i_pMemento, const char * i_pRows )
{
	static char				s_szPage[ ::GameServer::Clan::s_nTableBudget + 8 ];
	static T				s_stList;

	int nStart				= 0;
	int nNext				= 0;
	int nTotal				= 0;

	for( ;; )
	{
		int nRows			= ::GameServer::Clan::PageRows( i_pRows, nStart, s_szPage, sizeof( s_szPage ), & nNext, & nTotal );

		s_stList.SetCommand( T::s_nCode );
		s_stList.SetTable( s_szPage );
		ICASTER()->Cast( i_pMemento->GetPlayer(), & s_stList );

		if( nRows <= 0 || nNext >= nTotal ) break;
		nStart				= nNext;
	}
}

void
Lobby::onClanCreate( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	namespace				Q = ::GameServer::Query;

	C::CQ_Create * pReq		= static_cast< C::CQ_Create * >( i_pPacket );
	using namespace			::GameServer::Clan;

	ClanTrace( "Clan\tcreate\t%s\tclans=%d", i_pMemento->GetUserNo().GetCSTR(), s_nClanCount );
	for( int i = 0; i < s_nClanCount; i++ )
	{
		ClanTrace( "Clan\tregistry\t[%d] no=%d name=%s leader=%s count=%d member0=%s",
					i, s_stClans[ i ].nClanNo, s_stClans[ i ].szName, s_stClans[ i ].szLeader,
					s_stClans[ i ].nCount, s_stClans[ i ].nCount > 0 ? s_stClans[ i ].stMembers[ 0 ].szUserNo : "-" );
	}

	if( FindByUser( i_pMemento->GetUserNo().GetCSTR() ) != NULL )
	{
		ClanTrace( "Clan\tcreate\t%s\talready in a clan", i_pMemento->GetUserNo().GetCSTR() );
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

	ClanTrace( "Clan\tinfo\t%s\tclans=%d\tcode=%d", i_pMemento->GetUserNo().GetCSTR(), ::GameServer::Clan::s_nClanCount,
				(int)Q::Clan::E_CODE::REQ_INFO );

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_INFO );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_R" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( i_pMemento->GetUserNo().GetCSTR() ), TRUE, 20 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_result_str" ), STRING( "" ), FALSE, 8000 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_sp_rtn" ), 0, FALSE );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );
		ClanTrace( "Clan\tinfo\t%s\tquery registered", i_pMemento->GetUserNo().GetCSTR() );
	}
	catch( ... )
	{
		ClanTrace( "Clan\tinfo\t%s\tthrew", i_pMemento->GetUserNo().GetCSTR() );
		this->sendClanResult( i_pMemento, 9 );
	}
}

//
// ---- the SAREVO clan commands ---------------------------------------------
//
// Nine commands the shipped client sends that the server did not know. The
// sizes are measured from the client's builder; where a builder carries a log
// string the meaning is the string, and where it does not the reading is from
// the size and the field layout. Those readings are marked below, so nobody
// mistakes an inference for a measurement.
//
void
Lobby::onClanPage( Memento * i_pMemento )
{
	//
	// 539, 4 bytes. The clan window asking for what it draws. Header only, so
	// there is nothing to act on but the request itself: this is an inference,
	// not a log string.
	//
	this->onClanInfo( i_pMemento );
}

void
Lobby::onClanExit( Memento * i_pMemento )
{
	//
	// 542 and 571, 4 bytes each. "Exit clan". Header only, and leaving the clan
	// carries the clan name (547) or is its own command (808), so this is read
	// as closing the window: answered so the client's send is not left without
	// a reply, and no clan state is touched. An inference.
	//
	this->sendClanResult( i_pMemento, 0 );
}

void
Lobby::onClanLeaveByName( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	using namespace			::GameServer::Clan;

	ClanTrace( "Clan\tleaveByName\t%s\tname=[%s]\tclans=%d",
				i_pMemento->GetUserNo().GetCSTR(), pReq->m_strName, ::GameServer::Clan::s_nClanCount );

	C::CQ_LeaveByName * pReq	= static_cast< C::CQ_LeaveByName * >( i_pPacket );
	CClan * pClan				= FindByUser( i_pMemento->GetUserNo().GetCSTR() );

	if( pClan == NULL )			{ this->sendClanResult( i_pMemento, 1 ); return; }

	//
	// The name is checked against the clan the player is in, so a stale window
	// cannot take a player out of a clan it is not showing.
	//
	if( strcmp( pClan->szName, pReq->m_strName ) != 0 )
	{
		this->sendClanResult( i_pMemento, 1 );
		return;
	}

	this->onClanLeave( i_pMemento );
}

void
Lobby::onClanKick( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	namespace				Q = ::GameServer::Query;
	using namespace			::GameServer::Clan;

	C::CQ_Kick * pReq			= static_cast< C::CQ_Kick * >( i_pPacket );
	const char * pUserNo		= i_pMemento->GetUserNo().GetCSTR();
	CClan * pClan				= FindByUser( pUserNo );

	if( pClan == NULL )			{ this->sendClanResult( i_pMemento, 1 ); return; }

	int nRank					= GetRank( pUserNo );
	if( nRank != E_RANK::MASTER && nRank != E_RANK::VICE_MASTER )
	{
		this->sendClanResult( i_pMemento, 5 );
		return;
	}

	//
	// The frame carries a name. It is matched against the member's user_no and
	// against the member's nick, because the window draws nicks and the roster
	// carries both.
	//
	Member * pTarget			= NULL;
	for( int i = 0; i < pClan->nCount; i++ )
	{
		if( strcmp( pClan->stMembers[ i ].szUserNo, pReq->m_strName ) == 0 ||
			strcmp( pClan->stMembers[ i ].szNick, pReq->m_strName ) == 0 )
		{
			pTarget				= & pClan->stMembers[ i ];
			break;
		}
	}

	if( pTarget == NULL )		{ this->sendClanResult( i_pMemento, 1 ); return; }
	if( pTarget->nRank == E_RANK::MASTER )	{ this->sendClanResult( i_pMemento, 8 ); return; }

	char szUserNo[ s_nUserNoLen ];
	CopyStr( szUserNo, pTarget->szUserNo, sizeof( szUserNo ) );

	try
	{
		IQUERY * pQuery			= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_KICK );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_MEMBER_D" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_user_no" ), STRING( szUserNo ), TRUE, 20 );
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
Lobby::onClanSearchText( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	using namespace			::GameServer::Clan;

	C::CQ_SearchText * pReq		= static_cast< C::CQ_SearchText * >( i_pPacket );

	//
	// The same registry 810 reads, filtered by the text in the frame: the
	// database has no list procedure to read instead, so a clan nobody has
	// opened since the process started is not in the answer either.
	//
	static char				s_szAll[ 4096 ];
	static char				s_szTable[ 4096 ];
	static char				s_szLine[ 512 ];

	BuildClanList( s_szAll, sizeof( s_szAll ) );

	const char * pText			= pReq->GetText();
	const char * p				= s_szAll;
	int nOut					= 0;

	s_szTable[ 0 ]				= '\0';

	while( * p != '\0' && nOut < (int)sizeof( s_szTable ) - 2 )
	{
		const char * pEnd		= strchr( p, '\r' );
		int nLen				= pEnd ? (int)( pEnd - p ) : (int)strlen( p );
		if( nLen <= 0 )			break;
		if( nLen > (int)sizeof( s_szLine ) - 2 ) nLen = (int)sizeof( s_szLine ) - 2;

		memcpy( s_szLine, p, nLen );
		s_szLine[ nLen ]		= '\0';

		if( pText[ 0 ] == '\0' || strstr( s_szLine, pText ) != NULL )
		{
			int nCopy			= ( nOut + nLen + 1 < (int)sizeof( s_szTable ) ) ? nLen : 0;
			if( nCopy > 0 )
			{
				memcpy( s_szTable + nOut, s_szLine, nCopy );
				nOut			+= nCopy;
				s_szTable[ nOut++ ] = '\r';
				s_szTable[ nOut ]	= '\0';
			}
		}

		p						= pEnd ? pEnd + 1 : p + nLen;
	}

	this->sendClanPages< C::SN_ClanList >( i_pMemento, s_szTable );
}

void
Lobby::onClanEmblemUpdate( Memento * i_pMemento )
{
	//
	// 659, 4 bytes. Header only, and the only emblem state the clan carries is
	// the mark index in the info row, so this is answered by sending the info
	// again. An inference.
	//
	this->onClanInfo( i_pMemento );
}

void
Lobby::onClanRename( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				C = ::Packet::Service::Clan;
	namespace				Q = ::GameServer::Query;
	using namespace			::GameServer::Clan;

	C::CQ_Rename * pReq			= static_cast< C::CQ_Rename * >( i_pPacket );
	const char * pUserNo		= i_pMemento->GetUserNo().GetCSTR();
	CClan * pClan				= FindByUser( pUserNo );

	if( pClan == NULL )			{ this->sendClanResult( i_pMemento, 1 ); return; }
	if( GetRank( pUserNo ) != E_RANK::MASTER )	{ this->sendClanResult( i_pMemento, 5 ); return; }
	if( pReq->GetName()[ 0 ] == '\0' )			{ this->sendClanResult( i_pMemento, 9 ); return; }

	try
	{
		IQUERY * pQuery			= IQUERY::IFACTORY()->Create( Q::Clan::E_CODE::REQ_RENAME );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "SP_GS_CLAN_NAME_U" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_clan_no" ), pClan->nClanNo, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_name" ), STRING( pReq->GetName() ), TRUE, 20 );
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

	//
	// Still the in-memory registry, so the list holds the clans somebody has
	// opened since the process started. The database has no list procedure to
	// read instead; see the release notes.
	//
	static char				s_szTable[ 4096 ];
	BuildClanList( s_szTable, sizeof( s_szTable ) );

	this->sendClanPages< C::SN_ClanList >( i_pMemento, s_szTable );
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

	ClanTrace( "Clan\tresponse\t%s\tcode=%d\trtn=%d\tresult=%d\trows=%s\tfirst=[%.40s]",
				i_pMemento->GetUserNo().GetCSTR(), (int)i_pQuery->GetCode(), nRtn,
				(int)i_pQuery->GetResult(), pRows == NULL ? "null" : "set", pRows == NULL ? "" : pRows );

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
			//
			// No clan and an empty table are the same answer here: the procedure
			// reports -5 when the account is in no clan, but an empty result string
			// with rtn 0 means the same thing, and 9 is reserved for a real fault.
			//
			if( nRtn != 0 || pRows == NULL || pRows[ 0 ] == '\0' )	{ this->sendClanResult( i_pMemento, 1 ); return; }

			//
			// clanNo|name|leader|notice|mark|maxMember|myRank
			//
			char szWork[ 1024 ];
			CopyStr( szWork, pRows, sizeof( szWork ) );

			char * pField[ 7 ] = { NULL, NULL, NULL, NULL, NULL, NULL, NULL };
			if( ClanSplit( szWork, pField, 7 ) < 7 ) { this->sendClanResult( i_pMemento, 9 ); return; }
			int nClanNo		= atoi( pField[ 0 ] );
			char * pName	= pField[ 1 ];
			char * pLeader	= pField[ 2 ];
			char * pNotice	= pField[ 3 ];
			char * pMark	= pField[ 4 ];
			char * pMax		= pField[ 5 ];
			char * pRank	= pField[ 6 ];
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

			//
			// The clan row is one member. Chat and the rank checks walk the
			// roster, so pull the database's roster in once per clan instead of
			// leaving it to whoever opened the window.
			//
			if( pClan->bRosterLoaded == false )
			{
				this->onClanMemberList( i_pMemento );
			}
		}
		break;

	case Q::Clan::E_CODE::REQ_MEMBERS :
		{
			if( nRtn != 0 || pRows == NULL )	{ this->sendClanResult( i_pMemento, 9 ); return; }

			//
			// The rows are the database's roster, so they refresh the cache as
			// well: onClanChat and every rank check walk stMembers, and a
			// roster built only from the players who opened this window on
			// this process misses everybody else.
			//
			CClan * pClan	= FindByUser( i_pMemento->GetUserNo().GetCSTR() );
			if( pClan != NULL ) FillMembers( pClan, pRows );

			this->sendClanPages< C::SN_MemberList >( i_pMemento, pRows );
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

			this->sendClanPages< C::SN_ApplyList >( i_pMemento, pRows );
		}
		break;

	case Q::Clan::E_CODE::REQ_KICK :
		{
			//
			// The member the leader removed is not the sender, so the roster is
			// re-read from the database rather than patched from memory.
			//
			if( nRtn == 0 )
			{
				this->sendClanResult( i_pMemento, 0 );
				this->onClanMemberList( i_pMemento );
			}
			else						this->sendClanResult( i_pMemento, 9 );
		}
		break;

	case Q::Clan::E_CODE::REQ_RENAME :
		{
			if( nRtn == 0 )
			{
				this->sendClanResult( i_pMemento, 0 );
				this->onClanInfo( i_pMemento );
			}
			else if( nRtn == -3 )		this->sendClanResult( i_pMemento, 2 );
			else						this->sendClanResult( i_pMemento, 9 );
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