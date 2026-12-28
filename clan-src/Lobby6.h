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
	void					onClanPage( Memento * i_pMemento );
	void					onClanExit( Memento * i_pMemento );
	void					onClanLeaveByName( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanKick( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanSearchText( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanEmblemUpdate( Memento * i_pMemento );
	void					onClanRename( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanInvite( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanInviteAccept( Memento * i_pMemento, PACKET * i_pPacket );
	IPlayer *				findPlayerByUserNo( const char * i_szUserNo );
	void					onClanMemberListSel( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanEmblemCreate( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanSetEffect( Memento * i_pMemento, PACKET * i_pPacket );
	void					onClanChangeMark( Memento * i_pMemento, PACKET * i_pPacket );
	void					sendClanInfoNow( Memento * i_pMemento, int i_nMyRank );
	void					sendClanMembers( Memento * i_pMemento, const char * i_pRows );
	void					sendClanSearch( Memento * i_pMemento, const char * i_pRows );

	template< class T >
	void					sendClanPages( Memento * i_pMemento, const char * i_pRows );

};
static inline				Lobby *
LOBBY()						{ return Lobby::GetInstance(); }

} /* Login */
} /* State */				} /* Player */				} /* GameServer */