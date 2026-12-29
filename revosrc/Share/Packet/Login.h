#pragma once

#ifdef _SERVER

	#include "../../Jolyo/NJean/Application/Packet.h"
	#include "../LogicObject/Player/Type.h"
	#include "../LogicObject/Player/Character.h"
	#include "../LogicObject/Player/Result.h"
	#include "../LogicObject/Player/Stock.h"

#elif _TESTCLIENT

	#include "../../../SAClient/Network/NJean/Application/Packet.h"
	#include "../LogicObject/Player/Type.h"
	#include "../LogicObject/Player/Character.h"
	#include "../LogicObject/Player/Result.h"
	#include "../LogicObject/Player/Stock.h"

#else

	#include "../Lib_Network/NJean/Application/Packet.h"
	#include "../Lib_LogicObject/Player/Type.h"
	#include "../Lib_LogicObject/Player/Character.h"
	#include "../Lib_LogicObject/Player/Result.h"
	#include "../Lib_LogicObject/Player/Stock.h"

#endif

namespace Packet {			namespace Login {

enum						{ s_nLoginCode	= 100 };

struct CQ_Login
:	public					CPacket
{
	enum					{ s_nCode = s_nLoginCode + 0, };

	typedef					::LogicObject::Player::Type
							TYPE;

	void					Set( const char * i_strIP, const char * i_strUserNo, const char * i_strMemo )
	{
		int i;
		for( i = 0; i < TYPE::s_nIP; i++ )
		{
			m_strIP[ i ]	= i_strIP[ i ];
			if( m_strIP[ i ] == '\0' )
			{
				break;
			}
		}
		m_strIP[ TYPE::s_nIP - 1 ] = '\0';

		for( i = 0; i < TYPE::s_nUserNo; i++ )
		{
			m_strUserNo[ i ]= i_strUserNo[ i ];
			if( m_strUserNo[ i ] == '\0' )
			{
				break;
			}
		}
		m_strUserNo[ TYPE::s_nUserNo - 1 ] = '\0';

		for( i = 0; i < 600 + 1; i++ )
		{
			m_strMemo[ i ]= i_strMemo[ i ];
			if( m_strMemo[ i ] == '\0' )
			{
				break;
			}
		}
		m_strMemo[ 600 ] = '\0';

		this->SetLength( sizeof( CQ_Login ) - ( 601 - 1 - i ) );
	}

	const char *			GetIP() { return m_strIP; }
	const char *			GetUserNo() { return m_strUserNo; }
	const char *			GetMemo() { return m_strMemo; }

private:
	char					m_strIP[ TYPE::s_nIP ];
	char					m_strUserNo[ TYPE::s_nUserNo ];
	char					m_strMemo[ 601 ];

};

struct SA_Login
:	public					CPacket
{
	enum					{ s_nCode = s_nLoginCode + 1, };

	struct E_RESULT {		enum ENUM {
		SUCCESS				= 0,

		FAIL_LOGINED,
		FAIL_LOGINED_DB,
		FAIL_WRONG_ID,
		FAIL_DB,
		FAIL_ADO,
		FAIL_QUERY,
		FAIL_DB_ERROR,

		FAIL_NETMARBLE_TIMEOUT,		// 로그인 시간이 만료되었습니다. 넷마블 웹페이지에서 다시 로그인해주시기 바랍니다
		FAIL_NETMARBLE_DEC,			// 넷마블 복호화 인증 실패
		FAIL_NETMARBLE_WRONG_IP,	// 넷마블 아이피 실패

	}; /* ENUM */			}; /* E_RESULT */

	unsigned char			m_byResult;
	int						m_nIndex;
};

struct SN_Nick
	:	public					CPacket
{
	enum					{ s_nCode = s_nLoginCode + 2, };

	struct E_RESULT {		enum ENUM {
		FAIL_ADO			= 1,
		FAIL_DB1,
		FAIL_DB2,
		FAIL_DB3,
		FAIL_LOGINED,
		EMPTY,
		EXIST,
		BAD_NAME,

	}; /* ENUM */			}; /* E_RESULT */

	unsigned char			m_byResult;
};

struct CN_Nick
	:	public					CPacket
{
	enum					{ s_nCode = s_nLoginCode + 3, };

	typedef					::LogicObject::Player::Type
		TYPE;

	void					Set( const char * i_strNick )
	{
		int i;
		for( i = 0; i < TYPE::s_nUserNick; i++ )
		{
			m_strNick[ i ]= i_strNick[ i ];
			if( m_strNick[ i ] == '\0' )
			{
				break;
			}
		}
		m_strNick[ TYPE::s_nUserNick - 1 ] = '\0';

		this->SetLength( sizeof( CN_Nick ) - ( TYPE::s_nUserNick - 1 - i ) );
	}

	const char *			GetNick() { return m_strNick; }

private:
	char					m_strNick[ TYPE::s_nUserNick ];
};

struct SN_Character
:	public					CPacket
{
	enum					{ s_nCode = s_nLoginCode + 4, };

	struct E_RESULT {		enum ENUM {
		FAIL_ADO			= 1,
		FAIL_DB1,
		FAIL_DB2,
		FAIL_DB3,
		EMPTY,
		
	}; /* ENUM */			}; /* E_RESULT */

	unsigned char			m_byResult;
	int						m_nIndex;
};

struct CN_Character
:	public					CPacket
{
	enum					{ s_nCode = s_nLoginCode + 5, };

	typedef					::LogicObject::Player::Character
							CHARACTER;

	CHARACTER				stRed;
	CHARACTER				stBlue;
};

// The property packet, laid out to the offsets the SAREVO client parses,
// taken from the client binary and not from the stock struct:
// grade byte 0x1C, nick char[41] 0x1D, clan char[26] 0x46, five int32
// emblems 0x60..0x73, exp 0x78, money 0x80, cash 0x88, kill 0x90, death 0x94,
// win 0xA0, lose 0xA4, draw 0xA8, three unknown dwords 0xBC/0xC0/0xF8, a
// delimited skill-name string 0xFC, age 0x128, real 0x129, server name
// char[64] 0x12B. The frame ends at 0x12B + 64 = 363 bytes and everything the
// server has no data for stays zero. Packed so the offsets are exactly these,
// and Packet::Builder::Build zeroes every byte before it is filled.
#pragma pack(push, 1)
struct SN_MyProperty
:	public					CPacket
{
	enum					{ s_nCode = s_nLoginCode + 6, };

	void					Set( const char * strServerName, const char * strID )
	{
		int i;
		for( i = 0; i < 63 && strServerName[ i ] != '\0'; i++ )
		{
			m_strServer[ i ] = strServerName[ i ];
		}
		m_strServer[ i ] = '\0';

		this->SetLength( sizeof( SN_MyProperty ) );
	}

	// the client reads the red character as three int32 at 0x04 and the blue as
	// three int32 at 0x10, and uses the first of each as that team's model id
	int						m_nRedModel;			// 0x04
	int						m_nRedHeadSkin;			// 0x08
	int						m_nRedBodySkin;			// 0x0C
	int						m_nBlueModel;			// 0x10
	int						m_nBlueHeadSkin;		// 0x14
	int						m_nBlueBodySkin;		// 0x18
	unsigned char			m_byGrade;				// 0x1C
	char					m_strNick[ 41 ];		// 0x1D
	char					m_strClan[ 26 ];		// 0x46
	int						m_nEmblem[ 5 ];			// 0x60
	unsigned char			m_aPad1[ 4 ];			// 0x74
	__int64					m_llExp;				// 0x78
	__int64					m_llMoney;				// 0x80
	__int64					m_llCash;				// 0x88
	int						m_nKill;				// 0x90
	int						m_nDeath;				// 0x94
	unsigned char			m_aPad2[ 8 ];			// 0x98
	int						m_nWin;					// 0xA0
	int						m_nLose;				// 0xA4
	int						m_nDraw;				// 0xA8
	unsigned char			m_aPad3[ 0x10 ];		// 0xAC
	unsigned int			m_dwBC;					// 0xBC
	unsigned int			m_dwC0;					// 0xC0
	unsigned char			m_aPad4[ 0x34 ];		// 0xC4
	unsigned int			m_dwF8;					// 0xF8
	char					m_strSkill[ 44 ];		// 0xFC .. 0x127, delimited skill names
	unsigned char			m_byAge;				// 0x128
	unsigned char			m_bRealName;			// 0x129
	unsigned char			m_aPad6[ 1 ];			// 0x12A
	char					m_strServer[ 64 ];		// 0x12B .. 0x16A, 63 plus a terminator
};
#pragma pack(pop)

struct SN_GameResultFail
:	public					CPacket
{
	enum					{ s_nCode = s_nLoginCode + 7, };

	struct E_RESULT {		enum ENUM {
		FAIL_ADO			= 0,
		FAIL_DB1,
		FAIL_DB2,
	}; /* ENUM */			}; /* E_RESULT */

	unsigned char			m_byResult;
};


struct CQ_LoginNetmarble
:	public					CPacket
{
	enum					{ s_nCode = s_nLoginCode + 8, };

	typedef					::LogicObject::Player::Type
							TYPE;

	void					Set( const char * i_strIP, const char * i_strCpCookie, const char * i_strMemo )
	{
		int i;
		for( i = 0; i < TYPE::s_nIP; i++ )
		{
			m_strIP[ i ]	= i_strIP[ i ];
			if( m_strIP[ i ] == '\0' )
			{
				break;
			}
		}
		m_strIP[ TYPE::s_nIP - 1 ] = '\0';

		//int nLen = 0;

		//for( i = 0; i < 1024 * 2; i++ )
		//{
		//	m_strCpCookie[ i ]= i_strCpCookie[ i ];
		//	if( m_strCpCookie[ i ] == '\0' )
		//	{
		//		break;
		//	}
		//	nLen ++;
		//}
		//m_strCpCookie[ 1024 * 2 - 1 ] = '\0';


		//for( i = 0; i < 600 + 1; i++ )
		//{
		//	m_strMemo[ i ]= i_strMemo[ i ];
		//	if( m_strMemo[ i ] == '\0' )
		//	{
		//		break;
		//	}
		//	nLen ++;
		//}
		//m_strMemo[ 600 ] = '\0';

//		this->SetLength( sizeof( CQ_Login ) - ( 601 - 1 - i ) );

//		this->SetLength( sizeof( CQ_LoginNetmarble ) - ( 1024 * 2 - 1 + 601 - 1 - nLen ) );
	
	
//		int i;
		for( i = 0; i < 1024 * 2; i++ )
		{
			m_strBuff[ i ]	= i_strCpCookie[ i ];
			if( m_strBuff[ i ] == '\0' )
			{
				break;
			}
		}
		m_byCpCookie		= i + 1;

		for( i = m_byCpCookie; i < 601; i++ )
		{
			m_strBuff[ i ]= i_strMemo[ i - m_byCpCookie ];
			if( m_strBuff[ i ] == '\0' )
			{
				break;
			}
		}
		m_strBuff[ i ] = '\0';

		this->SetLength( sizeof( CQ_LoginNetmarble ) - ( 2048 + 601 - 1 - i ) );
	}

	const char *			GetIP() { return m_strIP; }
//	const char *			GetCpCookie() { return m_strCpCookie; }
	const char *			GetCpCookie() { return m_strBuff; }
	const char *			GetMemo() { return & m_strBuff[ m_byCpCookie ]; }

private:
	char					m_strIP[ TYPE::s_nIP ];
	unsigned char			m_byCpCookie;
	char					m_strBuff[ 1024 * 2 + 601 ];
};

struct SN_Ranking
:	public					CPacket
{
	enum					{ s_nCode = s_nLoginCode + 9, };

	void					SetText( const char * i_strText )
	{
		int i;
		for( i = 0; i < 257; i++ )
		{
			m_strText[ i ]	= i_strText[ i ];
			if( m_strText[ i ] == '\0' )
			{
				break;
			}
		}
		m_strText[ i ] = '\0';

		this->SetLength( sizeof( SN_Ranking ) - ( 257 - 1 - i ) );
	}

	char					m_strText[ 257 ];

};

} /* Login */				} /* Packet */
