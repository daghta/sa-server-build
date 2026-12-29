#pragma once

#include "../../IState.h"

namespace GameServer {		namespace Player {			namespace State {
namespace Login {

// ---------------------------------------------------------------------------
//  The state the revo client's login lives in: 111 -> 112 -> 113 -> 101.
//
//  It exists alongside the 2009 path and does not replace it. Init hands a
//  111 to this state and a 100 to the old one.
// ---------------------------------------------------------------------------
class Revo
:	public					IState
,	public					Singleton<Revo>
{
public:
							Revo();
	virtual					~Revo();

	virtual CBOOL			OnPacket( Memento * i_pMemento, PACKET * i_pPacket );
	virtual void			OnClose( Memento * i_pMemento );

	virtual void			OnResponse( Memento * i_pMemento, IQUERY * i_pQuery );

private:
	void					sendNonce( Memento * i_pMemento );
	CBOOL					onAnswer( Memento * i_pMemento, PACKET * i_pPacket );
	void					castRefusal( Memento * i_pMemento, const char * i_strText );
	void					finish( Memento * i_pMemento );

	bool					resolveIdentity( Memento * i_pMemento, const unsigned char * i_pOpaque, unsigned int i_nLength );

};
static inline				Revo *
REVO()						{ return Revo::GetInstance(); }

} /* Login */
} /* State */				} /* Player */				} /* GameServer */
