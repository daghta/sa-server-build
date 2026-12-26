#pragma once

//
// Shop packets. Codes and layout are taken from the client's
// Lib_Packet/Service/Item.h, so every struct here must stay field for field
// identical to the client's. Nothing is invented: 700..718 is the client's
// own numbering.
//

#ifdef _SERVER

	#include "../../../../Jolyo/NJean/Application/Packet.h"

	//
	// The server tree has no LogicObject::Item / LogicObject::Time; the client
	// has them in Lib_LogicObject. The two structs below are byte copies of the
	// client's, which is what the wire cares about:
	//   Item: class1(1) + class2(2) + code(1)          = 4 bytes
	//   Time: year(1) + month(1) + day(1) + hour(1)    = 4 bytes
	// Time stores year - 2000, exactly like the client's Time::SetTime.
	//
	#ifndef SHOP_LOGICOBJECT_TYPES
	#define SHOP_LOGICOBJECT_TYPES

	namespace LogicObject {

	struct Item
	{
		char					m_cClass1;
		char					m_stClass2[ 2 ];
		unsigned char			m_byCode;
	};

	struct Time
	{
		unsigned char			m_byYear;
		unsigned char			m_byMonth;
		unsigned char			m_byDay;
		unsigned char			m_byHour;
	};

	} /* LogicObject */

	#endif

#elif _TESTCLIENT

	#include "../../../../SAClient/Network/NJean/Application/Packet.h"
	#include "../../Lib_LogicObject/Item.h"
	#include "../../Lib_LogicObject/Time.h"

#else

	#include "../../Lib_Network/NJean/Application/Packet.h"
	#include "../../Lib_LogicObject/Item.h"
	#include "../../Lib_LogicObject/Time.h"

#endif

namespace Packet {			namespace Service {			namespace Item {

enum						{ s_nItemCode = 700 };

//
// CN_EnterShop (700): the client asks for the shop. Sent from the lobby shop
// button (CS_EnterShop). The answer is SN_EnterShop and then SN_Shop.
//
struct CN_EnterShop
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 0 };
};

//
// SN_Shop (701): the shop table, one NUL terminated string.
// Row: class1|class2|itemIndex|period|default|buy|price|sortSeq
// Rows end with a single CR (0x0D). CRLF breaks the client's parse: it reads
// the next row's class1 straight after the CR, so the LF becomes part of
// class1 and the row is dropped without a word.
//
struct SN_Shop
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 1 };

	void					SetTable( const char * pTable )
	{
		int i;
		for( i = 0; i < 4096 - 1; i++ )
		{
			m_strTable[ i ]	= pTable[ i ];
			if( m_strTable[ i ] == '\0' )
			{
				break;
			}
		}
		m_strTable[ 4096 - 1 ] = '\0';

		this->SetLength( sizeof( SN_Shop ) - ( 4096 - 1 - i ) );
	}

	char					m_strTable[ 4096 ];
};

//
// SN_EnterShop (702): without this the client never leaves the main screen.
// SC_EnterShop -> ScreenMain::EnterShop -> ScreenInventory::SetShop(true).
//
struct SN_EnterShop
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 2 };
};

//
// CN_ExitShop (703) / SN_ExitShop (704): the client stays on the shop screen
// until SN_ExitShop arrives, whatever its result.
//
struct CN_ExitShop
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 3 };
};

struct SN_ExitShop
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 4 };

	struct E_RESULT {		enum ENUM {
		SUCCESS				= 0,
		FAIL_NOT_EXIST,
		FAIL_DEFICIT,
		FAIL_DB,
	}; /* ENUM */			}; /* E_RESULT */

	unsigned char			m_byResult;
	__int64					m_llRestMoney;
};

//
// CQ_Buy (707): what the client sends when the player confirms a purchase.
// m_nPeriod is the row's period in days and it is what picks the price: the
// catalogue holds one row per weapon per period.
//
struct CQ_Buy
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 7 };

	typedef					::LogicObject::Item
							ITEM;

	ITEM					m_stItem;
	int						m_nPeriod;
	char					m_cDefault;
	char					m_cDisplay;
};

//
// SA_Buy (708): the purchase answer. The client only updates the money and
// shows a message box here; it does NOT add the item to the screen.
//
struct SA_Buy
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 8 };

	struct E_RESULT {		enum ENUM {
		SUCCESS				= 0,
		FAIL_NOT_EXIST,
		FAIL_OWN,
		FAIL_DEFICIT,
		FAIL_DB1,
		FAIL_DB2,
		FAIL_DB3,
	}; /* ENUM */			}; /* E_RESULT */

	unsigned char			m_byResult;
	__int64					m_llRestMoney;
};

//
// SN_AddItem (711): the item itself with its expiry. This is the packet that
// puts the bought weapon in the player's list (SC_AddItem -> AddInvenItem).
//
struct SN_AddItem
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 11 };

	typedef					::LogicObject::Item
							ITEM;
	typedef					::LogicObject::Time
							TIME;

	ITEM					m_stItem;
	TIME					m_stExpireTime;
};

} /* Item */				} /* Service */				} /* Packet */
