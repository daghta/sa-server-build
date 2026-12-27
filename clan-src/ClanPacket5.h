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

	//
	// 180 and not 199: the notice travels back inside one SN_Info frame, and
	// that frame has to stay under 256 bytes (BasePacketSize) whatever the
	// other fields hold. 199 made the worst-case info frame 266 bytes, which
	// runs past the session's receive buffer.
	//
	void					SetNotice( const char * i_strNotice )
	{
		int i;
		for( i = 0; i < 181; i++ )
		{
			m_strNotice[ i ] = i_strNotice[ i ];
			if( m_strNotice[ i ] == '\0' ) break;
		}
		m_strNotice[ 180 ]	= '\0';
		this->SetLength( sizeof( CQ_Notice ) - ( 181 - 1 - i ) );
	}
	char					m_strNotice[ 181 ];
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

