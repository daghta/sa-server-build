#pragma once

#include "../../../../Jolyo/NJean/Application/Packet.h"

namespace Packet {			namespace Service {			namespace Clan {

enum						{ s_nClanCode = 800 };

//
// Every request is answered with SN_Result, which carries a result code and an
// optional table string (rows separated by CR, fields by '|').
//
struct SN_Result
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 0 };

	unsigned char			m_byResult;
};

struct CQ_Create
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 1 };

	void					SetName( const char * i_strName )
	{
		int i;
		for( i = 0; i < 20; i++ )
		{
			m_strName[ i ]	= i_strName[ i ];
			if( m_strName[ i ] == '\0' ) break;
		}
		m_strName[ 19 ]		= '\0';
		this->SetLength( sizeof( CQ_Create ) - ( 20 - 1 - i ) );
	}
	char					m_strName[ 20 ];
};

struct CQ_Info
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 2 };
};

//
// clanNo|name|leaderNick|notice|markIndex|maxMember|myRank
//
struct SN_Info
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 3 };

	void					SetTable( const char * pTable )
	{
		int i;
		for( i = 0; i < 512 - 1; i++ )
		{
			m_strTable[ i ]	= pTable[ i ];
			if( m_strTable[ i ] == '\0' ) break;
		}
		m_strTable[ 512 - 1 ] = '\0';
		this->SetLength( sizeof( SN_Info ) - ( 512 - 1 - i ) );
	}
	char					m_strTable[ 512 ];
};

struct CQ_MemberList
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 4 };
};

//
// userNo|nick|rank  per row
//
struct SN_MemberList
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 5 };

	void					SetTable( const char * pTable )
	{
		int i;
		for( i = 0; i < 4096 - 1; i++ )
		{
			m_strTable[ i ]	= pTable[ i ];
			if( m_strTable[ i ] == '\0' ) break;
		}
		m_strTable[ 4096 - 1 ] = '\0';
		this->SetLength( sizeof( SN_MemberList ) - ( 4096 - 1 - i ) );
	}
	char					m_strTable[ 4096 ];
};

struct CQ_Apply
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 6 };

	int						m_nClanNo;
};

struct CQ_Approve
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 7 };

	void					SetUserNo( const char * i_strUserNo )
	{
		int i;
		for( i = 0; i < 20; i++ )
		{
			m_strUserNo[ i ] = i_strUserNo[ i ];
			if( m_strUserNo[ i ] == '\0' ) break;
		}
		m_strUserNo[ 19 ]	= '\0';
		this->SetLength( sizeof( CQ_Approve ) - ( 20 - 1 - i ) );
	}
	char					m_strUserNo[ 20 ];
};

struct CQ_Leave
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 8 };
};

struct CQ_Notice
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 9 };

	void					SetNotice( const char * i_strNotice )
	{
		int i;
		for( i = 0; i < 200; i++ )
		{
			m_strNotice[ i ] = i_strNotice[ i ];
			if( m_strNotice[ i ] == '\0' ) break;
		}
		m_strNotice[ 199 ]	= '\0';
		this->SetLength( sizeof( CQ_Notice ) - ( 200 - 1 - i ) );
	}
	char					m_strNotice[ 200 ];
};

struct CQ_Search
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 10 };
};

//
// clanNo|name|memberCount|maxMember  per row
//
struct SN_ClanList
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 11 };

	void					SetTable( const char * pTable )
	{
		int i;
		for( i = 0; i < 2048 - 1; i++ )
		{
			m_strTable[ i ]	= pTable[ i ];
			if( m_strTable[ i ] == '\0' ) break;
		}
		m_strTable[ 2048 - 1 ] = '\0';
		this->SetLength( sizeof( SN_ClanList ) - ( 2048 - 1 - i ) );
	}
	char					m_strTable[ 2048 ];
};

