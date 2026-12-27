#pragma once

#ifdef _SERVER

	#include "../../../Jolyo/NJean/Application/Packet.h"

#elif _TESTCLIENT

	#include "../../../../SAClient/Network/NJean/Application/Packet.h"

#else

	#include "../../Lib_Network/NJean/Application/Packet.h"

#endif

//
// Clan service, client side. The codes and the field order must stay identical
// to the server's ClanPacket.h, or the two ends disagree.
//
namespace Packet {			namespace Service {			namespace Clan {

enum						{ s_nClanCode = 800 };

//
// Every request is answered with SN_Result.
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

	char					m_strTable[ 512 ];
};

struct CQ_MemberList
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 4 };
};

//
// userNo|nick|rank  per row, rows separated by CR
//
struct SN_MemberList
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 5 };

	char					m_strTable[ 4096 ];
};

struct CQ_Apply
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 6 };

	void					SetClanNo( int i_nClanNo )
	{
		m_nClanNo	= i_nClanNo;
		this->SetLength( sizeof( CQ_Apply ) );
	}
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

	char					m_strTable[ 2048 ];
};

struct CQ_Chat
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 12 };

	void					SetText( const char * i_strText )
	{
		int i;
		for( i = 0; i < 41; i++ )
		{
			m_strText[ i ] = i_strText[ i ];
			if( m_strText[ i ] == '\0' ) break;
		}
		m_strText[ 41 - 1 ]	= '\0';
		this->SetLength( sizeof( CQ_Chat ) - ( 41 - 1 - i ) );
	}
	char					m_strText[ 41 ];
};

//
// nick + text, so the receiver can print "nick : text"
//
struct SN_Chat
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 13 };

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
// userNo|nick  per row, rows separated by CR
//
struct SN_ApplyList
:	public					CPacket
{
	enum					{ s_nCode = s_nClanCode + 15 };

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
// Clan profile: ask for one member, get one line of text back.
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

	char					m_strTable[ 2048 ];
};

} /* Clan */				} /* Service */				} /* Packet */
