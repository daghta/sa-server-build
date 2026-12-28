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

} /* Clan */				} /* Service */				} /* Packet */

