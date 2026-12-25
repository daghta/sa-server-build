#pragma once

// ---------------------------------------------------------------------------
// bighead - the client's head level book and the head scale itself.
//
// How the head grows: the character skeletons in this build are 3ds Max Biped
// rigs, and every vertex is weighted to a node.  ILTModel::AddNodeControlFn
// hands us the head node's world matrix after the animation has been evaluated
// for the frame, so scaling that matrix about the node's own origin scales the
// head geometry and everything parented under it.  This is the same mechanism
// the body lean in PlayerLean.cpp uses for rotation, and ClientWeapon.cpp uses
// for weapon tracking; the engine already runs it.
//
// Why not SetObjectScale: that scales the whole object uniformly, body and all,
// and moves the model's dims with it.  The mode needs the head only.
//
// Why not model files: the official 2011 client has no Big_/Fat_ models in
// SA_CHARACTERS/MODELS, so the original game scaled the head in the engine too.
// The BigModelFile/FatModelFile names in our MODELBUTES.TXT are a private
// server's convention, and the files do not exist in any build.
//
// Rules (Korean sources, relayed 2026-12-24): head level -5 .. +3.  A kill
// raises the killer by 1, a death lowers the victim by 1.  Coming from a
// negative level a kill takes the killer to 1, not level+1.
//
// The authoritative level, the medal counter, the 20 s immunity and the hammer
// restriction stay on the server (Memento big head level / reach / immune end).
// This copy drives the look and the head hit sphere only.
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

	// one kill, as every client receives it.  hKillerObj / hVictimObj are
	// T_PLAYER_INFO::hObject, the same handle the score board uses.
	void					OnKill( int nKiller, int nVictim, HOBJECT hKillerObj, HOBJECT hVictimObj );

	int						GetLevel( int nPlayer ) const;
	uint32					GetReach( int nPlayer ) const;

	// 1.0 = untouched head.  The scale is derived from the level, so the head
	// grows a step at a time instead of jumping between three models.
	float					GetScale( int nPlayer ) const;

	// the scale for a model object, 1.0 when the object is not in the book.
	// This is what the hit test asks when it needs to widen the head sphere.
	float					GetScaleForObject( HOBJECT hObject );

	// the node callback, registered once per character object
	static void				NodeControlFn( const NodeControlData & data, void * pUserData );

private:
						CBigHeadState();

	struct SEntry
	{
		HOBJECT		hObject;
		int			nPlayer;
	};

	void					ResetPlayer( int nPlayer );

	// put the scale callback on the character's head node.  Safe to call on
	// every kill: it does nothing when the object is already hooked.
	void					EnsureHooked( HOBJECT hObject, int nPlayer );
	void					Unhook( int iSlot );

	int						FindSlot( HOBJECT hObject ) const;

	int						m_nLevel[ MAX_PLAYERS ];
	uint32					m_nReach[ MAX_PLAYERS ];
	int						m_nRound;
	bool					m_bRoundKnown;

	SEntry					m_aHooked[ MAX_PLAYERS ];
};
