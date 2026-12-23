#pragma once

#include <string.h>
#include <stdio.h>
#include <stdlib.h>

//
// Clan registry. Stage 1 keeps it in memory; every mutation is mirrored to the
// database by the caller through SP_GS_CLAN_* once the query layer is wired.
// Nothing here touches gameplay.
//
namespace GameServer {		namespace Clan {

enum						{
	s_nMaxClans		= 64,
	s_nMaxMembers	= 50,
	s_nNameLen		= 20,
	s_nUserNoLen	= 20,
	s_nNickLen		= 41,
	s_nNoticeLen	= 200,
	s_nCreateCost	= 30000,
	//
	// Rank gate for clan creation. 0 = no rank condition, which is what the
	// server does today: the ladder (GM_LEVEL) ships empty and the threshold is
	// still an open decision, so nothing is enforced in production. The mechanism
	// is in SP_GS_CLAN_C (@i_min_level) and is proven by the clan SQL test.
	//
	s_nCreateMinLevel	= 0,
};

//
// ranks, in the order the original game uses them
//
struct E_RANK {				enum ENUM {
	MASTER					= 0,
	VICE_MASTER				= 1,
	OFFICER					= 2,
	ACTIVE_MEMBER			= 3,
	MEMBER					= 4,
	__MAX__,
}; /* ENUM */				}; /* E_RANK */

struct Member
{
	char					szUserNo[ s_nUserNoLen ];
	char					szNick[ s_nNickLen ];
	int						nRank;
	bool					bOnline;
};

struct CClan
{
	int						nClanNo;
	char					szName[ s_nNameLen ];
	char					szLeader[ s_nUserNoLen ];
	char					szNotice[ s_nNoticeLen ];
	int						nMarkIndex;
	int						nMaxMember;
	int						nCount;
	Member					stMembers[ s_nMaxMembers ];
};

static CClan s_stClans[ s_nMaxClans ];
static int					s_nClanCount	= 0;
static int					s_nNextClanNo	= 1;

inline CClan *				FindByNo( int i_nClanNo )
{
	for( int i = 0; i < s_nClanCount; i++ )
	{
		if( s_stClans[ i ].nClanNo == i_nClanNo ) return & s_stClans[ i ];
	}
	return NULL;
}

inline CClan *				FindByName( const char * i_szName )
{
	for( int i = 0; i < s_nClanCount; i++ )
	{
		if( strcmp( s_stClans[ i ].szName, i_szName ) == 0 ) return & s_stClans[ i ];
	}
	return NULL;
}

inline CClan *				FindByUser( const char * i_szUserNo )
{
	for( int i = 0; i < s_nClanCount; i++ )
	{
		for( int j = 0; j < s_stClans[ i ].nCount; j++ )
		{
			if( strcmp( s_stClans[ i ].stMembers[ j ].szUserNo, i_szUserNo ) == 0 ) return & s_stClans[ i ];
		}
	}
	return NULL;
}

inline Member *				FindMember( CClan * i_pClan, const char * i_szUserNo )
{
	if( i_pClan == NULL ) return NULL;
	for( int j = 0; j < i_pClan->nCount; j++ )
	{
		if( strcmp( i_pClan->stMembers[ j ].szUserNo, i_szUserNo ) == 0 ) return & i_pClan->stMembers[ j ];
	}
	return NULL;
}

inline int					GetRank( const char * i_szUserNo )
{
	CClan * pClan		= FindByUser( i_szUserNo );
	Member * pMember	= FindMember( pClan, i_szUserNo );
	return pMember ? pMember->nRank : -1;
}

inline bool					IsLeaderOrVice( const char * i_szUserNo )
{
	int nRank			= GetRank( i_szUserNo );
	return ( nRank == E_RANK::MASTER || nRank == E_RANK::VICE_MASTER || nRank == E_RANK::OFFICER );
}

inline void					CopyStr( char * o_szDst, const char * i_szSrc, int i_nSize )
{
	if( o_szDst == NULL || i_nSize <= 0 ) return;
	if( i_szSrc == NULL ) { o_szDst[ 0 ] = '\0'; return; }
	strncpy( o_szDst, i_szSrc, i_nSize - 1 );
	o_szDst[ i_nSize - 1 ] = '\0';
}

inline CClan *				Create( const char * i_szName, const char * i_szUserNo, const char * i_szNick, int i_nMaxMember )
{
	if( i_szName == NULL || i_szName[ 0 ] == '\0' ) return NULL;
	if( s_nClanCount >= s_nMaxClans ) return NULL;
	if( FindByName( i_szName ) != NULL ) return NULL;
	if( FindByUser( i_szUserNo ) != NULL ) return NULL;

	CClan * pClan		= & s_stClans[ s_nClanCount ];
	memset( pClan, 0, sizeof( CClan ) );

	pClan->nClanNo		= s_nNextClanNo++;
	CopyStr( pClan->szName, i_szName, s_nNameLen );
	CopyStr( pClan->szLeader, i_szUserNo, s_nUserNoLen );
	pClan->nMaxMember	= ( i_nMaxMember > 0 && i_nMaxMember <= s_nMaxMembers ) ? i_nMaxMember : s_nMaxMembers;
	pClan->nCount		= 0;
	pClan->nMarkIndex	= 0;

	CopyStr( pClan->stMembers[ 0 ].szUserNo, i_szUserNo, s_nUserNoLen );
	CopyStr( pClan->stMembers[ 0 ].szNick, i_szNick, s_nNickLen );
	pClan->stMembers[ 0 ].nRank		= E_RANK::MASTER;
	pClan->stMembers[ 0 ].bOnline	= true;
	pClan->nCount		= 1;

	s_nClanCount++;
	return pClan;
}

inline bool					AddMember( CClan * i_pClan, const char * i_szUserNo, const char * i_szNick, int i_nRank )
{
	if( i_pClan == NULL ) return false;
	if( i_pClan->nCount >= i_pClan->nMaxMember ) return false;
	if( FindMember( i_pClan, i_szUserNo ) != NULL ) return false;
	if( FindByUser( i_szUserNo ) != NULL ) return false;

	Member & stMember	= i_pClan->stMembers[ i_pClan->nCount ];
	CopyStr( stMember.szUserNo, i_szUserNo, s_nUserNoLen );
	CopyStr( stMember.szNick, i_szNick, s_nNickLen );
	stMember.nRank		= i_nRank;
	stMember.bOnline	= true;
	i_pClan->nCount++;
	return true;
}

inline bool					RemoveMember( CClan * i_pClan, const char * i_szUserNo )
{
	if( i_pClan == NULL ) return false;
	for( int j = 0; j < i_pClan->nCount; j++ )
	{
		if( strcmp( i_pClan->stMembers[ j ].szUserNo, i_szUserNo ) == 0 )
		{
			for( int k = j; k < i_pClan->nCount - 1; k++ )
			{
				i_pClan->stMembers[ k ] = i_pClan->stMembers[ k + 1 ];
			}
			i_pClan->nCount--;
			return true;
		}
	}
	return false;
}

inline int					BuildInfo( CClan * i_pClan, int i_nMyRank, char * o_szTable, int i_nCap )
{
	if( i_pClan == NULL || o_szTable == NULL || i_nCap <= 1 ) return 0;
	int n = sprintf( o_szTable, "%d|%s|%s|%s|%d|%d|%d",
					i_pClan->nClanNo, i_pClan->szName, i_pClan->szLeader,
					i_pClan->szNotice, i_pClan->nMarkIndex,
					i_pClan->nMaxMember, i_nMyRank );
	if( n >= i_nCap ) { o_szTable[ 0 ] = '\0'; return 0; }
	return n;
}

inline int					BuildMembers( CClan * i_pClan, char * o_szTable, int i_nCap )
{
	if( i_pClan == NULL || o_szTable == NULL || i_nCap <= 1 ) return 0;

	int nUsed = 0;
	int nRows = 0;
	o_szTable[ 0 ] = '\0';

	for( int j = 0; j < i_pClan->nCount; j++ )
	{
		char szRow[ 128 ];
		int n = sprintf( szRow, "%s|%s|%d\r",
						i_pClan->stMembers[ j ].szUserNo,
						i_pClan->stMembers[ j ].szNick,
						i_pClan->stMembers[ j ].nRank );
		if( nUsed + n >= i_nCap ) break;
		memcpy( o_szTable + nUsed, szRow, n );
		nUsed += n;
		nRows++;
	}
	o_szTable[ nUsed ] = '\0';
	return nRows;
}

inline int					BuildClanList( char * o_szTable, int i_nCap )
{
	if( o_szTable == NULL || i_nCap <= 1 ) return 0;

	int nUsed = 0;
	int nRows = 0;
	o_szTable[ 0 ] = '\0';

	for( int i = 0; i < s_nClanCount; i++ )
	{
		char szRow[ 96 ];
		int n = sprintf( szRow, "%d|%s|%d|%d\r",
						s_stClans[ i ].nClanNo, s_stClans[ i ].szName,
						s_stClans[ i ].nCount, s_stClans[ i ].nMaxMember );
		if( nUsed + n >= i_nCap ) break;
		memcpy( o_szTable + nUsed, szRow, n );
		nUsed += n;
		nRows++;
	}
	o_szTable[ nUsed ] = '\0';
	return nRows;
}

} /* CClan */				} /* GameServer */
