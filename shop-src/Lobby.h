#pragma once

#include "../../IState.h"
#include "../../../IPlayer.h"

namespace GameServer {
class IRoom;
} /* GameServer */

namespace GameServer {		namespace Player {			namespace State {
namespace Login {

class Lobby
:	public					IState
,	public					Singleton<Lobby>
{
public:
							Lobby();
	virtual					~Lobby();

	virtual CBOOL			OnPacket( Memento * i_pMemento, PACKET * i_pPacket );
	virtual void			OnClose( Memento * i_pMemento );

	virtual void			OnResponse( Memento * i_pMemento, IQUERY * i_pQuery );

	// the four default weapons (Shop.ini default = Y) go to the player at login,
	// after the catalogue, because the client looks the row up in it
	void					sendDefaultItems( Memento * i_pMemento );

private:
	typedef					::LogicObject::Player::Type::E_TEAM
							E_TEAM;

private:
	void					onAwayChannel( Memento * i_pMemento );
	void					onJoinRoom( Memento * i_pMemento, PACKET * i_pPacket );
	void					onQuickJoinRoom( Memento * i_pMemento, PACKET * i_pPacket );
	void					onCreateRoom( Memento * i_pMemento, PACKET * i_pPacket );
	E_TEAM::ENUM			choiceTeam( IRoom * i_pRoom );
	IRoom *					findFreeRoom( Memento * i_pMemento );

	void					onChat( Memento * i_pMemento, PACKET * i_pPacket );
	void					onInfo( Memento * i_pMemento, PACKET * i_pPacket );

	void					onQuickChannel( Memento * i_pMemento, PACKET * i_pPacket );

	void					onEnterShop( Memento * i_pMemento );
	void					onExitShop( Memento * i_pMemento );
	void					onBuy( Memento * i_pMemento, PACKET * i_pPacket );

	void					sendClanResult( Memento * i_pMemento, unsigned char i_byResult );
	void					onClanCreate( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanChat( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanApplyList( Memento * i_pMemento );
	void					onClanReject( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanInfo( Memento * i_pMemento );
	void					onClanMemberList( Memento * i_pMemento );
	void					onClanSearch( Memento * i_pMemento );
	void					onClanApply( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanApprove( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanLeave( Memento * i_pMemento );
	void					onClanNotice( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanProfile( Memento * i_pMemento, PACKET * i_pPacket );

};
static inline				Lobby *
LOBBY()						{ return Lobby::GetInstance(); }

} /* Login */
} /* State */				} /* Player */				} /* GameServer */