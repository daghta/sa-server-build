// Server-side proof: the clan table pagers and the chat frame length.
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include "ClanMgr3.h"
#include "a/b/c/d/ClanPacket5.h"

using namespace ::GameServer::Clan;

static int g_fail = 0;
static void check( bool ok, const char* what, const char* detail )
{
	printf( "%-58s %s%s%s\n", what, ok ? "PASS" : "FAIL", detail && detail[0] ? "  " : "", detail ? detail : "" );
	if( !ok ) g_fail++;
}

// Declared packet length of a clan table frame, exactly as SN_*.SetTable sets it.
static int frame_length( int table_len ) { return 5 + table_len; }

static void test_chat_length()
{
	namespace C = ::Packet::Service::Clan;
	printf( "== SN_Chat::Set length (defect 3) ==\n" );
	printf( "sizeof(SN_Chat)=%d  offsetof(text)=%d\n", (int)sizeof( C::SN_Chat ),
			(int)( (char*)&( ( (C::SN_Chat*)0 )->m_strText ) - (char*)0 ) );

	struct { const char* nick; const char* text; } cases[] = {
		{ "hesham", "hello" },
		{ "a", "x" },
		{ "0123456789012345678901234567890123456789", "hi" },   // nick exactly 40
		{ "short", "0123456789012345678901234567890123456789" },
	};
	for( int i = 0; i < 4; i++ )
	{
		C::SN_Chat p;
		memset( &p, 0, sizeof( p ) );
		p.Set( cases[ i ].nick, cases[ i ].text );

		int i2 = (int)strlen( cases[ i ].nick );
		int j  = (int)strlen( cases[ i ].text );
		int old_len = (int)sizeof( C::SN_Chat ) - ( 41 - 1 - i2 ) - ( 41 - 1 - j );   // the old code
		int want    = 4 + 41 + j + 1;
		int text_off = (int)( (char*)p.GetText() - (char*)&p );

		char buf[ 160 ];
		sprintf( buf, "nick=%d text=%d length=%d old=%d want=%d textOff=%d", i2, j, (int)p.GetLength(), old_len, want, text_off );
		check( p.GetLength() == want && want <= 300 && text_off + j + 1 <= want, "frame covers the text", buf );
	}
}

static void test_members_and_pages()
{
	printf( "\n== SN_MemberList over a 50-member clan (defect 4) ==\n" );

	CClan clan;
	memset( &clan, 0, sizeof( clan ) );
	clan.nClanNo = 7;
	strcpy( clan.szName, "Nile" );
	strcpy( clan.szLeader, "U0001" );
	clan.nMaxMember = 50;

	char userNo[ 32 ];
	char nick[ 32 ];
	for( int i = 0; i < 50; i++ )
	{
		sprintf( userNo, "U%04d", i + 1 );
		sprintf( nick, "player%02d", i + 1 );
		Member& m = clan.stMembers[ i ];
		strcpy( m.szUserNo, userNo );
		strcpy( m.szNick, nick );
		m.nRank = ( i == 0 ) ? E_RANK::MASTER : E_RANK::MEMBER;
		m.bOnline = true;
	}
	clan.nCount = 50;

	static char full[ 4096 ];
	int nRows = BuildMembers( &clan, full, sizeof( full ) );
	char buf[ 200 ];
	sprintf( buf, "rows=%d tableLen=%d frameLen=%d", nRows, (int)strlen( full ), frame_length( (int)strlen( full ) ) );
	check( nRows == 50, "BuildMembers writes all 50 rows", buf );

	static char page[ s_nTableBudget + 8 ];
	int nStart = 0, nNext = 0, nTotal = 0, nPages = 0, nDelivered = 0, nMaxFrame = 0, nBad = 0;
	for( ;; )
	{
		int n = PageRows( full, nStart, page, sizeof( page ), & nNext, & nTotal );
		int fl = frame_length( (int)strlen( page ) );
		if( fl > nMaxFrame ) nMaxFrame = fl;
		if( fl > 256 ) nBad++;
		if( n > 0 ) { nPages++; nDelivered += n; }

		// the header must say which rows this frame holds
		int hStart = -1, hTotal = -1;
		if( sscanf( page, "#%d|%d", &hStart, &hTotal ) != 2 || hStart != nStart || hTotal != 50 ) nBad++;

		if( n <= 0 || nNext >= nTotal ) break;
		nStart = nNext;
	}
	sprintf( buf, "pages=%d delivered=%d maxFrameLen=%d badPages=%d", nPages, nDelivered, nMaxFrame, nBad );
	check( nDelivered == 50 && nBad == 0 && nMaxFrame <= 256, "every member reaches the wire, no frame over 256", buf );

	// what the old single-frame path would have done
	int oldFrame = frame_length( (int)strlen( full ) );
	sprintf( buf, "one frame of 50 members = %d bytes (limit 256)", oldFrame );
	check( oldFrame > 256, "the single-frame list does not fit the session buffer", buf );
}

