#pragma once

#ifdef _SERVER

	#include "../../../../Jolyo/NJean/Application/Packet.h"

#endif

namespace Packet {			namespace Service {			namespace Item {

enum						{ s_nItemCode = 700 };

//
// CN_EnterShop: client asks for the shop list. Sent from the lobby shop button.
//
struct CN_EnterShop
:	public					CPacket
{
	enum					{ s_nCode = s_nItemCode + 0 };
};

//
// SN_Shop: the shop table. One field, a NUL terminated string of rows.
// Row: class1|class2|itemIndex|period|default|buy|price|sortSeq
// Rows are separated by a single CR (0x0D). Do not use CRLF: the client reads
// the next row's class1 immediately after the CR, so a LF would become part of
// class1 and the row would be dropped.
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

} /* Item */				} /* Service */				} /* Packet */
