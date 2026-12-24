#pragma once

// ---------------------------------------------------------------------------
// bighead (대두) on the client - the level book, nothing else.
//
// Official rules (Korean sources, relayed 2026-12-24):
//   head level -5 .. +3.  A kill raises the killer by 1, a death lowers the
//   victim by 1.  Coming from a negative level a kill takes the killer to 1,
//   not level+1.  At +3 the player is wang bighead: ~20 s immunity, faster
//   movement, and only the hammer may be used.  The reach count at +3 is the
//   only official counter for the bighead medal.
//
// Why the client keeps its own copy: every client already receives NN_Kill for
// every kill in the room (the server casts it to all players in PLAY), so the
// level can be derived here without a single new protocol field.  The server
// stays the authority for the medal counter; this copy only drives the look and
// the local effects.
//
// KNOWN RISK, by design: a client that misses a kill broadcast (dead or
// spectating edge cases) can drift from the server.  The immunity check below
// runs on the shooter's client, so a modified client can bypass it - that is
// why the server keeps the counter.
// ---------------------------------------------------------------------------

#include "../../System.h"

class CBigHeadState
{
public:
	enum {	LEVEL_MIN		= -5,
			LEVEL_MAX		= 3,
			REACH_LEVEL		= 3,
			IMMUNE_MS		= 20000,
			MAX_PLAYERS		= 32 };

	static CBigHeadState *	Get();

	void					Reset();
	void					ResetPlayer( int nPlayer );

	// one kill, as broadcast to every client
	void					OnKill( int nKiller, int nVictim, uint32 nNow );

	// 0 = normal body, 1 = big, 2 = fat.  Derived, not stored.
	int						GetLook( int nPlayer ) const;
	int						GetLevel( int nPlayer ) const;
	uint32					GetReach( int nPlayer ) const;
	bool					IsImmune( int nPlayer, uint32 nNow ) const;

	// put the model that matches the level on the player's object.  hObject is
	// T_PLAYER_INFO::hObject, the same handle the score board uses.  Safe to
	// call on every kill: it returns at once when the look has not changed.
	void					ApplyLook( HLOCALOBJ hObject, int nPlayer );

	// call every frame: closes the immunity window when it runs out, which is
	// also the moment the hammer restriction has to be lifted
	void					Tick( uint32 nNow );

	// set by Tick when a player's immunity ended this frame, so the caller can
	// hand the weapon back exactly once
	bool					ConsumeImmunityEnded( int nPlayer );

private:
						CBigHeadState();

	int					m_nLevel[ MAX_PLAYERS ];
	uint32				m_nReach[ MAX_PLAYERS ];
	uint32				m_nImmuneEnd[ MAX_PLAYERS ];
	bool				m_bImmuneEnded[ MAX_PLAYERS ];
};
