#pragma once

#include "ltbasedefs.h"

// ---------------------------------------------------------------------------
// vampire - the client's role book and the vampire look.
//
// What the game already has, and this file does not duplicate:
//   MODELBUTES.TXT already carries six multiplayer models, each with its own
//   skeleton, skin lists and animation file.  The vampire model is added there
//   as [Model6] and is NOT listed in DeathMatchModels / TeamModels, so it
//   never appears in the character select; it is reached by name from here.
//
// What this file does:
//   * derives the same roles the server keeps: one host after HOST_SEC, and a
//     hunter that a vampire kills turns after CONVERT_SEC
//   * swaps the player's model to the vampire model when the role says so, and
//     puts the player's own model back when the round ends
//
// The numbers come from SA_SCRIPTS\VAMPIRE.TXT, generated from the same source
// as the server's Table.ini [VAMPIRE] section.  Nothing is hard coded here.
//
// The health side of the mode is not in this file: the health bar, the heal on
// kill and the regen are a separate client patch.
// ---------------------------------------------------------------------------

class CVampireState
{
public:
	enum {	MAX_PLAYERS	= 32,
			HUNTER		= 0,
			HOST		= 1,
			VAMPIRE		= 2 };

	static CVampireState *	Get();

	// the mode is off unless the room is a vampire room
	bool					IsActive();

	void					Reset();

	// called once per frame while playing: round changes, the host pick and
	// the conversions that came due
	void					Update();

	// one kill, as every client receives it.  hKillerObj / hVictimObj are
	// T_PLAYER_INFO::hObject, the same handle the score board uses.
	void					OnKill( int nKiller, int nVictim, HOBJECT hKillerObj, HOBJECT hVictimObj );

	int						GetRole( int nPlayer ) const;

	// put the vampire model on the player, or his own model back
	void					ApplyLook( HOBJECT hObject, int nPlayer );

private:
							CVampireState();

	void					ReadConfig();
	void					TrackRound();
	void					PickHost();
	void					ResolvePending();
	void					ApplyAllLooks();

	int						FindVampireModel();
	float					Now() const;

	int						m_nRole[ MAX_PLAYERS ];
	float					m_fConvertAt[ MAX_PLAYERS ];

	bool					m_bHostPicked;
	float					m_fHostAt;

	int						m_nRound;
	bool					m_bRoundKnown;
	bool					m_bConfigRead;
	int						m_nVampireModel;

	// config, read once from SA_SCRIPTS\VAMPIRE.TXT
	int						m_nHostSec;
	int						m_nConvertSec;
	char					m_strRoomKey[ 32 ];
	char					m_strModelName[ 64 ];
};
