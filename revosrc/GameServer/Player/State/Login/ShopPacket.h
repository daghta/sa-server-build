#pragma once

//
// The client's item service (700-738): the shop, the inventory list, the buy
// and the discard requests.
//
// Everything here is the SAREVO client's own numbering and field offsets, read
// off the client binary. shop-src/ShopPacket.h (the 2009 client's table) was
// wrong in four ways and none of them is carried over:
//
//   - the range is 700-738, not 700-718;
//   - 703 does not exist in this client: it is never sent and never handled,
//     so a handler waiting for it waits forever;
//   - 704 is 32 bytes and goes BOTH ways, not a byte plus one int64;
//   - the 701 catalogue is pipe separated with ten tokens per row, not eight
//     fields ended by CR.
//
// The structs are byte-exact: the padding members are real members, because
// the client reads the same offsets.
//

#ifdef _SERVER

	#include "../../../../Jolyo/NJean/Application/Packet.h"

#endif

namespace Packet {			namespace Service {			namespace Item {

enum						{ s_nItemCode = 700 };

//
// 700, client -> server, 6 bytes.
//   +0x04 BYTE fromTraining (1 when the return screen is 10, else 0)
//   +0x05 BYTE the client never writes
//
struct CN_EnterShop
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 0 };

	unsigned char			m_byFromTraining;
	unsigned char			m_byUnused;
};

//
// 701, server -> client: the shop catalogue.
//
// The client copies the string at +0x04 and strtoks it on a single '|'. It
// throws the first token of the whole string away, then consumes TEN tokens
// per row: the first of the ten is the row's class1 and is discarded too,
// because the parser hardcodes 'W' as class1.
//
// A CR is safe only when a pipe follows it, so this table carries no CR at all.
//
struct SN_Shop
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 1 };

	enum					{ s_nMaxTable = 4096 };

	void					SetTable( const char * i_szTable )
	{
		int i;
		for( i = 0; i < s_nMaxTable - 1; i++ )
		{
			m_szTable[ i ]	= i_szTable[ i ];
			if( m_szTable[ i ] == '\0' )
			{
				break;
			}
		}
		m_szTable[ s_nMaxTable - 1 ] = '\0';

		this->SetLength( sizeof( SN_Shop ) - ( s_nMaxTable - 1 - i ) );
	}

	char					m_szTable[ s_nMaxTable ];
};

//
// 702, server -> client, no body: "Recv EnterShop".
//
// It does not open the shop on its own: its handler waits for the catalogue and
// returns while the item count is zero. 701 and 702 go out together, 701 first.
//
struct SN_EnterShop
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 2 };
};

//
// 704, both ways, 32 bytes: "Recv ExitShop".
//   +0x04 BYTE    result        (zero in the request)
//   +0x05 3 bytes padding
//   +0x08 int64   money
//   +0x10 int64   cash
//   +0x18 BYTE    return screen
//   +0x19 7 bytes to the end
//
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
	unsigned char			m_abPad[ 3 ];
	__int64					m_llMoney;
	__int64					m_llCash;
	unsigned char			m_byReturnScreen;
	unsigned char			m_abTail[ 7 ];
};

//
// 705, server -> client, 11 bytes: the inventory list header.
//   +0x04 SHORT  count (the first value printed; a count is the natural reading)
//   +0x06 BYTE   year - 2000
//   +0x07 BYTE   month
//   +0x08 BYTE   day
//   +0x09 BYTE   hour
//   +0x0A BYTE   minute
//
// The time is five single bytes, not a string: there is no text field and no
// terminator in this packet.
//
struct SN_Inven
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 5 };

	short					m_nCount;
	unsigned char			m_byYear;
	unsigned char			m_byMonth;
	unsigned char			m_byDay;
	unsigned char			m_byHour;
	unsigned char			m_byMinute;
};

//
// 707, client -> server, 28 bytes: the buy request.
//   +0x04/05/06  three class chars
//   +0x08 WORD   item index
//   +0x0C DWORD  period in days
//   +0x10 BYTE   default flag, 'Y' or 'N'
//   +0x11 BYTE   display flag
//   +0x14 DWORD  price
//   +0x18 BYTE   cash flag
//
struct CQ_Buy
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 7 };

	char					m_cClass1;
	char					m_cClass2[ 2 ];
	unsigned char			m_abPad1[ 1 ];
	unsigned short			m_wIndex;
	unsigned char			m_abPad2[ 2 ];
	unsigned int			m_dwPeriod;
	char					m_cDefault;
	char					m_cDisplay;
	unsigned char			m_abPad3[ 2 ];
	unsigned int			m_dwPrice;
	char					m_cCash;
};

//
// 708, server -> client, 24 bytes: the buy answer.
//   +0x04 BYTE  result, 0-6
//   +0x08 int64 money
//   +0x10 int64 cash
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
	unsigned char			m_abPad[ 3 ];
	__int64					m_llMoney;
	__int64					m_llCash;
};

//
// 710, server -> client, 5 bytes: the discard answer.
//   +0x04 BYTE result, a four-way switch on 0..3
//
struct SA_Discard
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 10 };

	unsigned char			m_byResult;
};

