// Client-side proof: the clan table parser, on multi-row tables.
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

#define CLAN_MEMBER_CAPACITY 50
#define CLAN_LIST_CAPACITY 64

#include "clan_parse_extract.h"   // extracted from ScreenClan8.cpp by run-tests.sh

static int g_fail = 0;
static void check( bool ok, const char* what, const char* detail )
{
	printf( "%-58s %s%s%s\n", what, ok ? "PASS" : "FAIL", detail && detail[0] ? "  " : "", detail ? detail : "" );
	if( !ok ) g_fail++;
}

// ---- the code as it was, for the reproduction checks ----------------------

// SetMembers / SetApplications / SetClanList as they were: strtok for the row
// and strtok for the fields, sharing one saved pointer.
static int old_parse_rows( const char* table, char out[][ 40 ], int nMax )
{
	char szWork[ 4096 ];
	strncpy( szWork, table, sizeof( szWork ) - 1 );
	szWork[ sizeof( szWork ) - 1 ] = '\0';

	int n = 0;
	char* pRow = strtok( szWork, "\r\n" );
	while( pRow != NULL && n < nMax )
	{
		char* pUserNo = strtok( pRow, "|" );
		char* pNick   = strtok( NULL, "|" );
		char* pRank   = strtok( NULL, "|" );
		if( pNick != NULL )
		{
			sprintf( out[ n ], "%s/%s/%s", pUserNo ? pUserNo : "", pNick, pRank ? pRank : "" );
			n++;
		}
		pRow = strtok( NULL, "\r\n" );
	}
	return n;
}

// SetInfo as it was: the second token thrown away, every field after it read
// one place early.
static void old_setinfo( const char* table, char* name, char* leader, char* notice, int* pMax, int* pRank )
{
	char szWork[ 512 ];
	strncpy( szWork, table, sizeof( szWork ) - 1 );
	szWork[ sizeof( szWork ) - 1 ] = '\0';

	char* pTok = strtok( szWork, "|" );
	(void)pTok;
	strtok( NULL, "|" );
	char* pName   = strtok( NULL, "|" );
	char* pLeader = strtok( NULL, "|" );
	char* pNotice = strtok( NULL, "|" );
	strtok( NULL, "|" );
	char* pMaxTok = strtok( NULL, "|" );
	char* pRankTok= strtok( NULL, "\r" );

	strcpy( name,   pName   ? pName   : "" );
	strcpy( leader, pLeader ? pLeader : "" );
	strcpy( notice, pNotice ? pNotice : "" );
	* pMax  = pMaxTok  ? atoi( pMaxTok )  : 0;
	* pRank = pRankTok ? atoi( pRankTok ) : 0;
}

// ---- tests ---------------------------------------------------------------

