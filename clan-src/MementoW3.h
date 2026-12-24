#pragma once

#include "../../System.h"
#include "../IPlayer.h"
#include "../../Share/LogicObject/Player/Type.h"
#include "../../Share/LogicObject/Player/Character.h"
#include "../../Share/LogicObject/Player/Stock.h"
#include "../../Share/LogicObject/Player/Result.h"

namespace GameServer {
class IRoom;
class IChannel;
} /* GameServer */

namespace GameServer {		namespace Player {
class IState;
} /* Player */				} /* GameServer */
	
namespace GameServer {		namespace Player {

class Memento	//��ɫ��Ϣ
{
public:
	typedef					::LogicObject::Player::Type
							TYPE;
	typedef					String< TYPE::s_nUserNo >
							USERNO;
	typedef					String< TYPE::s_nIP >
							IPADDR;
	typedef					::LogicObject::Player::Character
							CHARACTER;
	typedef					::LogicObject::Player::Type::E_TEAM
							E_TEAM;
	typedef					Array< E_TEAM::__MAX__, CHARACTER >
							ARRAY_C;
	typedef					::LogicObject::Player::Stock
							STOCK;
	//typedef					::LogicObject::Player::Result
	//						RESULT;

public:
							Memento();
	virtual					~Memento();

	void					Capture( IPlayer * i_pPlayer, const IPADDR & i_strIP );
	void					Release();

	IPlayer *				GetPlayer() const;
	const IPADDR &			GetIP() const;

	void					SetClientIP( const IPADDR & i_strIP );
	const IPADDR &			GetClientIP() const;

	IState *				GetState() const;
	void					SetState( IState * i_pState );

	const USERNO &			GetUserNo() const;
	void					SetUserNo( const USERNO & i_strUserNo );

	CWORD					GetPort() const;

	// the weapon id the player's last kill was scored with.  The client already
	// sends it in NN_Kill::m_nModelID; this is only where the server keeps it
	// until the match result is written.
	void					SetKillWeapon( CWORD i_nWeapon );
	CWORD					GetKillWeapon() const;

	// bighead (대두).  The rules live in the BigHead namespace at the end of this
	// header; these are only the fields.
	INT						GetBigHeadLevel() const;
	void					SetBigHeadLevel( INT i_nLevel );
	WORD					GetBigHeadReach() const;
	void					SetBigHeadReach( WORD i_nReach );
	DWORD					GetBigHeadImmuneEnd() const;
	void					SetBigHeadImmuneEnd( DWORD i_nMs );
	BOOL					IsBigHeadImmune( DWORD i_nNow ) const;
	void					SetPort( CWORD i_wPort );

	IChannel *				GetChannel() const;
	void					SetChannel( IChannel * i_pChannel );

	IRoom *					GetRoom() const;
	void					SetRoom( IRoom * i_pRoom );

	CBOOL					IsReady() const;
	void					SetReady( CBOOL i_bReady );

	CBOOL					IsInventory() const;
	void					SetInventory( CBOOL i_bInventory );

	CBOOL					CanBeSuperPeer() const;
	void					DisableSuperPeer();

	String<17>				GetConnectID() const;
	void					SetConnectID( const String<17> & i_strID );

	ARRAY_C & 				GetCharacters();

	CBOOL					IsNewCharacter() const;
	void					SetNewCharacter();

	const STOCK &			GetStock() const;
	STOCK &					GetStock();

	//const RESULT &			GetResult() const;
	//RESULT &				GetResult();

	E_TEAM::ENUM			GetTeam() const;
	void					SetTeam( E_TEAM::ENUM eTeam );

	CBOOL					IsLoading() const;
	void					SetLoading( CBOOL i_bLoad );

	CBOOL					IsReplayReady() const;
	void					SetReplayReady( CBOOL i_bReady );

	CBOOL					IsIntrusion() const;
	void					SetIntrusion( CBOOL i_bIntrusion );

	CBOOL					IsDead() const;
	void					SetDead( CBOOL i_bDead );
//	void					ResetKill();

	CBOOL					IsSpectator() const;
	void					SetSpectator( CBOOL i_bSpectator );

	void					SetAge( CBYTE i_byAge );
	CBYTE					GetAge();

	void					SetRealName( CBOOL i_bRealName );
	CBOOL					IsRealName();

	void					SetNetLoss( CBYTE i_byLoss );
	CBYTE					GetNetLoss();


private:
	IState *				m_pState;
	IPlayer *				m_pPlayer;
	IPADDR					m_strIP;
	IPADDR					m_strClientIP;
	USERNO					m_strUserNo;
	WORD					m_nPort;
	IRoom *					m_pRoom;
	BOOL					m_bReady;
	BOOL					m_bInventory;
	BOOL					m_bSuperPeer;
	ARRAY_C					m_stCharacters;
	IChannel *				m_pChannel;
	String<17>				m_strConnID;
	BOOL					m_bNewCharacter;

	STOCK					m_stStock;
//	RESULT					m_stResult;
	E_TEAM::ENUM			m_eTeam;

	BYTE					m_byNetLoss;

	BOOL					m_bLoading;
	BOOL					m_bReplayReady;
	BOOL					m_bDead;
	BOOL					m_bSpectator;

	BYTE					m_byAge;

	WORD					m_nKillWeapon;		// weapon of the last kill, see SetKillWeapon
	INT						m_nBigHeadLevel;	// -5 .. +3
	WORD					m_nBigHeadReach;	// how many times the player reached +3
	DWORD					m_nBigHeadImmuneEnd;	// ms clock when immunity ends, 0 = none
	BOOL					m_bRealName;

	BOOL					m_bIntursion;

};


namespace GameServer {		namespace Player {			namespace BigHead {

// ---------------------------------------------------------------------------
// 대두 / bighead, official rules (Korean sources, relayed 2026-12-24)
//
//   head level runs -5 .. +3.  A kill raises the killer by 1, a death lowers the
//   victim by 1.  Coming from a negative level a kill takes the killer straight
//   to 1, not to level+1.  At +3 the player is 왕대두: about 20 seconds of
//   immunity, faster movement, and only the 뽕망치 (hammer) may be used.
//
//   The only official counter is HOW MANY TIMES a player reached +3, graded
//   10 / 20 / 40 / 80 / 150 / 300 / 400 with EXP
//   500 / 1000 / 3000 / 5000 / 10000 / 15000 / 30000.  Master grants the
//   [왕대두] title and the right to buy the hammer.
//
// The level, the reach counter and the immunity window are kept per player.
// The immunity, the speed change and the hammer-only rule are enforced by the
// client (it decides who dies and which weapon is drawn), so those still need a
// client change - reported, not done here.
// ---------------------------------------------------------------------------

enum {	LEVEL_MIN	= -5,
		LEVEL_MAX	= 3,
		REACH_LEVEL	= 3,
		IMMUNE_MS	= 20000 };

// The map list is not in any source we hold yet, so this matches nothing and
// the mode stays dormant: no level moves, no counter moves.  Fill the table in
// Memento.cpp with the map indexes (Room::Option::GetMapIndex) that run bighead.
bool			IsBigHeadMap( unsigned char i_byMap );

void			OnKill( Memento * i_pKiller, Memento * i_pVictim,
						unsigned char i_byMap, unsigned int i_nNow );

} /* BigHead */				} /* Player */				} /* GameServer */
} /* Player */				} /* GameServer */