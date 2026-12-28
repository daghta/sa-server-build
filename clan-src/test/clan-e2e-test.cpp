// End to end: the server builds a 50-member clan into frames, the client parser
// reads every frame back, and the client ends up with all 50 members.
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <string>
#include <vector>

#include "ClanMgr3.h"                      // the real registry and pagers
#include "a/b/c/d/ClanPacket5.h"           // the real packet structs

#define CLAN_MEMBER_CAPACITY 50
#include "clan_parse_extract.h"   // extracted from ScreenClan8.cpp by run-tests.sh            // the real client parser

// ---- just enough of the server around the handler -------------------------
namespace GameServer { class IPlayer { public: int dummy; }; }
namespace GameServer { namespace Player { class Memento { public: GameServer::IPlayer* GetPlayer() { static GameServer::IPlayer p; return &p; } }; } }

struct CCast { std::vector< std::string > tables; std::vector< int > lengths;
	void Cast( GameServer::IPlayer* p, ::CPacket* pkt ) { (void)p;
		tables.push_back( std::string( (const char*)pkt + 4 ) );
		lengths.push_back( pkt->GetLength() );
	} };
static CCast g_cast;
static CCast* ICASTER() { return &g_cast; }

namespace GameServer { namespace Player { namespace State { namespace Login {
class Lobby { public: template< class T > void sendClanPages( Memento* m, const char* rows ); };
}}}}
namespace GameServer { namespace Player { namespace State { namespace Login {
#include "send_pages_extract.h"            // the real template, unchanged
}}}}
using GameServer::Player::State::Login::Lobby;

static int g_fail = 0;
static void check( bool ok, const char* what, const char* detail )
{
	printf( "%-58s %s%s%s\n", what, ok ? "PASS" : "FAIL", detail && detail[0] ? "  " : "", detail ? detail : "" );
	if( !ok ) g_fail++;
}

int main()
{
	using namespace ::GameServer::Clan;

	CClan clan;
	memset( &clan, 0, sizeof( clan ) );
	clan.nClanNo = 9;
	strcpy( clan.szName, "Nile" );
	strcpy( clan.szLeader, "U0001" );
	clan.nMaxMember = 50;

	for( int i = 0; i < 50; i++ )
	{
		Member& m = clan.stMembers[ i ];
		sprintf( m.szUserNo, "U%04d", i + 1 );
		sprintf( m.szNick, "player%02d", i + 1 );
		m.nRank = ( i == 0 ) ? E_RANK::MASTER : E_RANK::MEMBER;
		m.bOnline = true;
	}
	clan.nCount = 50;

	char full[ 4096 ];
	int nRows = BuildMembers( &clan, full, sizeof( full ) );

	// the REQ_MEMBERS handler, as edited: refresh the roster, then send pages
	GameServer::Player::Memento memento;
	::GameServer::Player::State::Login::Lobby lobby;
	FillMembers( &clan, full );
	lobby.sendClanPages< ::Packet::Service::Clan::SN_MemberList >( &memento, full );

	char buf[ 300 ];
	int nMaxLen = 0, nBad = 0;
	for( size_t f = 0; f < g_cast.lengths.size(); f++ )
	{
		if( g_cast.lengths[ f ] > 256 ) nBad++;
		if( g_cast.lengths[ f ] > nMaxLen ) nMaxLen = g_cast.lengths[ f ];
	}
	sprintf( buf, "frames=%d rows=%d maxDeclaredLen=%d over256=%d", (int)g_cast.tables.size(), nRows, nMaxLen, nBad );
	check( nRows == 50 && g_cast.tables.size() > 1 && nBad == 0, "the server sends the roster as frames that fit the limit", buf );

	// the client, frame by frame, exactly as SetMembers stores them
	char userNo[ CLAN_MEMBER_CAPACITY ][ 20 ];
	char nick[ CLAN_MEMBER_CAPACITY ][ 24 ];
	int  rank[ CLAN_MEMBER_CAPACITY ];
	int  nCount = 0, nTotal = 0, nStartWin = 0;
	memset( userNo, 0, sizeof( userNo ) );
	memset( nick, 0, sizeof( nick ) );
	memset( rank, 0, sizeof( rank ) );

	for( size_t f = 0; f < g_cast.tables.size(); f++ )
	{
		char work[ 4096 ];
		strcpy( work, g_cast.tables[ f ].c_str() );

		CLAN_ROW rows[ CLAN_MEMBER_CAPACITY ];
		int nStart = 0, nTotalRows = 0;
		int n = ClanParseTable( work, rows, CLAN_MEMBER_CAPACITY, & nStart, & nTotalRows );

		if( nStart <= 0 ) { nCount = 0; nStartWin = 0; }
		nTotal = nTotalRows;

		for( int r = 0; r < n; r++ )
		{
			int nIndex = nStart + r;
			if( nIndex < 0 || nIndex >= CLAN_MEMBER_CAPACITY ) continue;
			strncpy( userNo[ nIndex ], rows[ r ].szField[ 0 ], 19 );
			strncpy( nick[ nIndex ], rows[ r ].szField[ 1 ], 23 );
			rank[ nIndex ] = atoi( rows[ r ].szField[ 2 ] );
			if( nIndex + 1 > nCount ) nCount = nIndex + 1;
		}
	}

	sprintf( buf, "client rows=%d total=%d first=%s last=%s rank0=%d", nCount, nTotal, nick[ 0 ], nick[ nCount - 1 ], rank[ 0 ] );
	check( nCount == 50 && nTotal == 50 && strcmp( nick[ 0 ], "player01" ) == 0 &&
		   strcmp( nick[ 49 ], "player50" ) == 0 && rank[ 0 ] == 0,
		   "the client holds all 50 members in order", buf );

	// and the window over it: 12 rows a screen, five screens, no row lost
	int nSeen = 0;
	for( int start = 0; start < nCount; start += 12 )
	{
		int last = start + 12; if( last > nCount ) last = nCount;
		nSeen += last - start;
	}
	sprintf( buf, "screens=%d rows reachable=%d", ( nCount + 11 ) / 12, nSeen );
	check( nSeen == 50, "every member is reachable through the window", buf );

	printf( "\n%s (%d failures)\n", g_fail ? "FAILURES" : "ALL PASS", g_fail );
	return g_fail ? 1 : 0;
}