int main()
{
	const char* members3 = "U0001|hesham|0\rU0002|sara|1\rU0003|omar|4\r";
	const char* applies3 = "U0011|mona\rU0012|ali\rU0013|dina\r";
	const char* clans3   = "1|Nile|12|50\r2|Delta|7|50\r3|Sinai|3|50\r";
	const char* infoRow  = "12|Nile|U0001|hello there|3|50|2\r";

	char buf[ 700 ];
	CLAN_ROW rows[ 64 ];
	int nStart = 0, nTotal = 0;

	printf( "== defect 1: the old nested strtok, on a three-row table ==\n" );
	{
		char out[ 8 ][ 40 ];
		int n = old_parse_rows( members3, out, 8 );
		sprintf( buf, "rows=%d first=%s", n, n ? out[ 0 ] : "-" );
		check( n == 1, "old SetMembers returns one row (the defect reproduces)", buf );
		n = old_parse_rows( applies3, out, 8 );
		sprintf( buf, "rows=%d", n );
		check( n == 1, "old SetApplications returns one row (the defect reproduces)", buf );
		n = old_parse_rows( clans3, out, 8 );
		sprintf( buf, "rows=%d", n );
		check( n == 1, "old SetClanList returns one row (the defect reproduces)", buf );
	}

	printf( "\n== defect 1: the new parser, same tables ==\n" );
	{
		char work[ 4096 ];
		strcpy( work, members3 );
		int n = ClanParseTable( work, rows, 64, & nStart, & nTotal );
		sprintf( buf, "rows=%d start=%d total=%d row0=%s|%s|%s row2=%s|%s|%s", n, nStart, nTotal,
				 rows[ 0 ].szField[ 0 ], rows[ 0 ].szField[ 1 ], rows[ 0 ].szField[ 2 ],
				 rows[ 2 ].szField[ 0 ], rows[ 2 ].szField[ 1 ], rows[ 2 ].szField[ 2 ] );
		check( n == 3 && strcmp( rows[ 0 ].szField[ 1 ], "hesham" ) == 0 &&
			   strcmp( rows[ 2 ].szField[ 1 ], "omar" ) == 0, "SetMembers keeps all three rows", buf );

		strcpy( work, applies3 );
		n = ClanParseTable( work, rows, 64, & nStart, & nTotal );
		sprintf( buf, "rows=%d row2=%s|%s", n, rows[ 2 ].szField[ 0 ], rows[ 2 ].szField[ 1 ] );
		check( n == 3 && strcmp( rows[ 2 ].szField[ 1 ], "dina" ) == 0, "SetApplications keeps all three rows", buf );

		strcpy( work, clans3 );
		n = ClanParseTable( work, rows, 64, & nStart, & nTotal );
		sprintf( buf, "rows=%d row2=%s|%s|%s|%s", n, rows[ 2 ].szField[ 0 ], rows[ 2 ].szField[ 1 ],
				 rows[ 2 ].szField[ 2 ], rows[ 2 ].szField[ 3 ] );
		check( n == 3 && strcmp( rows[ 2 ].szField[ 1 ], "Sinai" ) == 0, "SetClanList keeps all three rows", buf );
	}

	printf( "\n== defect 4: paged frames ==\n" );
	{
		char work[ 4096 ];
		strcpy( work, "#0|5\rU0001|hesham|0\rU0002|sara|1\rU0003|omar|4\r" );
		int n = ClanParseTable( work, rows, 64, & nStart, & nTotal );
		sprintf( buf, "rows=%d start=%d total=%d", n, nStart, nTotal );
		check( n == 3 && nStart == 0 && nTotal == 5, "a first page reports its rows and the total", buf );

		strcpy( work, "#3|5\rU0004|nour|4\rU0005|hoda|4\r" );
		n = ClanParseTable( work, rows, 64, & nStart, & nTotal );
		sprintf( buf, "rows=%d start=%d total=%d row0=%s", n, nStart, nTotal, rows[ 0 ].szField[ 1 ] );
		check( n == 2 && nStart == 3 && nTotal == 5, "the second page starts where the first stopped", buf );
	}

	printf( "\n== defect 2: SetInfo field order ==\n" );
	{
		char name[ 64 ], leader[ 64 ], notice[ 64 ];
		int nMax = 0, nRank = 0;
		old_setinfo( infoRow, name, leader, notice, & nMax, & nRank );
		sprintf( buf, "name=[%s] leader=[%s] notice=[%s] max=%d rank=%d", name, leader, notice, nMax, nRank );
		check( strcmp( name, "U0001" ) == 0 && strcmp( leader, "hello there" ) == 0 && nMax == 2 && nRank == 0,
			   "old SetInfo shifts by one and ranks everybody MASTER", buf );

		char work[ 512 ];
		strcpy( work, infoRow );
		int n = ClanParseTable( work, rows, 8, & nStart, & nTotal );
		const char* pName   = ( n > 0 && rows[ 0 ].nField > 1 ) ? rows[ 0 ].szField[ 1 ] : "";
		const char* pLeader = ( n > 0 && rows[ 0 ].nField > 2 ) ? rows[ 0 ].szField[ 2 ] : "";
		const char* pNotice = ( n > 0 && rows[ 0 ].nField > 3 ) ? rows[ 0 ].szField[ 3 ] : "";
		int nMaxNew  = ( n > 0 && rows[ 0 ].nField > 5 ) ? atoi( rows[ 0 ].szField[ 5 ] ) : 0;
		int nRankNew = ( n > 0 && rows[ 0 ].nField > 6 ) ? atoi( rows[ 0 ].szField[ 6 ] ) : 4;
		sprintf( buf, "name=[%s] leader=[%s] notice=[%s] max=%d rank=%d", pName, pLeader, pNotice, nMaxNew, nRankNew );
		check( strcmp( pName, "Nile" ) == 0 && strcmp( pLeader, "U0001" ) == 0 &&
			   strcmp( pNotice, "hello there" ) == 0 && nMaxNew == 50 && nRankNew == 2,
			   "new SetInfo reads name, leader, notice, max and myRank in order", buf );
	}


	printf( "\n== the notice survives whole (SetInfo's own path) ==\n" );
	{
		char notice[ 200 ];
		for( int i = 0; i < 150; i++ ) notice[ i ] = 'a' + ( i % 26 );
		notice[ 150 ] = '\0';

		char table[ 512 ];
		sprintf( table, "12|Nile|U0001|%s|3|50|2\r", notice );

		char work[ 512 ];
		strcpy( work, table );

		// exactly what SetInfo does
		char* pRow[ 2 ];
		int nLines = ClanSplitRows( work, pRow, 2 );
		char* pCursor = ( nLines > 0 ) ? pRow[ 0 ] : NULL;
		ClanNextField( &pCursor );              // clanNo
		ClanNextField( &pCursor );              // name
		ClanNextField( &pCursor );              // leader
		char* pNotice = ClanNextField( &pCursor );

		sprintf( buf, "lines=%d noticeLen=%d", nLines, pNotice ? (int)strlen( pNotice ) : -1 );
		check( nLines == 1 && pNotice != NULL && (int)strlen( pNotice ) == 150,
			   "a 150-character notice is not clipped by the info parse", buf );
	}

	printf( "\n== a full 64-clan page on the client ==\n" );
	{
		char work[ 4096 ];
		strcpy( work, "#0|64\r" );
		for( int i = 1; i <= 64; i++ ) sprintf( work + strlen( work ), "%d|clan%02d|10|50\r", i, i );

		CLAN_ROW list[ CLAN_LIST_CAPACITY ];
		int n = ClanParseTable( work, list, CLAN_LIST_CAPACITY, & nStart, & nTotal );
		sprintf( buf, "rows=%d total=%d last=%s", n, nTotal, list[ 63 ].szField[ 1 ] );
		check( n == 64 && nTotal == 64 && strcmp( list[ 63 ].szField[ 1 ], "clan64" ) == 0,
			   "the client parses all 64 clans of a page", buf );
	}

	printf( "\n%s (%d failures)\n", g_fail ? "FAILURES" : "ALL PASS", g_fail );
	return g_fail ? 1 : 0;
}
