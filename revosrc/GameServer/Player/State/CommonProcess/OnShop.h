#pragma once

#include "../../Memento.h"

namespace Application {		namespace Packets {
struct CPacket;
} /* Packets */				} /* Application */

namespace Dispatcher {
class IQuery;
} /* Dispatcher */

namespace GameServer {		namespace Player {			namespace State {
namespace CommonProcess {

//
// The client's item service (700-738): the shop, the inventory list, the buy
// and the discard requests.
//
// It lives here, not in a state, because the same commands arrive in two
// states: the client opens the shop from the main screen, where the server is
// in Ready, and it can also open it from the lobby, where the server is in
// Lobby. Both states route the range here.
//
class OnShop
{
public:
	typedef					::Application::Packets::CPacket
							PACKET;
	typedef					::Dispatcher::IQuery
							IQUERY;

public:
	static CBOOL			Handles( SHORT i_nCommand );
	static void				Execute( Memento * i_pMemento, PACKET * i_pPacket );

	//
	// TRUE when the response belonged to the item service and has been dealt
	// with. The states call this first and fall through to their own handler
	// (or their DEBUG_BREAK) when it is FALSE, so they never have to name
	// Dispatcher::IQuery themselves.
	//
	static CBOOL			OnResponse( Memento * i_pMemento, IQUERY * i_pQuery );

private:
	static void				onEnter( Memento * i_pMemento, PACKET * i_pPacket );
	static void				onExit( Memento * i_pMemento, PACKET * i_pPacket );
	static void				onBuy( Memento * i_pMemento, PACKET * i_pPacket );
	static void				onDiscard( Memento * i_pMemento, PACKET * i_pPacket );
	static void				onInven( Memento * i_pMemento, PACKET * i_pPacket );
	static void				onEquip( Memento * i_pMemento, PACKET * i_pPacket );
	static void				onUnequip( Memento * i_pMemento, PACKET * i_pPacket );

	static void				requestState( Memento * i_pMemento );
	static void				requestBuy( Memento * i_pMemento, char i_cClass1, const char * i_szClass2, int i_nIndex, int i_nPeriod );
	static void				requestDiscard( Memento * i_pMemento, char i_cClass1, const char * i_szClass2, int i_nIndex );
	static void				onStateResponse( Memento * i_pMemento, IQUERY * i_pQuery );
	static void				onBuyResponse( Memento * i_pMemento, IQUERY * i_pQuery );
	static void				onDiscardResponse( Memento * i_pMemento, IQUERY * i_pQuery );
	static void				requestEquip( Memento * i_pMemento, char i_cClass1, const char * i_szClass2, int i_nIndex, int i_nSlot );
	static void				requestUnequip( Memento * i_pMemento, int i_nSlot );
	static void				requestEquipped( Memento * i_pMemento );
	static void				onEquipResponse( Memento * i_pMemento, IQUERY * i_pQuery );
	static void				onUnequipResponse( Memento * i_pMemento, IQUERY * i_pQuery );
	static void				onEquippedResponse( Memento * i_pMemento, IQUERY * i_pQuery );

	static void				castShopTable( Memento * i_pMemento );
	static void				castInventory( Memento * i_pMemento );
	static void				castEquipment( Memento * i_pMemento );

	static void				log( Memento * i_pMemento, const char * i_szFormat, ... );

};

} /* CommonProcess */
} /* State */				} /* Player */				} /* GameServer */