//
// Clan chat: one line of text, relayed to every online member of the clan.
//
struct CQ_Chat
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 12 };

	void					SetText( const char * i_strText )
	{
		int i;
		for( i = 0; i < 41; i++ )
		{
			m_strText[ i ]	= i_strText[ i ];
			if( m_strText[ i ] == '\0' ) break;
		}
		m_strText[ 41 - 1 ]	= '\0';
		this->SetLength( sizeof( CQ_Chat ) - ( 41 - 1 - i ) );
	}
	const char *			GetText() { return m_strText; }

	char					m_strText[ 41 ];
};

//
// nick + text, so the receiving client can print "nick : text"
//
struct SN_Chat
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 13 };

	void					Set( const char * i_strNick, const char * i_strText )
	{
		int i;
		for( i = 0; i < 41; i++ )
		{
			m_strNick[ i ]	= i_strNick[ i ];
			if( m_strNick[ i ] == '\0' ) break;
		}
		m_strNick[ 41 - 1 ]	= '\0';

		int j;
		for( j = 0; j < 41; j++ )
		{
			m_strText[ j ]	= i_strText[ j ];
			if( m_strText[ j ] == '\0' ) break;
		}
		m_strText[ 41 - 1 ]	= '\0';

		//
		// The nick lives in a fixed 41-byte field, so the text always starts at
		// header + 41 whatever the nick's length is. Only the text's own tail may
		// be trimmed off the declared length: 4 + 41 + j + 1. Subtracting the
		// nick's tail as well (the old code) declared 6 + i + j, which ends the
		// frame inside the nick field unless the nick is exactly 40 characters.
		//
		this->SetLength( sizeof( SN_Chat ) - ( 41 - 1 - j ) );
	}
	const char *			GetNick() { return m_strNick; }
	const char *			GetText() { return m_strText; }

	char					m_strNick[ 41 ];
	char					m_strText[ 41 ];
};

//
// The application list and the reject answer. Approve already existed.
//
struct CQ_ApplyList
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 14 };
};

//
// userNo|nick  per row
//
struct SN_ApplyList
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 15 };

	void					SetTable( const char * pTable )
	{
		int i;
		for( i = 0; i < 4096 - 1; i++ )
		{
			m_strTable[ i ]	= pTable[ i ];
			if( m_strTable[ i ] == '\0' ) break;
		}
		m_strTable[ 4096 - 1 ] = '\0';
		this->SetLength( sizeof( SN_ApplyList ) - ( 4096 - 1 - i ) );
	}
	char					m_strTable[ 4096 ];
};

struct CQ_Reject
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 16 };

	void					SetUserNo( const char * i_strUserNo )
	{
		int i;
		for( i = 0; i < 20; i++ )
		{
			m_strUserNo[ i ] = i_strUserNo[ i ];
			if( m_strUserNo[ i ] == '\0' ) break;
		}
		m_strUserNo[ 19 ]	= '\0';
		this->SetLength( sizeof( CQ_Reject ) - ( 20 - 1 - i ) );
	}
	char					m_strUserNo[ 20 ];
};

//
// Clan profile: the client asks for one member by user number and gets the
// one-line profile the database builds for it.
//
//
// ---- the SAREVO client's clan commands ------------------------------------
//
// The shipped client sends these outside 800-818. Each size is the frame the
// client's own builder produces, measured from the binary. Where the builder
// carries a log string the meaning is the string; where it does not, the
// meaning is read from the size and the field layout and the comment says so.
//
// 4 byte frames are header only: there is no body to read.
//
struct CQ_Page
:	public					CPacket
{
	// 539, 4 bytes. "Clan page": the client asks for the window's contents.
	// No log string; the reading is from the size and from what the window
	// draws, so this is an inference.
	enum					{ s_nCode = 539 };
};

struct CQ_ExitA
:	public					CPacket
{
	// 542, 4 bytes. "Exit clan". No log string. Treated as closing the window,
	// not leaving the clan: leaving carries the clan name, as 547 does.
	enum					{ s_nCode = 542 };
};

//
// 547, 46 bytes: the clan name at +4, char[41], one byte of padding after it.
// "Leave clan", by name.
//
struct CQ_LeaveByName
:	public					CPacket
{
	enum					{ s_nCode = 547 };

	void					SetName( const char * i_strName )
	{
		int i;
		for( i = 0; i < 41; i++ )
		{
			m_strName[ i ]	= i_strName[ i ];
			if( m_strName[ i ] == '\0' ) break;
		}
		m_strName[ 40 ]		= '\0';
	}
	char					m_strName[ 41 ];
	unsigned char			m_byPad;
};

