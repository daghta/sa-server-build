#pragma once

#include "../../System.h"
#include "../../Dispatcher/IThread.h"

namespace GameServer {
class IRoom;
class IPlayer;

namespace Vampire {

// ---------------------------------------------------------------------------
// vampire mode - the rules that belong to the server.
//
// The mode turns on by room name (ROOM_KEY), not by a new E_MODE value, so the
// existing RESPAWN and BOMB paths are untouched.  Every number is a key in
// Table.ini under [VAMPIRE]; nothing is hard coded.
//
// What this server can enforce, in an architecture where it relays client
// packets and the game itself runs on the super peer:
//   * the role book: after HOST_SEC one or two players become the mother
//     vampire, picked at random from the players present
//   * a hunter a vampire kills turns CONVERT_SEC later
//   * a vampire staked with the silver stake does not return for the round,
//     and neither does a death while in lycan form
//   * the three win conditions
// What it cannot do: this server holds no health and receives no damage, so
// every HP, regen, speed and jump number is a client number and lives in the
// same [VAMPIRE] section for the owner's convenience.
//
// The stake arrives as its own packet (NN_Stake) rather than as a weapon id,
// because this server has no WeaponMgr and no WEAPONS.TXT: the client resolves
// EXORCISM_WEAPON_NAME once and tells the server when the stake was the killer.
// That way adding a weapon section cannot shift an id under the rule.
// ---------------------------------------------------------------------------

class Provider
:	public					::Dispatcher::IThread::IObserver
{
public:
	enum {	MAX_ROOM	= 16,
			MAX_PLAYER	= 32,
			MAX_KEY		= 32 };

	struct E_ROLE {			enum ENUM {
		HUNTER				= 0,
		HOST				= 1,
		VAMPIRE				= 2,
	}; /* ENUM */			}; /* E_ROLE */

	struct E_PICK {			enum ENUM {
		RANDOM				= 0,
		FIRST				= 1,
		TOPSCORE			= 2,
	}; /* ENUM */			}; /* E_PICK */

public:
	static Provider &		Instance();

	void					Init();

	// ::Dispatcher::IThread::IObserver
	virtual void			OnRun();
	virtual void			OnStop();

	void					ResetRoom( IRoom * i_pRoom );
	void					ReleasePlayer( IRoom * i_pRoom, CINT i_nPlayer );

	// FALSE = the kill must not count and must not be relayed.
	CBOOL					OnKill( IRoom * i_pRoom, CINT i_nKiller, CINT i_nVictim, CBOOL i_bHeadShot, CINT i_nWeapon );
	void					OnConvert( IRoom * i_pRoom, CINT i_nAttacker, CINT i_nVictim );
	void					OnStake( IRoom * i_pRoom, CINT i_nAttacker, CINT i_nVictim );
	void					OnLycanDeath( IRoom * i_pRoom, CINT i_nVictim );

	// the casts the tick thread decided on are sent here, on the packet path.
	// nothing casts from the tick thread: no other code in this server does.
	void					Flush( IRoom * i_pRoom );

	CBOOL					IsActive( IRoom * i_pRoom ) const;
	CINT					GetRole( IRoom * i_pRoom, CINT i_nPlayer ) const;
	CBOOL					IsOut( IRoom * i_pRoom, CINT i_nPlayer ) const;

private:
							Provider();

	struct ENTRY
	{
		INT				nRole;
		ULONG			ulConvertAt;	// 0 = no conversion pending
		BOOL			bOut;			// out for the round
		BOOL			bUsed;
	};

	struct ROOMSTATE
	{
		BOOL			bStarted;
		BOOL			bHostPicked;
		BOOL			bEnded;
		BOOL			bCastPending;
		ULONG			ulHostAt;
		ULONG			ulRoundEnd;
		ULONG			ulLastCast;
	};

	struct CONFIG
	{
		BOOL			bEnable;
		INT				nHostSec;
		INT				nHostPick;
		INT				nHostCountMin;
		INT				nHostCountMax;
		INT				nTwoFrom;
		INT				nMinPlayers;
		INT				nConvertSec;
		INT				nConvertFrom;	// 0 = any vampire, 1 = host only
		INT				nRoundSec;
		BOOL			bNoReturnOnExorcism;
		BOOL			bNoReturnOnLycan;
		BOOL			bWinAllConverted;
		BOOL			bWinTimeUp;
		BOOL			bWinAllVampiresDead;
		char			strRoomKey[ MAX_KEY ];
	};

	ENTRY *					Find( IRoom * i_pRoom, CINT i_nPlayer, CBOOL i_bCreate );
	CINT					RoomSlot( IRoom * i_pRoom ) const;
	ULONG					Now() const;
	CINT					ReadInt( const char * i_strKey, CINT i_nDefault );

	void					Tick();
	void					TickRoom( IRoom * i_pRoom, CINT i_nRoom );
	void					ResolvePending( IRoom * i_pRoom );
	void					PickHosts( IRoom * i_pRoom );
	CINT					CountPlayers( IRoom * i_pRoom );
	CINT					CountAlive( IRoom * i_pRoom, CINT i_nRole );
	void					CastState( IRoom * i_pRoom, IPlayer * i_pPlayer );
	void					CastInfo( IRoom * i_pRoom, IPlayer * i_pPlayer );
	void					EndRound( IRoom * i_pRoom, const char * i_strWhy );

	BOOL					m_bInited;
	BOOL					m_bRun;
	BOOL					m_bSeeded;
	CONFIG					m_stConfig;
	ROOMSTATE				m_aRoom[ MAX_ROOM ];
	ENTRY					m_aEntry[ MAX_ROOM ][ MAX_PLAYER ];
};

} /* Vampire */			} /* GameServer */
