#pragma once

// ---------------------------------------------------------------------------
// bighead - the client's head level book.
//
// What the game already has, and this file does not duplicate:
//   MODELBUTES.TXT declares, for each of the 6 multiplayer models, a Big and a
//   Fat model file, a BigSkeleton (1) and a FatSkeleton (2).  Those skeletons
//   carry the head hit sphere: Node5Radius is 7.5 normal, 12.5 big, 11.5 fat.
//   So switching the model type moves the model AND the target that the
//   shooter's client tests against.  Nothing here invents a radius.
//
// What is missing and this file does not fix:
//   the Big_*.ltb / Fat_*.ltb files themselves.  Until they are in the client's
//   SA_CHARACTERS\MODELS the swap resolves to a model that does not exist.
//
// Rules implemented here (Korean sources, relayed 2026-12-24):
//   head level -5 .. +3.  A kill raises the killer by 1, a death lowers the
//   victim by 1.  Coming from a negative level a kill takes the killer to 1,
//   not level+1.  The reach count at +3 is the only official counter for the
//   bighead medal.
//
// This copy is the LOOK ONLY.  The authoritative level, the medal counter, the
// 20 s immunity and the hammer restriction live on the server (Memento
// big head level / reach / immune end).  A client that drifts shows a wrong
// size for a moment; it cannot change what the server counts.
// ---------------------------------------------------------------------------

#include "ltbasedefs.h"

class CBigHeadState
{
public:
	enum {	LEVEL_MIN	= -5,
			LEVEL_MAX	= 3,
			REACH_LEVEL	= 3,
			MAX_PLAYERS	= 32 };

	static CBigHeadState *	Get();

	// the mode is off unless the room is a bighead room
	bool					IsActive();

	void					Reset();
	void					ResetPlayer( int nPlayer );

	// one kill, as every client receives it.  hKillerObj / hVictimObj are
	// T_PLAYER_INFO::hObject, the same handle the score board uses.
	void					OnKill( int nKiller, int nVictim, HOBJECT hKillerObj, HOBJECT hVictimObj );

	int						GetLevel( int nPlayer ) const;
	uint32					GetReach( int nPlayer ) const;

	// 0 = normal body, 1 = big, 2 = fat.  Derived from the level, not stored.
	int						GetLook( int nPlayer ) const;

	// put the model that matches the level on the player's object.  Safe to
	// call on every kill: it returns at once when the look has not changed.
	void					ApplyLook( HOBJECT hObject, int nPlayer );

private:
						CBigHeadState();

	int					m_nLevel[ MAX_PLAYERS ];
	uint32				m_nReach[ MAX_PLAYERS ];
	int					m_nRound;
	bool				m_bRoundKnown;
};
