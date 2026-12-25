#pragma once

#include "../../System.h"

namespace GameServer {
class IRoom;

namespace BigHead {

// ---------------------------------------------------------------------------
// bighead (king big head) - the rules that belong to the server.
//
// Every number is a key in Table.ini under [BIGHEAD], so the owner changes the
// mode without a rebuild.  No value is hard coded here.
//
// What this server can enforce, in an architecture where it relays client
// packets and only validates a few actions:
//   * the level book: killer +1, victim -1, a killer coming from a negative
//     level lands on 1, and the reach counter at the king level
//   * the immunity window at the king level: a kill on an immune player is
//     dropped, so it is neither counted nor relayed
//   * the weapon the king may kill with, when HAMMER_WEAPON is set
// What it cannot do: movement speed (the client owns movement) and the Dot /
// Cute shot effects (the client draws them).
//
// The look on the client is a separate patch: the client derives the same
// levels from the kills it receives and scales the head node itself.
//
// Note on the types: the members are plain INT / ULONG / BOOL, not the CINT /
// CULONG / CBOOL aliases, because those aliases are const and cannot be
// assigned.  The aliases stay on parameters and return values, like the rest
// of the server.
// ---------------------------------------------------------------------------

class Provider
{
public:
	enum {	MAX_ROOM	= 16,
			MAX_PLAYER	= 32,
			MAX_KEY		= 32 };

public:
	static Provider &		Instance();

	void					Init();

	void					ResetRoom( IRoom * i_pRoom );
	void					ReleasePlayer( IRoom * i_pRoom, CINT i_nPlayer );

	// FALSE = the kill must not count and must not be relayed
	CBOOL					OnKill( IRoom * i_pRoom, CINT i_nKiller, CINT i_nVictim, CBOOL i_bHeadShot );
	CBOOL					OnSuicide( IRoom * i_pRoom, CINT i_nPlayer );

	// FALSE = the weapon change must not be relayed
	CBOOL					OnWeaponChange( IRoom * i_pRoom, CINT i_nPlayer, CINT i_nWeapon );

	CBOOL					IsActive( IRoom * i_pRoom ) const;
	CBOOL					IsImmune( IRoom * i_pRoom, CINT i_nPlayer ) const;
	CINT					GetLevel( IRoom * i_pRoom, CINT i_nPlayer ) const;
	CINT					GetReach( IRoom * i_pRoom, CINT i_nPlayer ) const;

private:
							Provider();

	struct ENTRY
	{
		INT				nLevel;
		INT				nReach;
		ULONG			ulImmuneEnd;
		INT				nWeapon;
		BOOL			bUsed;
	};

	struct CONFIG
	{
		BOOL			bEnable;
		INT				nLevelMin;
		INT				nLevelMax;
		INT				nReachLevel;
		INT				nImmuneSec;
		INT				nMedalReach;
		BOOL			bHammerOnly;
		INT				nHammerWeapon;
		char			strRoomKey[ MAX_KEY ];
	};

	ENTRY *					Find( IRoom * i_pRoom, CINT i_nPlayer, CBOOL i_bCreate );
	CINT					RoomSlot( IRoom * i_pRoom ) const;
	ULONG					Now() const;
	CINT					ReadInt( const char * i_strKey, CINT i_nDefault );

	BOOL					m_bInited;
	CONFIG					m_stConfig;
	ENTRY					m_aEntry[ MAX_ROOM ][ MAX_PLAYER ];
};

} /* BigHead */			} /* GameServer */