//
// 711, server -> client, one inventory row.
//   +0x04 BYTE  class char 1
//   +0x05 BYTE  class char 2
//   +0x06 BYTE  class char 3
//   +0x07       padding
//   +0x08 WORD  item index
//   +0x0A BYTE  year - 2000
//   +0x0B BYTE  month
//   +0x0C BYTE  day
//   +0x0D BYTE  hour
//   +0x0E       padding
//   +0x0F       padding
//   +0x10 DWORD days
//   +0x14 BYTE  flag, printed as TRUE or FALSE: 0 or 1
//
// The padding is real: the dword at +0x10 is four-aligned, so a struct that
// puts days straight after the hour byte shifts the whole row.
//
struct SN_AddItem
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 11 };

	char					m_cClass1;
	char					m_cClass2;
	char					m_cClass3;
	unsigned char			m_byPad1;
	unsigned short			m_wIndex;
	unsigned char			m_byYear;
	unsigned char			m_byMonth;
	unsigned char			m_byDay;
	unsigned char			m_byHour;
	unsigned char			m_byPad2;
	unsigned char			m_byPad3;
	unsigned int			m_dwDays;
	unsigned char			m_byFlag;
};

//
// 712, server -> client, 10 bytes: an item left the inventory.
//   +0x04/05/06 three class chars, +0x07 padding, +0x08 WORD item index
//
struct SN_RemoveItem
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 12 };

	char					m_cClass1;
	char					m_cClass2;
	char					m_cClass3;
	unsigned char			m_byPad;
	unsigned short			m_wIndex;
};

//
// 709, client -> server, 10 bytes: the discard request.
//   +0x04/05/06 three class chars
//   +0x08 WORD  item index
//
struct CQ_Discard
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 9 };

	char					m_cClass1;
	char					m_cClass2[ 2 ];
	unsigned char			m_abPad[ 1 ];
	unsigned short			m_wIndex;
};

//
// 706, client -> server: the client opened the inventory screen (CS_Inven).
// The body is not read. SAREVO fills it with a screen flag and the account
// index, and neither is measurable from the client modules shipped here, so
// the handler answers on the command alone rather than on an invented layout.
//
struct CS_Inven
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 6 };
};

//
// 713, server -> client, 30 bytes: the equipped set.
//   +0x04 BYTE  count
//   +0x05       padding
//   +0x06 WORD  code 1
//   +0x08 WORD  code 2 ... through +0x1C WORD code 12
//
// The twelve codes are words, two bytes each, which is what the 2009 struct
// got wrong. Measured from the client's dispatch: 713 routes to 0x1015764f ->
// 0x1015b650, which logs "[NETWORK] Recv Equipments(%d)" and reads the count
// at +4 and the twelve words from +6. 714 has no handler at all - its dispatch
// entry points at the unknown-command stub - so this is 713 and nothing else.
//
struct SN_Equipment
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 13 };

	unsigned char			m_byCount;
	unsigned char			m_byPad;
	unsigned short			m_wCode[ 12 ];
};

//
// 715, client -> server, 12 bytes: equip the item in the given slot.
//   +0x04 BYTE  slot index, the client range-checks it 0..11
//   +0x05       padding
//   +0x06 BYTE  class char 1
//   +0x07 BYTE  class char 2
//   +0x08 BYTE  class char 3
//   +0x09       padding
//   +0x0A WORD  item index
//
// Measured from the client's builder at 0x1014d430: command 0x2cb, length 12,
// and the log "[NETWORK] Send AddEquip %c|%c%c Idx(%d) SlotIdx(%d)" - the
// value it calls Idx is the word at +0x0a and the one it calls SlotIdx is the
// byte at +4. Fifteen callers, all in the inventory and equipment screens, so
// this fires from the equip screen in the shipped client.
//
struct CQ_AddEquipment
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 15 };

	unsigned char			m_byIndex;
	unsigned char			m_byPad;
	char					m_cClass1;
	char					m_cClass2;
	char					m_cClass3;
	unsigned char			m_byPad2;
	unsigned short			m_wIndex;
};

//
// 716, server -> client, 8 bytes: the equip answer.
//   +0x04 BYTE  result, 0 success, 1 no such item in the inventory, 2 wrong slot
//   +0x05 BYTE  slot index
//   +0x06 WORD  item index
//
// Measured from the client's answer handler: the result at +4 drives a three
// way switch, the slot comes from +5 and the item index is a word at +6.
//
struct SA_AddEquipment
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 16 };

	struct E_RESULT {		enum ENUM {
		SUCCESS				= 0,
		FAIL_NO_INVEN,
		FAIL_WRONG_INDEX,
	}; /* ENUM */			}; /* E_RESULT */

	unsigned char			m_byResult;
	unsigned char			m_byIndex;
	unsigned short			m_wCode;
};

//
// 717, client -> server, 6 bytes: take the item out of the given slot.
//   +0x04 BYTE slot index, +0x05 padding
//
// Length 6 measured from the same client table. Implemented although the
// client source's CNetwork::CS_RemoveEquipment() is an empty function, so the
// shipped client never sends this request: the handler is here so the
// namespace is complete, not because a player can reach it today.
//
struct CQ_RemoveEquipment
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 17 };

	unsigned char			m_byIndex;
	unsigned char			m_byPad;
};

//
// 718, server -> client, 6 bytes: the unequip answer.
//   +0x04 BYTE result, +0x05 BYTE slot index
//
struct SA_RemoveEquipment
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 18 };

	struct E_RESULT {		enum ENUM {
		SUCCESS				= 0,
		FAIL_NOT_EQUIPPED,
		FAIL_DB,
	}; /* ENUM */			}; /* E_RESULT */

	unsigned char			m_byResult;
	unsigned char			m_byIndex;
};

} /* Item */				} /* Service */				} /* Packet */