struct CQ_ExitB
:	public					CPacket
{
	// 571, 4 bytes. The second "exit clan", same reading as 542.
	enum					{ s_nCode = 571 };
};

//
// 584, up to 26 bytes: the search text at +4, char[20]. Variable length, the
// way CQ_Create is: the client trims the tail it does not use.
//
struct CQ_SearchText
:	public					CPacket
{
	enum					{ s_nCode = 584 };

	void					SetText( const char * i_strText )
	{
		int i;
		for( i = 0; i < 20; i++ )
		{
			m_strText[ i ]	= i_strText[ i ];
			if( m_strText[ i ] == '\0' ) break;
		}
		m_strText[ 19 ]		= '\0';
		this->SetLength( sizeof( CQ_SearchText ) - ( 20 - 1 - i ) );
	}
	const char *			GetText() { return m_strText; }
	char					m_strText[ 20 ];
};

//
// 644, 46 bytes: the member to remove at +4, char[41], one byte of padding.
// "Clan kick". The field is a name; it is matched against the member's user_no
// and against the member's nick, because the client draws nicks.
//
struct CQ_Kick
:	public					CPacket
{
	enum					{ s_nCode = 644 };

	void					SetName( const char * i_strName )
	{
		int i;
		for( i = 0; i < 41; i++ )
		{
			m_strName[ i ]	= i_strName[ i ];
			if( m_strName[ i ] == '\0' ) break;
		}
		m_strName[ 40 ]		= '\0';
	}
	char					m_strName[ 41 ];
	unsigned char			m_byPad;
};

struct CQ_MemberListB
:	public					CPacket
{
	// 647, 4 bytes. A second member list request, header only.
	enum					{ s_nCode = 647 };
};

struct CQ_EmblemUpdate
:	public					CPacket
{
	// 659, 4 bytes. "Emblem update". No body, so it can only be a request to
	// refresh what the window draws; answered with the clan info.
	enum					{ s_nCode = 659 };
};

//
// 672, up to 26 bytes: the new clan name at +4, char[20]. Variable length.
//
struct CQ_Rename
:	public					CPacket
{
	enum					{ s_nCode = 672 };

	void					SetName( const char * i_strName )
	{
		int i;
		for( i = 0; i < 20; i++ )
		{
			m_strName[ i ]	= i_strName[ i ];
			if( m_strName[ i ] == '\0' ) break;
		}
		m_strName[ 19 ]		= '\0';
		this->SetLength( sizeof( CQ_Rename ) - ( 20 - 1 - i ) );
	}
	const char *			GetName() { return m_strName; }
	char					m_strName[ 20 ];
};

struct CQ_ClanProfile
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 17 };

	void					SetUserNo( const char * i_strUserNo )
	{
		int i;
		for( i = 0; i < 20; i++ )
		{
			m_strUserNo[ i ] = i_strUserNo[ i ];
			if( m_strUserNo[ i ] == '\0' ) break;
		}
		m_strUserNo[ 19 ]	= '\0';
		this->SetLength( sizeof( CQ_ClanProfile ) - ( 20 - 1 - i ) );
	}
	char					m_strUserNo[ 20 ];
};

struct SN_ClanProfile
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 18 };

	void					SetTable( const char * pTable )
	{
		int i;
		for( i = 0; i < 2048 - 1; i++ )
		{
			m_strTable[ i ]	= pTable[ i ];
			if( m_strTable[ i ] == '\0' ) break;
		}
		m_strTable[ 2048 - 1 ] = '\0';
		this->SetLength( sizeof( SN_ClanProfile ) - ( 2048 - 1 - i ) );
	}
	char					m_strTable[ 2048 ];
};

