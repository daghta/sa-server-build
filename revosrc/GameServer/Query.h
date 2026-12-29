#pragma once

#include "../System.h"

namespace GameServer {		namespace Query {

struct Session
{
	struct E_CODE {			enum ENUM {
		REQ_LOGIN			= 100,
		REQ_LOGIN_NETMARBLE,
		REQ_NICK,
		REQ_CHARACTER,
		NOT_LOGOUT,

		REQ_TICKET			= 110,	// consume the launch ticket by peer address (LoginRevo)

	}; /* ENUM */			}; /* E_CODE */
};

struct Result
{
	struct E_CODE {			enum ENUM {
		REQ_READ			= 200,
		REQ_RECORD,
		REQ_GAME,

	}; /* ENUM */			}; /* E_CODE */
};

struct Server
{
	struct E_CODE {			enum ENUM {
		REQ_START			= 300,
		REQ_LEVEL,
		NOT_CONNECTIONS,

		REQ_RANK,
	}; /* ENUM */			}; /* E_CODE */

	static CULONG			s_nLevelLength
							= 2000;
};

//
// The item service (700-738). These numbers only have to be unique among the
// server's own query codes: the dispatcher hands the response back to the
// player's current state, which routes it by code.
//
struct Shop
{
	struct E_CODE {			enum ENUM {
		REQ_STATE			= 400,
		REQ_BUY,
		REQ_DISCARD,
		REQ_EQUIP,
		REQ_UNEQUIP,
		REQ_EQUIPPED,
	};	/* ENUM */			};	/* E_CODE */
};

struct Clan
{
	struct E_CODE {			enum ENUM {
		// 500, not 400: Query::Shop already owns 400-405, and a shared code
		// made OnShop::OnResponse answer a clan query with a shop packet.
		REQ_CREATE			= 500,
		REQ_INFO,
		REQ_MEMBERS,
		REQ_APPLY,
		REQ_JOIN,
		REQ_LEAVE,
		REQ_NOTICE,
		REQ_APPLY_LIST,
		REQ_REJECT,
		REQ_PROFILE,
		REQ_KICK,
		REQ_RENAME,
		// the client's own clan commands, pass 2
		REQ_ACCEPT,
		REQ_EMBLEM,
		REQ_MARK,
		REQ_EFFECT,
	}; /* ENUM */			}; /* E_CODE */
};

} /* Query */				} /* GameServer */