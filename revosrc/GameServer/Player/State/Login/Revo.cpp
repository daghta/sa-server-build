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
	// This state issues no query.
	DEBUG_BREAK;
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

	// The 384 bytes are carried and never read. Nothing below looks at them
	// except to hand them to the identity seam, which is free to ignore them.
	if( this->resolveIdentity( i_pMemento, pReq->m_byOpaque, sizeof( pReq->m_byOpaque ) ) == false )
	{
		this->castRefusal( i_pMemento, "Sign in again from the launcher." );
		i_pMemento->SetState( CLOSING() );
		return FALSE;
	}

	this->finish( i_pMemento );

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
	strLog.Printf( "[REVO] 101 sent, index %d, user '%s' (placeholder identity, see resolveIdentity)\r\n",
					pRep->m_nIndex,
					i_pMemento->GetUserNo().GetCSTR() );
	::Dispatcher::ICONSOLE()->Write( strLog );
}

// ===========================================================================
//  THE IDENTITY SEAM  -  the one place an account comes from.
//
//  Everything else in this file is decided. This is the only unknown: who the
//  player is. The 384 bytes in 113 cannot be read here (no private key ships
//  with the client), so identity has to arrive by another route. In the order
//  this server is built for:
//
//    1. the preauth ticket - the launcher presents a single-use ticket before
//       the first client byte (server/preauth/), the game server consumes it
//       with dbo.SA_ConsumeLaunchTicket and puts the user_no on the session;
//    2. a database lookup keyed by whatever the ticket yields;
//    3. nothing, and the client gets its 101 but no account.
//
//  Until one of those is wired this returns a placeholder and says so in the
//  console. Replace the body, not the call site.
//
//  What it needs: a user_no for this session, from a consumed launch ticket or
//  an equivalent trusted source, set with i_pMemento->SetUserNo(). Everything
//  downstream (the result row, the nick, the characters) is keyed by that.
// ===========================================================================
inline bool
Revo::resolveIdentity( Memento * i_pMemento, const unsigned char * i_pOpaque, unsigned int i_nLength )
{
	( void )i_pOpaque;
	( void )i_nLength;

	// PLACEHOLDER. No account source is wired yet.
	i_pMemento->SetUserNo( "0" );

	STRING strLog;
	strLog.Printf( "[REVO] identity seam: no account source wired, user_no set to '%s'\r\n",
					i_pMemento->GetUserNo().GetCSTR() );
	::Dispatcher::ICONSOLE()->Write( strLog );

	return true;
}

} /* Login */
} /* State */				} /* Player */				} /* GameServer */
