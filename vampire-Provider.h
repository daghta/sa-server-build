#pragma once

#include "../../System.h"

namespace GameServer {
class IRoom;

namespace Vampire {

// ---------------------------------------------------------------------------
// vampire mode - the rules that belong to the server.
//
// Every number is a key in Table.ini under [VAMPIRE], so the owner changes the
// mode without a rebuild.  No value is hard coded here.
//
// What this server can enforce, in an architecture where it relays client
// packets and only validates a few actions:
//   * the role book: after HOST_SEC one player present in the room becomes the
//     host vampire, and a hunter killed by a vampire turns after CONVERT_SEC
//   * exorcism: a vampire killed with EXORCISM_WEAPON does not return for the
//     rest of the round, and a player who is out can neither kill nor be
//     killed, so a client that respawns anyway cannot score
// What it cannot do, and this is the whole of the HP side: this server holds no
// health and receives no damage.  Share/Packet/Service/Game.h carries NN_Kill
// and NN_Suicide and nothing else, and Player/Memento.h keeps team, dead and
// spectator only.  So VAMPIRE_HP, LYCAN_HP, WOLF_HP, HEAL_ON_KILL, REGEN_HP,
// CONVERT_HP, speed, jump and the E/T skills are client numbers.  They live in
// the same [VAMPIRE] section so one file stays the single source, and the
// client patch reads its copy of them; the server reads only the keys below.
//
// The look on the client is a separate patch: the client derives the same roles
// from the kills it receives and swaps the player's skin itself.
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

	struct E_ROLE {			enum ENUM {
		HUNTER				= 0,
		HOST				= 1,
		VAMPIRE				= 2,
	}; /* ENUM */			}; /* E_ROLE */

public:
	static Provider &		Instance();

	void					Init();

	void					ResetRoom( IRoom * i_pRoom );
	void					ReleasePlayer( IRoom * i_pRoom, CINT i_nPlayer );

	// FALSE = the kill must not count and must not be relayed.
	// i_nWeapon is the weapon id the client reports in NN_Kill::m_nModelID.
	CBOOL					OnKill( IRoom * i_pRoom, CINT i_nKiller, CINT i_nVictim, CBOOL i_bHeadShot, CINT i_nWeapon );

	CBOOL					IsActive( IRoom * i_pRoom ) const;
	CINT					GetRole( IRoom * i_pRoom, CINT i_nPlayer ) const;
	CBOOL					IsOut( IRoom * i_pRoom, CINT i_nPlayer ) const;

private:
							Provider();

	struct ENTRY
	{
		INT				nRole;
		ULONG			ulConvertAt;	// 0 = no conversion pending
		BOOL			bOut;			// exorcised: out for the round
		BOOL			bUsed;
	};

	struct CONFIG
	{
		BOOL			bEnable;
		INT				nHostSec;
		INT				nConvertSec;
		INT				nExorcismWeapon;
		BOOL			bNoReturnOnExorcism;
		char			strRoomKey[ MAX_KEY ];
	};

	ENTRY *					Find( IRoom * i_pRoom, CINT i_nPlayer, CBOOL i_bCreate );
	CINT					RoomSlot( IRoom * i_pRoom ) const;
	ULONG					Now() const;
	CINT					ReadInt( const char * i_strKey, CINT i_nDefault );

	void					ResolvePending( IRoom * i_pRoom );
	void					PickHost( IRoom * i_pRoom );

	BOOL					m_bInited;
	BOOL					m_bHostPicked[ MAX_ROOM ];
	ULONG					m_ulHostAt[ MAX_ROOM ];
	CONFIG					m_stConfig;
	ENTRY					m_aEntry[ MAX_ROOM ][ MAX_PLAYER ];
};

} /* Vampire */			} /* GameServer */
