#include "StdAfx.h"

#include "./Revo.h"
#include "./Logined.h"
#include "./Closing.h"
#include "./../Fin.h"
#include "../../Memento.h"
#include "../../../ICaster.h"
#include "../../../Query.h"
#include "../../../../Dispatcher/IQuery.h"
#include "../../../../Dispatcher/IConsole.h"
#include "../../../../Dispatcher/ITime.h"
#include "../../../../Share/Packet/Builder.h"
#include "../../../../Share/Packet/Login.h"
#include "../../../../Share/Packet/LoginRevo.h"

#include <string.h>
#include <map>
#include <string>
#include <wincrypt.h>

#pragma comment( lib, "advapi32.lib" )

namespace GameServer {		namespace Player {			namespace State {
namespace Login {

// ---------------------------------------------------------------------------
//  The nonce, kept per session.
//
//  Memento is the right home for this, but Memento.h is not in the tree this
//  change was written against, so the nonce is held here instead, keyed by the
//  player index the session already carries. It is erased when the 113 arrives
//  and when the session closes, so it lives exactly one exchange.
//
//  If a nonce field is added to Memento, delete this map and use it.
// ---------------------------------------------------------------------------
namespace
{
	std::map< int, std::string >	g_stNonce;
}

// ---------------------------------------------------------------------------
//  32 bytes from the OS CSPRNG, or nothing. Never a rand() seed.
// ---------------------------------------------------------------------------
static bool
randomBytes( unsigned char * o_pBuffer, unsigned int i_nLength )
{
	HCRYPTPROV hProvider	= 0;

	if( ::CryptAcquireContext( & hProvider, NULL, NULL, PROV_RSA_FULL, CRYPT_VERIFYCONTEXT ) == FALSE )
	{
		return false;
	}

	BOOL bOk				= ::CryptGenRandom( hProvider, i_nLength, o_pBuffer );

	::CryptReleaseContext( hProvider, 0 );

	return ( bOk != FALSE );
}

Revo::Revo()
{
	this->install();
}

Revo::~Revo()
{
	this->uninstall();
}

CBOOL
Revo::OnPacket( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				L = ::Packet::Login;

	switch( i_pPacket->GetCommand() )
	{
	case L::CQ_LoginRevo::s_nCode :
		this->sendNonce( i_pMemento );
		return TRUE;

	case L::CQ_LoginRevoAnswer::s_nCode :
		return this->onAnswer( i_pMemento, i_pPacket );

	default :
		// This state speaks 111 and 113 and nothing else. Anything else is not
		// this client, so the session closes rather than being guessed at.
		i_pMemento->SetState( CLOSING() );
		return FALSE;
	}
}

void
Revo::OnClose( Memento * i_pMemento )
{
	g_stNonce.erase( i_pMemento->GetPlayer()->GetIndex() );

	i_pMemento->SetState( FIN() );
}

void
Revo::OnResponse( Memento * i_pMemento, IQUERY * i_pQuery )
{
	typedef					Query::Session
							SESSION;

	Assert( i_pQuery->GetCode() == SESSION::E_CODE::REQ_TICKET );

	INT nResult				= -1;
	STRING strUser;

	try
	{
		strUser				= IQUERY::IRESPONSER()->ReadString( i_pQuery, STRING( "@o_user_no" ) );
		nResult				= IQUERY::IRESPONSER()->ReadInt( i_pQuery, STRING( "@o_rtn" ) );
	}
	catch( _com_error & e )
	{
		::_bstr_t clsSource( e.Source() );
		::_bstr_t clsDetail( e.Description() );

		STRING strSource;
		STRING strDetail;
		strSource.Printf( "Dev\t[RESP_ERR] Source: %s\r\n", static_cast< CHAR * >( clsSource ) );
		strDetail.Printf( "Dev\t[RESP_ERR] Detail: %s\r\n", static_cast< CHAR * >( clsDetail ) );

		::Dispatcher::ICONSOLE()->Write( strSource );
		::Dispatcher::ICONSOLE()->Write( strDetail );

		nResult				= -1;
	}
	catch( ... )
	{
		nResult				= -1;
	}

	if( i_pQuery->GetResult() == IQUERY::E_RESULT::FAIL )
	{
		nResult				= -1;
	}

	STRING strDbLog;
	strDbLog.Printf( "DB\t%s\t%s\t%d\t%s\t%s",
						::Dispatcher::ITIME()->GetTime().GetCSTR(),
						"SA_ConsumeLaunchTicketByIp",
						nResult,
						i_pMemento->GetIP().GetCSTR(),
						strUser.GetCSTR() );
	::Dispatcher::ICONSOLE()->Write( strDbLog );

	if( nResult != 0 || ::strlen( strUser.GetCSTR() ) == 0 )
	{
		// No ticket, an expired one, or one another connection just took.
		// All three are the same to the player: sign in again.
		this->castRefusal( i_pMemento, "Sign in again from the launcher." );
		i_pMemento->SetState( CLOSING() );
		return;
	}

	i_pMemento->SetUserNo( strUser.GetCSTR() );

	this->finish( i_pMemento );
}

inline void
Revo::sendNonce( Memento * i_pMemento )
{
	namespace				L = ::Packet::Login;

	unsigned char			byNonce[ 32 ];

	if( randomBytes( byNonce, sizeof( byNonce ) ) == false )
	{
		// No nonce means no handshake. Refuse in a way the client can show
		// rather than sending 32 bytes of nothing.
		this->castRefusal( i_pMemento, "Sign in again from the launcher." );
		i_pMemento->SetState( CLOSING() );
		return;
	}

	g_stNonce[ i_pMemento->GetPlayer()->GetIndex() ].assign(
		reinterpret_cast< const char * >( byNonce ), sizeof( byNonce ) );

	L::SN_LoginNonce * pRep	= ::Packet::Builder::Build< L::SN_LoginNonce >();

	::memcpy( pRep->m_byNonce, byNonce, sizeof( byNonce ) );

	ICASTER()->Cast( i_pMemento->GetPlayer(), pRep );
}

inline CBOOL
Revo::onAnswer( Memento * i_pMemento, PACKET * i_pPacket )
{
	namespace				L = ::Packet::Login;

	CINT nIndex				= i_pMemento->GetPlayer()->GetIndex();

	std::map< int, std::string >::iterator
	stItr					= g_stNonce.find( nIndex );

	if( stItr == g_stNonce.end() )
	{
		// A 113 with no 111 before it on this session.
		this->castRefusal( i_pMemento, "Sign in again from the launcher." );
		i_pMemento->SetState( CLOSING() );
		return FALSE;
	}

	g_stNonce.erase( stItr );

	if( i_pPacket->GetLength() != static_cast< SHORT >( sizeof( L::CQ_LoginRevoAnswer ) ) )
	{
		this->castRefusal( i_pMemento, "Sign in again from the launcher." );
		i_pMemento->SetState( CLOSING() );
		return FALSE;
	}

	L::CQ_LoginRevoAnswer * pReq
							= static_cast< L::CQ_LoginRevoAnswer * >( i_pPacket );

	// The 384 bytes are carried and never read. They are not the identity and
	// there is no key for them here (flows/01-login.md), so they are dropped at
	// this point. Identity comes from the launch ticket instead - see
	// resolveIdentity, which starts that lookup and returns immediately.
	this->resolveIdentity( i_pMemento );

	return TRUE;
}

inline void
Revo::castRefusal( Memento * i_pMemento, const char * i_strText )
{
	namespace				L = ::Packet::Login;

	L::SA_LoginRevo * pRep	= ::Packet::Builder::Build< L::SA_LoginRevo >();

	pRep->m_byResult		= static_cast< SHORT >( L::SA_LoginRevo::E_RESULT::FAIL_REFUSED );
	pRep->m_nIndex			= 0;

	::memset( pRep->m_strText, 0, sizeof( pRep->m_strText ) );
	::strncpy( pRep->m_strText, i_strText, sizeof( pRep->m_strText ) - 1 );

	ICASTER()->Cast( i_pMemento->GetPlayer(), pRep );
}

inline void
Revo::finish( Memento * i_pMemento )
{
	namespace				L = ::Packet::Login;

	L::SA_LoginRevo * pRep	= ::Packet::Builder::Build< L::SA_LoginRevo >();

	::memset( pRep->m_strText, 0, sizeof( pRep->m_strText ) );

	if( IPlayer::ICONTAINER()->Insert( i_pMemento->GetPlayer() ) == FALSE )
	{
		pRep->m_byResult	= static_cast< SHORT >( L::SA_LoginRevo::E_RESULT::FAIL_REFUSED );
		pRep->m_nIndex		= 0;
		::strncpy( pRep->m_strText, "Already signed in.", sizeof( pRep->m_strText ) - 1 );

		ICASTER()->Cast( i_pMemento->GetPlayer(), pRep );
		i_pMemento->SetState( CLOSING() );
		return;
	}

	pRep->m_byResult		= static_cast< SHORT >( L::SA_LoginRevo::E_RESULT::SUCCESS );
	pRep->m_nIndex			= i_pMemento->GetPlayer()->GetIndex();

	ICASTER()->Cast( i_pMemento->GetPlayer(), pRep );

	i_pMemento->SetState( LOGINED() );

	// The 2009 success path follows its 101 with Logining::requestResult(),
	// which reads the account's result row from the database. That call is not
	// made here on purpose: it is private to Logining and it needs an account
	// that exists, which the identity seam does not supply yet. When the seam
	// is wired, make that call from here or move it into a shared helper.
	STRING strLog;
	strLog.Printf( "[REVO] 101 sent, index %d, user '%s' (launch ticket)\r\n",
					pRep->m_nIndex,
					i_pMemento->GetUserNo().GetCSTR() );
	::Dispatcher::ICONSOLE()->Write( strLog );
}

// ===========================================================================
//  THE IDENTITY SEAM  -  the one place an account comes from.
//
//  Decided: identity comes from our own launcher.
//
//    1. the launcher calls POST /api/launch, which mints a ticket through
//       dbo.SA_IssueLaunchTicket (server/login/server.js, db/003);
//    2. the launcher writes the 30-byte block into the pipe the client reads;
//    3. here, the game server asks the database for the newest unconsumed
//       ticket issued to this session's peer address inside a 120 second
//       window, consumes it in the same statement, and takes its account as
//       the user_no.
//
//  The peer address is i_pMemento->GetIP(). That is the address the connection
//  actually came from: Init.cpp uses it as @i_ipt_ip_addr for the login row.
//  It is NOT i_pMemento->GetClientIP(), which is what the client claims inside
//  CQ_Login (100) and is only present on the 2009 path - a value the client
//  chooses is not evidence of anything and must not be used to pick a ticket.
//
//  The ticket row gives exactly two things we need: user_no (VARCHAR(20)) and
//  the fact that the row is now consumed, which makes the ticket single use.
//  Everything else on the row (token_hash, expires_at, issued_ip, consumed_at)
//  belongs to the launcher's side of the handshake.
//
//  The lookup is one procedure, dbo.SA_ConsumeLaunchTicketByIp, added by
//  db/004_ticket_consume_by_ip.sql: it takes UPDLOCK/READPAST on the candidate
//  row, sets consumed_at and returns the account in the same UPDATE, so two
//  connections racing for one ticket cannot both win. A loser gets rtn = -1
//  and is refused; it is never logged in as somebody else, and never as "0".
//
//  The query layer is asynchronous: this function registers the query and
//  returns, and the answer arrives in OnResponse, which finishes the login.
//  That is the same shape Logining uses for the 2009 login row.
// ===========================================================================
inline void
Revo::resolveIdentity( Memento * i_pMemento )
{
	typedef					Query::Session
							SESSION;

	INT nResult				= -1;
	bool bQueued			= false;

	try
	{
		IQUERY * pQuery		= IQUERY::IFACTORY()->Create( SESSION::E_CODE::REQ_TICKET );

		pQuery->GetLog().Printf( "%s %d\r\n", i_pMemento->GetIP().GetCSTR(), 120 );

		IQUERY::IBUILDER()->Build( pQuery, STRING( "SA_ConsumeLaunchTicketByIp" ) );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_ip" ), STRING( i_pMemento->GetIP().GetCSTR() ), TRUE, 45 );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@i_window_seconds" ), 120, TRUE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_rtn" ), nResult, FALSE );
		IQUERY::IBUILDER()->Build( pQuery, STRING( "@o_user_no" ), STRING( "" ), FALSE, 20 );

		IQUERY::IREQUESTER()->Regist( pQuery, i_pMemento->GetPlayer() );

		bQueued				= true;
	}
	catch( _com_error & e )
	{
		::_bstr_t clsSource( e.Source() );
		::_bstr_t clsDetail( e.Description() );

		STRING strSource;
		STRING strDetail;
		strSource.Printf( "Dev\t[REQ_ERR] Source: %s\r\n", static_cast< CHAR * >( clsSource ) );
		strDetail.Printf( "Dev\t[REQ_ERR] Detail: %s\r\n", static_cast< CHAR * >( clsDetail ) );

		::Dispatcher::ICONSOLE()->Write( strSource );
		::Dispatcher::ICONSOLE()->Write( strDetail );
	}
	catch( ... )
	{
	}

	if( bQueued == false )
	{
		// No query, no identity. Refuse rather than carry on without one.
		this->castRefusal( i_pMemento, "Sign in again from the launcher." );
		i_pMemento->SetState( CLOSING() );
	}
}

} /* Login */
} /* State */				} /* Player */				} /* GameServer */
