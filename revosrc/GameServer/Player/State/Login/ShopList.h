#pragma once

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

//
// ShopList: the shop catalogue, read from Shop.ini next to the server
// executable. Nothing about the shop is compiled in: prices, durations, which
// weapons are sold and the starting balance are all in the file.
//
// File format, one thing per line:
//   # comment
//   KEY = value                (settings; see the two keys below)
//   class1|class2|itemIndex|period|default|buy|price|sortSeq
//
// Settings:
//   START_MONEY = 5000   money a player with a zero balance starts with
//                        (0 disables the grant)
//
namespace GameServer {		namespace Player {			namespace State {
namespace Login {			namespace ShopList {

enum						{ s_nMaxRows = 1024, s_nMaxTable = 4096 };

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
static int					s_nStartMoney = 0;
static char					s_szError[ 256 ] = { 0 };
static char					s_szPath[ 260 ] = { 0 };

inline void					EnsureLoaded();

inline const char *			GetError()
{
	return s_szError;
}

inline const char *			GetPath()
{
	return s_szPath;
}

inline int					GetRowCount()
{
	return s_nRowCount;
}

//
// The starting balance for a player whose stored money is zero. 0 means the
// grant is off, which is what a missing or unparsable START_MONEY gives.
//
inline int					GetStartMoney()
{
	EnsureLoaded();
	return s_nStartMoney;
}

inline bool					EqualsNoCase( const char * i_szA, const char * i_szB )
{
	while( *i_szA != '\0' && *i_szB != '\0' )
	{
		char a			= *i_szA;
		char b			= *i_szB;
		if( a >= 'a' && a <= 'z' ) a = static_cast< char >( a - 32 );
		if( b >= 'a' && b <= 'z' ) b = static_cast< char >( b - 32 );
		if( a != b )
		{
			return false;
		}
		i_szA++;
		i_szB++;
	}
	return ( *i_szA == '\0' && *i_szB == '\0' );
}

//
// One "KEY = value" line. Unknown keys are ignored on purpose: the file is
// edited by hand and a typo must not stop the shop from loading.
//
inline void					ApplySetting( char * i_szKey, char * i_szValue )
{
	if( EqualsNoCase( i_szKey, "START_MONEY" ) )
	{
		s_nStartMoney	= atoi( i_szValue );
		if( s_nStartMoney < 0 )
		{
			s_nStartMoney = 0;
		}
	}
}

inline bool					Load( const char * i_szPath )
{
	FILE * pFile	= fopen( i_szPath, "rt" );
	s_nRowCount		= 0;
	s_nStartMoney	= 0;
	s_bLoaded		= true;

	if( i_szPath != NULL )
	{
		strncpy( s_szPath, i_szPath, sizeof( s_szPath ) - 1 );
		s_szPath[ sizeof( s_szPath ) - 1 ] = '\0';
	}

	if( pFile == NULL )
	{
		sprintf( s_szError, "cannot open %s", i_szPath ? i_szPath : "(null)" );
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

		//
		// A setting line has '=' and no '|'. A row has both '|'s and never
		// an '='. That keeps the two apart without a section header.
		//
		if( strchr( p, '=' ) != NULL && strchr( p, '|' ) == NULL )
		{
			char * pEq	= strchr( p, '=' );
			char * pKey	= p;
			char * pVal	= pEq + 1;
			*pEq		= '\0';

			char * pKeyEnd = pEq - 1;
			while( pKeyEnd > pKey && ( *pKeyEnd == ' ' || *pKeyEnd == '\t' ) )
			{
				*pKeyEnd = '\0';
				pKeyEnd--;
			}

			while( *pVal == ' ' || *pVal == '\t' ) pVal++;
			char * pValEnd = pVal + strlen( pVal );
			while( pValEnd > pVal && ( pValEnd[ -1 ] == '\r' || pValEnd[ -1 ] == '\n' ||
									   pValEnd[ -1 ] == ' '  || pValEnd[ -1 ] == '\t' ) )
			{
				pValEnd--;
				*pValEnd = '\0';
			}

			ApplySetting( pKey, pVal );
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
		stRow.szClass2[ 1 ]	= ( pF[ 1 ][ 0 ] != '\0' ) ? pF[ 1 ][ 1 ] : '\0';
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
		sprintf( s_szError, "%s has no rows", i_szPath ? i_szPath : "(null)" );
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
// The catalogue row a purchase refers to. The period is part of the key
// because each weapon is sold in up to four durations, each with its own
// price; the period the client sends picks the price. Returns NULL when the
// shop does not sell that weapon for that period.
//
inline const Row *			Find( char i_cClass1, const char * i_szClass2,
								  int i_nItemIndex, int i_nPeriod )
{
	EnsureLoaded();

	if( i_szClass2 == NULL )
	{
		return NULL;
	}

	for( int i = 0; i < s_nRowCount; i++ )
	{
		const Row & stRow	= s_stRows[ i ];
		if( stRow.nItemIndex != i_nItemIndex || stRow.nPeriod != i_nPeriod )
		{
			continue;
		}
		if( ( stRow.cClass1 | 0x20 ) != ( i_cClass1 | 0x20 ) )
		{
			continue;
		}
		if( ( stRow.szClass2[ 0 ] | 0x20 ) != ( i_szClass2[ 0 ] | 0x20 ) ||
			( stRow.szClass2[ 1 ] | 0x20 ) != ( i_szClass2[ 1 ] | 0x20 ) )
		{
			continue;
		}
		return & stRow;
	}

	return NULL;
}

//
// Build the table string for SN_Shop. Returns the number of rows written.
// A row is never split: if it would not fit, the table stops there, so the
// client never receives half a row.
//
inline int					Build( char * o_szTable, int i_nCap, int i_nFromRow = 0 )
{
	EnsureLoaded();

	if( o_szTable == NULL || i_nCap <= 1 )
	{
		return 0;
	}

	if( i_nFromRow < 0 )
	{
		i_nFromRow = 0;
	}

	int						nUsed	= 0;
	int						nRows	= 0;
	o_szTable[ 0 ]			= '\0';

	for( int i = i_nFromRow; i < s_nRowCount; i++ )
	{
		const Row & stRow	= s_stRows[ i ];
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