//
// ---- the client's own clan wire -------------------------------------------
//
// The shipped client does not know 800-818. Its clan namespace is 5xx: it sends
// the requests in the low 5xx range and reads its answers from the codes below.
// Every offset here was measured from the client's receive handlers, not guessed:
// the handler that reads the field is named beside it. A code the client does not
// dispatch lands in the block that prints "[ERROR] Unknown Packet Command", which
// is what every 8xx clan reply does today.
//
// The offsets are from the start of the frame, so +4 is the first byte after the
// two-word header, and the compiler's own alignment supplies the padding the
// client skips (a byte at +4 is followed by a dword at +8).
//

//
// 520, the generic clan answer. Byte result at +4; the client reads a clan name
// at +0x44 for the success text "Congratulations! Clan '%s' has been created
// successfully!" (block 0x10157aa3).
//
struct SN_ClanResult
:	public					CPacket
{
	enum					{ s_nCode = 520 };

	unsigned char			m_byResult;
	unsigned char			m_byPad[ 0x44 - 5 ];
	char					m_strName[ 41 ];
	unsigned char			m_byPad2;

	void					SetName( const char * i_strName )
	{
		int i;
		for( i = 0; i < 41; i++ )
		{
			m_strName[ i ]	= i_strName[ i ];
			if( m_strName[ i ] == '\0' ) break;
		}
		m_strName[ 40 ]		= '\0';
	}
};

//
// 538, a clan chat line: the text at +4, which the client formats with "[%s]     "
// (block 0x101556a8). The window keeps chat and notices on this one line.
//
struct SN_ClanChat
:	public					CPacket
{
	enum					{ s_nCode = 538 };

	void					SetText( const char * pText )
	{
		int i;
		for( i = 0; i < 200; i++ )
		{
			m_strText[ i ]	= pText[ i ];
			if( m_strText[ i ] == '\0' ) break;
		}
		m_strText[ 200 - 1 ] = '\0';
		this->SetLength( sizeof( SN_ClanChat ) - ( 200 - 1 - i ) );
	}
	char					m_strText[ 200 ];
};

//
// 540, the clan window's contents. The client reads, in this order (block
// 0x1015575a): the clan name at +4 (41), the owner at +0x2d (41), the notice at
// +0x56 (200), then Members +0x120, Win +0x124, Lose +0x128, OwnerGrade +0x12c,
// EmblemBack +0x130, Emblem +0x138, EmblemBackId +0x13c, EmblemId +0x140.
// It is 324 bytes, so the transport splits it into 200-byte assemble frames,
// which is the normal path for a packet this size on this client.
//
struct SN_ClanInfo
:	public					CPacket
{
	enum					{ s_nCode = 540 };

	char					m_strName[ 41 ];		// +4
	char					m_strOwner[ 41 ];		// +0x2d
	char					m_strNotice[ 200 ];		// +0x56
	unsigned char			m_byPad[ 2 ];			// +0x11e
	int						m_nMembers;				// +0x120
	int						m_nWin;					// +0x124
	int						m_nLose;				// +0x128
	int						m_nOwnerGrade;			// +0x12c
	int						m_nEmblemBack;			// +0x130
	int						m_nReserved;			// +0x134, read by nothing the client logs
	int						m_nEmblem;				// +0x138
	int						m_nEmblemBackId;		// +0x13c
	int						m_nEmblemId;			// +0x140
};

//
// 526, the master's invitation, 108 bytes. Measured from the client's sender at
// 0x1014dc20: it takes three strings (master, invitee, clan) and packs them with
// the helper at 0x10162170, which writes the first at dest+5 (40 chars), the
// second at dest+0x2e (40) and the third at dest+0x57 (21), and the spec it
// sends from (+0x1d44) declares 0x6c = 108 bytes. The byte at +4 is never set by
// that sender, so it goes out 0.
//
struct CQ_Invite
:	public					CPacket
{
	enum					{ s_nCode = 526 };

	unsigned char			m_byPad0;
	char					m_strMaster[ 41 ];		// +5
	char					m_strInvitee[ 41 ];		// +0x2e
	char					m_strClan[ 21 ];		// +0x57
};