static void test_clan_list_pages()
{
	printf( "\n== SN_ClanList over 64 clans (defect 4) ==\n" );

	for( int i = 0; i < 64; i++ )
	{
		CClan* p = &s_stClans[ i ];
		memset( p, 0, sizeof( *p ) );
		p->nClanNo = i + 1;
		sprintf( p->szName, "clan%02d", i + 1 );
		p->nCount = 10;
		p->nMaxMember = 50;
	}
	s_nClanCount = 64;

	static char full[ 4096 ];
	int nRows = BuildClanList( full, sizeof( full ) );

	static char page[ s_nTableBudget + 8 ];
	int nStart = 0, nNext = 0, nTotal = 0, nPages = 0, nDelivered = 0, nMaxFrame = 0;
	for( ;; )
	{
		int n = PageRows( full, nStart, page, sizeof( page ), & nNext, & nTotal );
		int fl = frame_length( (int)strlen( page ) );
		if( fl > nMaxFrame ) nMaxFrame = fl;
		if( n > 0 ) { nPages++; nDelivered += n; }
		if( n <= 0 || nNext >= nTotal ) break;
		nStart = nNext;
	}
	char buf[ 200 ];
	sprintf( buf, "rows=%d pages=%d delivered=%d maxFrameLen=%d single=%d", nRows, nPages, nDelivered, nMaxFrame,
			 frame_length( (int)strlen( full ) ) );
	check( nRows == 64 && nDelivered == 64 && nMaxFrame <= 256, "all 64 clans reach the wire in pages", buf );
}

static void test_fill_members()
{
	printf( "\n== roster from the database (defect 6) ==\n" );

	CClan clan;
	memset( &clan, 0, sizeof( clan ) );
	clan.nClanNo = 3;

	// SP_GS_CLAN_MEMBER_R output: user_no|nick|rank, CR separated
	const char* rows =
		"U0001|hesham|0\r"
		"U0002|sara|1\r"
		"U0003|omar|4\r"
		"U0004|nour|4\r";

	int n = FillMembers( &clan, rows );
	char buf[ 200 ];
	sprintf( buf, "nCount=%d nick1=%s rank1=%d nick4=%s loaded=%d", n, clan.stMembers[ 0 ].szNick,
			 clan.stMembers[ 0 ].nRank, clan.stMembers[ 3 ].szNick, (int)clan.bRosterLoaded );
	check( n == 4 && strcmp( clan.stMembers[ 0 ].szNick, "hesham" ) == 0 &&
		   strcmp( clan.stMembers[ 3 ].szNick, "nour" ) == 0 && clan.stMembers[ 1 ].nRank == 1,
		   "FillMembers takes the database roster with its nicks and ranks", buf );

	// chat delivery walks stMembers: every roster entry is a target
	check( clan.nCount == 4, "chat walks four members after the fill", "" );
}

static void test_info_row()
{
	printf( "\n== SN_Info row the server builds (defect 2) ==\n" );

	CClan clan;
	memset( &clan, 0, sizeof( clan ) );
	clan.nClanNo = 12;
	strcpy( clan.szName, "Nile" );
	strcpy( clan.szLeader, "U0001" );
	strcpy( clan.szNotice, "hello there" );
	clan.nMarkIndex = 3;
	clan.nMaxMember = 50;

	char table[ 512 ];
	BuildInfo( &clan, 2, table, sizeof( table ) );
	printf( "server row: %s\n", table );

	char want[ 128 ];
	sprintf( want, "12|Nile|U0001|hello there|3|50|2" );
	check( strcmp( table, want ) == 0, "BuildInfo order is clanNo|name|leader|notice|mark|max|rank", "" );
}


static void test_info_frame_ceiling()
{
	printf( "\n== the info frame stays under the session buffer (defect 4) ==\n" );

	CClan clan;
	memset( &clan, 0, sizeof( clan ) );
	clan.nClanNo = 1234567890;
	strcpy( clan.szName, "0123456789012345678" );          // 19
	strcpy( clan.szLeader, "U0123456789012" );             // 14
	for( int i = 0; i < 180; i++ ) clan.szNotice[ i ] = 'x'; // the CQ_Notice cap
	clan.szNotice[ 180 ] = '\0';
	clan.nMarkIndex = 1234567890;
	clan.nMaxMember = 50;

	char table[ 512 ];
	BuildInfo( &clan, 4, table, sizeof( table ) );
	char buf[ 200 ];
	sprintf( buf, "notice=180 tableLen=%d frameLen=%d", (int)strlen( table ), frame_length( (int)strlen( table ) ) );
	check( frame_length( (int)strlen( table ) ) <= 256, "a 180-character notice still fits one info frame", buf );

	// a notice that was already in the database before the cap
	for( int i = 0; i < 199; i++ ) clan.szNotice[ i ] = 'y';
	clan.szNotice[ 199 ] = '\0';
	BuildInfo( &clan, 4, table, sizeof( table ) );
	sprintf( buf, "notice=199 tableLen=%d frameLen=%d noticeOut=%d", (int)strlen( table ),
			 frame_length( (int)strlen( table ) ), (int)( strlen( table ) - 5 - (int)strlen( "1234567890|0123456789012345678|U0123456789012|" ) - (int)strlen( "|1234567890|50|4" ) ) );
	check( frame_length( (int)strlen( table ) ) <= 256, "a legacy 199-character notice is cut to fit the frame", buf );
}

int main()
{
	test_chat_length();
	test_members_and_pages();
	test_clan_list_pages();
	test_fill_members();
	test_info_row();
	test_info_frame_ceiling();
	printf( "\n%s (%d failures)\n", g_fail ? "FAILURES" : "ALL PASS", g_fail );
	return g_fail ? 1 : 0;
}
