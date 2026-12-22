#pragma once

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

//
// ShopList: the shop catalogue, read from Shop.ini next to the server executable.
// Nothing about the shop is compiled in: prices, durations and which weapons are
// sold are all in the file, so the admin page can change them without a rebuild.
//
namespace GameServer {		namespace Player {			namespace State {
namespace Login {			namespace ShopList {

enum						{ s_nMaxRows = 160, s_nMaxTable = 4096 };

struct Row
{
	char					cClass1;
	char					szClass2[ 3 ];
	int						nItemIndex;
	int						nPeriod;
	bool					bDefault;
	bool					bBuy;
	int						nPrice;
	int						nSort;
};

static Row					s_stRows[ s_nMaxRows ];
static int					s_nRowCount	= 0;
static bool					s_bLoaded	= false;
static char					s_szError[ 256 ] = { 0 };

inline const char *			GetError()
{
	return s_szError;
}

inline int					GetRowCount()
{
	return s_nRowCount;
}

inline bool					Load( const char * i_szPath )
{
	FILE * pFile	= fopen( i_szPath, "rt" );
	s_nRowCount		= 0;
	s_bLoaded		= true;

	if( pFile == NULL )
	{
		sprintf( s_szError, "cannot open %s", i_szPath );
		return false;
	}

	char					szLine[ 256 ];
	while( fgets( szLine, sizeof( szLine ), pFile ) != NULL )
	{
		char * p = szLine;
		while( *p == ' ' || *p == '\t' ) p++;
		if( *p == '\0' || *p == '\r' || *p == '\n' || *p == '#' || *p == ';' )
		{
			continue;
		}
		if( s_nRowCount >= s_nMaxRows )
		{
			break;
		}

		char				szWork[ 256 ];
		strncpy( szWork, p, sizeof( szWork ) - 1 );
		szWork[ sizeof( szWork ) - 1 ] = '\0';
		char * pEnd = strchr( szWork, '\r' );
		if( pEnd != NULL ) *pEnd = '\0';
		pEnd = strchr( szWork, '\n' );
		if( pEnd != NULL ) *pEnd = '\0';

		char *				pF[ 8 ] = { 0 };
		int					nFields = 0;
		char *				pTok = szWork;
		while( nFields < 8 && pTok != NULL )
		{
			pF[ nFields++ ]	= pTok;
			char * pBar		= strchr( pTok, '|' );
			if( pBar != NULL )
			{
				*pBar		= '\0';
				pTok		= pBar + 1;
			}
			else
			{
				pTok		= NULL;
			}
		}
		if( nFields < 8 )
		{
			continue;
		}

		Row & stRow			= s_stRows[ s_nRowCount ];
		stRow.cClass1		= pF[ 0 ][ 0 ];
		stRow.szClass2[ 0 ]	= pF[ 1 ][ 0 ];
		stRow.szClass2[ 1 ]	= pF[ 1 ][ 1 ];
		stRow.szClass2[ 2 ]	= '\0';
		stRow.nItemIndex	= atoi( pF[ 2 ] );
		stRow.nPeriod		= atoi( pF[ 3 ] );
		stRow.bDefault		= ( pF[ 4 ][ 0 ] == 'Y' || pF[ 4 ][ 0 ] == 'y' );
		stRow.bBuy			= ( pF[ 5 ][ 0 ] == 'Y' || pF[ 5 ][ 0 ] == 'y' );
		stRow.nPrice		= atoi( pF[ 6 ] );
		stRow.nSort			= atoi( pF[ 7 ] );
		s_nRowCount++;
	}

	fclose( pFile );

	if( s_nRowCount == 0 )
	{
		sprintf( s_szError, "%s has no rows", i_szPath );
		return false;
	}

	return true;
}

inline void					EnsureLoaded()
{
	if( s_bLoaded == false )
	{
		Load( "Shop.ini" );
	}
}

//
// Build the table string for SN_Shop. Returns the number of rows written.
// A row is never split: if it would not fit, the table stops there, so the
// client never receives a half row.
//
inline int					Build( char * o_szTable, int i_nCap )
{
	EnsureLoaded();

	if( o_szTable == NULL || i_nCap <= 1 )
	{
		return 0;
	}

	int						nUsed	= 0;
	int						nRows	= 0;
	o_szTable[ 0 ]			= '\0';

	for( int i = 0; i < s_nRowCount; i++ )
	{
		Row & stRow			= s_stRows[ i ];
		char				szRow[ 96 ];
		int					n = sprintf( szRow, "%c|%s|%d|%d|%c|%c|%d|%d\r",
										stRow.cClass1, stRow.szClass2,
										stRow.nItemIndex, stRow.nPeriod,
										stRow.bDefault ? 'Y' : 'N',
										stRow.bBuy ? 'Y' : 'N',
										stRow.nPrice, stRow.nSort );
		if( nUsed + n >= i_nCap )
		{
			break;
		}
		memcpy( o_szTable + nUsed, szRow, n );
		nUsed				+= n;
		nRows++;
	}

	o_szTable[ nUsed ]		= '\0';
	return nRows;
}

} /* ShopList */			} /* Login */				} /* State */
} /* Player */				} /* GameServer */