//
// 545 is the invitation itself, not only the ack: the client's handler at
// 0x1014dd90 logs "[NETWORK] Received Clan Invite Ack - Result: %d" with the
// byte at +4, and when that byte is 0 it copies the name at +5 and shows
// "%s invited you to join clan '%s'.\nDo you want to accept?" with a Yes that
// sends 546. So result 0 means "you are invited by the name at +5"; a non-zero
// result is the failure text for an accept. The clan name in that dialog comes
// from the client's own literal "Unknown" (0x102f3e38), never from the frame.
//
// 545, the answer to an invite accept: result at +4, the clan name at +5
// (block 0x10154eaf, "[NETWORK] Received Clan Invite Ack - Result: %d").
//
struct SN_InviteAck
:	public					CPacket
{
	enum					{ s_nCode = 545 };

	unsigned char			m_byResult;
	char					m_strName[ 41 ];
	unsigned char			m_byPad;

	void					SetName( const char * i_strName )
	{
		int i;
		for( i = 0; i < 41; i++ )
		{
			m_strName[ i ]	= i_strName[ i ];
			if( m_strName[ i ] == '\0' ) break;
		}
		m_strName[ 40 ]		= '\0';
	}
};

//
// 552, a member joined: the text at +4, which the client shows as
// "%s has joined the clan" (block 0x10155154).
//
struct SN_ClanJoin
:	public					CPacket
{
	enum					{ s_nCode = 552 };

	void					SetText( const char * pText )
	{
		int i;
		for( i = 0; i < 64; i++ )
		{
			m_strText[ i ]	= pText[ i ];
			if( m_strText[ i ] == '\0' ) break;
		}
		m_strText[ 64 - 1 ] = '\0';
		this->SetLength( sizeof( SN_ClanJoin ) - ( 64 - 1 - i ) );
	}
	char					m_strText[ 64 ];
};

//
// 554, the answer to an emblem create: result at +4, background id at +8, logo
// id at +0xc (block 0x1015621f, "Recv EmblemCreate - Result(%d) BG(%d) Logo(%d)").
//
struct SN_EmblemCreate
:	public					CPacket
{
	enum					{ s_nCode = 554 };

	unsigned char			m_byResult;
	unsigned char			m_byPad[ 3 ];
	int						m_nBack;
	int						m_nLogo;
};

//
// 583, the member list. Byte at +4 (the client switches on it over 0..3), the row
// count at +8, and the rows themselves at +0xc (block 0x10156022, which hands the
// text to 0x100af320 and then reads the count it leaves behind).
//
struct SN_ClanMembers
:	public					CPacket
{
	enum					{ s_nCode = 583 };

	unsigned char			m_byResult;
	unsigned char			m_byPad[ 3 ];
	int						m_nCount;
	char					m_strTable[ 400 ];

	void					SetTable( const char * pTable, int i_nCount )
	{
		int i;
		for( i = 0; i < 400 - 1; i++ )
		{
			m_strTable[ i ]	= pTable[ i ];
			if( m_strTable[ i ] == '\0' ) break;
		}
		m_strTable[ 400 - 1 ] = '\0';
		m_nCount			= i_nCount;
		this->SetLength( sizeof( SN_ClanMembers ) - ( 400 - 1 - i ) );
	}
};

//
// 585, the search answer: result at +4, then one clan record (block 0x10155211,
// "Recv SC_SearchClan result=%d"). The window's search is a popup that shows one
// clan - it carries BGSEARCH.dtx and a "Clan not found." line - so the server
// answers one record and not a list.
//
struct SN_ClanSearch
:	public					CPacket
{
	enum					{ s_nCode = 585 };

	unsigned char			m_byResult;
	unsigned char			m_byPad[ 3 ];
	int						m_nClanNo;				// +8
	int						m_nLeaderGrade;			// +0xc
	int						m_nMembers;				// +0x10
	int						m_nWin;					// +0x14
	int						m_nLose;				// +0x18
	int						m_nEmblemBack;			// +0x1c
	int						m_nEmblem;				// +0x20
	int						m_nEmblemBackId;		// +0x24
	int						m_nEmblemId;			// +0x28
	char					m_strName[ 21 ];		// +0x2c
	char					m_strNotice[ 64 ];		// +0x41
};

//
// 595, the answer to a clan effect: result at +4, the effect id at +8
// (block 0x10154734, "Clan Effect #%d has been applied to your account!").
//
struct SN_ClanEffect
:	public					CPacket
{
	enum					{ s_nCode = 595 };

	unsigned char			m_byResult;
	unsigned char			m_byPad[ 3 ];
	int						m_nEffect;
};

//
// 649, the answer to a clan mark change: result at +4, then the two background
// ids at +8 and +0xc and the two emblem ids at +0x10 and +0x14 (handler
// 0x10159890, "Recv ChangeClanMark - Result(%d) Back(%d/%d) Emblem(%d/%d)").
//
struct SN_ClanMark
:	public					CPacket
{
	enum					{ s_nCode = 649 };

	unsigned char			m_byResult;
	unsigned char			m_byPad[ 3 ];
	int						m_nBack1;
	int						m_nBack2;
	int						m_nEmblem1;
	int						m_nEmblem2;
};

//
// 673, the answer to a rename: result at +4, the new name at +5 (block
// 0x101564ff, "Recv ChangeClanName - Result(%d) Clan(%s)").
//
struct SN_ClanName
:	public					CPacket
{
	enum					{ s_nCode = 673 };

	unsigned char			m_byResult;
	char					m_strName[ 41 ];
	unsigned char			m_byPad;

	void					SetName( const char * i_strName )
	{
		int i;
		for( i = 0; i < 41; i++ )
		{
			m_strName[ i ]	= i_strName[ i ];
			if( m_strName[ i ] == '\0' ) break;
		}
		m_strName[ 40 ]		= '\0';
	}
};

//
// 674, the rename broadcast: "ClanNameChanged %s -> %s", the old name at +4 and
// the new one at +0x2d (block 0x1015664a).
//
struct SN_ClanNameChanged
:	public					CPacket
{
	enum					{ s_nCode = 674 };

	char					m_strOld[ 41 ];
	char					m_strNew[ 41 ];
};

//
// ---- the five pass-2 requests, at the sizes the client builds ---------------
//

//
// 546, 88 bytes: a byte at +4 and the clan name at +5 (builder 0x1014dcf0,
// "Sending Clan Invite Accept for clan: %s").
//
struct CQ_InviteAccept
:	public					CPacket
{
	enum					{ s_nCode = 546 };

	unsigned char			m_byType;
	char					m_strName[ 41 ];
	unsigned char			m_byPad[ 88 - 4 - 1 - 41 ];
};

//
// 582, 52 bytes: a dword at +4, the selector byte at +8 (the builder maps its
// tab argument 0/1/2 to 1/3/2) and the name at +9 (builder 0x1014e040,
// "Requesting clan member list").
//
struct CQ_MemberListSel
:	public					CPacket
{
	enum					{ s_nCode = 582 };

	int						m_nClanNo;
	unsigned char			m_bySelector;
	char					m_strName[ 41 ];
	unsigned char			m_byPad[ 52 - 4 - 4 - 1 - 41 ];
};

//
// 553, 12 bytes: background id at +4, logo id at +8, both 1..9 (the builder
// rejects anything else with "Invalid background ID: %d (must be 1-9)").
//
struct CQ_EmblemCreate
:	public					CPacket
{
	enum					{ s_nCode = 553 };

	int						m_nBack;
	int						m_nLogo;
};

//
// 594, 8 bytes: the effect id at +4 ("Send SetClanEffect: %d").
//
struct CQ_SetClanEffect
:	public					CPacket
{
	enum					{ s_nCode = 594 };

	int						m_nEffect;
};

//
// 648, 20 bytes: four dwords, the two background ids then the two emblem ids
// ("CS_ChangeClanMark - Back:%d/%d Emblem:%d/%d").
//
struct CQ_ChangeMark
:	public					CPacket
{
	enum					{ s_nCode = 648 };

	int						m_nBack1;
	int						m_nBack2;
	int						m_nEmblem1;
	int						m_nEmblem2;
};

} /* Clan */				} /* Service */				} /* Packet */

