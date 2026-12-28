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
	//
	// Table budget for one clan list frame.
	//
	// A frame has to stay at or under CPacket::PredefineLength::BasePacketSize,
	// 256: the receive side rejects any frame whose declared length is over
	// m_nBufferSize / 2 = 256 and closes the session (PacketAssembler.cpp), and
	// the 258-byte CPacketBuffer behind it cannot hold more either. The 300 in
	// PacketCheckSum.h is a third, looser limit and never decides anything on
	// this path.
	//
	// A larger packet is not sent as one frame anyway: CSessionGate::SendData
	// splits anything over 256 into CPacketAssemble frames of a 200-byte body
	// (208 declared) and the peer reassembles them into its 4096-byte assemble
	// buffer. So a big table would travel, but only by leaning on that
	// reassembly, whose memcpy has no bounds check. Paging keeps every clan
	// frame small enough to go out whole, whatever the transport does.
	//
	s_nTableBudget		= 240,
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
	//
	// The client carries the clan mark as four numbers - two background ids
	// and two emblem ids - and reads the same four back out of its clan info.
	// nMarkIndex keeps the pair the database has always stored (back * 100 +
	// emblem); the other two, and the clan effect, are the client's own fields.
	//
	int						nMarkBackId;
	int						nEmblemId;
	int						nEffectId;
	int						nMaxMember;
	int						nCount;
	Member					stMembers[ s_nMaxMembers ];
	//
	// true once stMembers holds the whole roster the database returned, not
	// just the players who opened the window on this process.
	//
	bool					bRosterLoaded;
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
	pClan->bRosterLoaded	= false;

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

//
	// Replace the cached roster with the rows the database returned
	// (user_no|nick|rank, rows separated by CR). Chat delivery and every rank
	// check walk stMembers, so the roster has to be the database's roster and
	// not the set of players who happened to open the window on this process.
	//
	inline int					FillMembers( CClan * i_pClan, const char * i_pRows )
	{
		if( i_pClan == NULL ) return 0;

		i_pClan->nCount			= 0;
		i_pClan->bRosterLoaded	= true;
		if( i_pRows == NULL ) return 0;

		const char * p	= i_pRows;
		while( *p != '\0' && i_pClan->nCount < s_nMaxMembers )
		{
			while( *p == '\r' || *p == '\n' ) p++;
			if( *p == '\0' ) break;

			char szRow[ 160 ];
			int nLen	= 0;
			while( *p != '\0' && *p != '\r' && *p != '\n' && nLen < (int)sizeof( szRow ) - 1 )
			{
				szRow[ nLen++ ]	= *p++;
			}
			szRow[ nLen ]	= '\0';
			while( *p != '\0' && *p != '\r' && *p != '\n' ) p++;

			char * pUserNo	= szRow;
			char * pBar		= strchr( szRow, '|' );
			if( pBar == NULL ) continue;
			* pBar			= '\0';
			char * pNick	= pBar + 1;
			int nRank		= E_RANK::MEMBER;
			char * pBar2	= strchr( pNick, '|' );
			if( pBar2 != NULL )
			{
				* pBar2		= '\0';
				nRank		= atoi( pBar2 + 1 );
			}

			Member & stMember		= i_pClan->stMembers[ i_pClan->nCount ];
			CopyStr( stMember.szUserNo, pUserNo, s_nUserNoLen );
			CopyStr( stMember.szNick, pNick, s_nNickLen );
			stMember.nRank			= nRank;
			stMember.bOnline		= true;
			i_pClan->nCount++;
		}

		return i_pClan->nCount;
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

//
	// Every clan list travels as one or more frames of at most s_nTableBudget
	// bytes of table, because a frame over 300 bytes gets no 0x1010 trailer and
	// the session drops it. The first line of each frame is
	//
	//	#<firstRow>|<totalRows>\r
	//
	// so the client knows which rows it holds and how many there are in total:
	// a list can be split into pages, but it can never be cut off silently.
	//
	inline int					AppendPageHeader( char * o_szTable, int i_nUsed, int i_nCap, int i_nStart, int i_nTotal )
	{
		char szHead[ 48 ];
		int n	= sprintf( szHead, "#%d|%d\r", i_nStart, i_nTotal );
		if( o_szTable == NULL || i_nUsed + n >= i_nCap ) return i_nUsed;
		memcpy( o_szTable + i_nUsed, szHead, n );
		o_szTable[ i_nUsed + n ] = '\0';
		return i_nUsed + n;
	}

	//
	// Copy the rows of a "field|field|..." table that start at i_nStartRow while
	// they fit i_nCap, prefixed by the page header. Returns the number of rows
	// copied; *o_pnNextRow is the row the next page starts at and
	// *o_pnTotalRows is the number of rows in the whole table.
	//
	inline int					PageRows( const char * i_pRows, int i_nStartRow, char * o_szTable, int i_nCap,
										  int * o_pnNextRow, int * o_pnTotalRows )
	{
		if( o_pnNextRow != NULL )	* o_pnNextRow	= i_nStartRow;
		if( o_pnTotalRows != NULL )	* o_pnTotalRows	= 0;
		if( o_szTable == NULL || i_nCap <= 1 ) return 0;
		o_szTable[ 0 ] = '\0';

		int nTotal	= 0;
		if( i_pRows != NULL )
		{
			const char * q	= i_pRows;
			while( *q != '\0' )
			{
				while( *q == '\r' || *q == '\n' ) q++;
				if( *q == '\0' ) break;
				nTotal++;
				while( *q != '\0' && *q != '\r' && *q != '\n' ) q++;
			}
		}
		if( o_pnTotalRows != NULL ) * o_pnTotalRows = nTotal;

		int nUsed	= AppendPageHeader( o_szTable, 0, i_nCap, i_nStartRow, nTotal );
		int nCopied	= 0;
		int nRow	= 0;

		const char * p	= i_pRows;
		while( p != NULL && *p != '\0' )
		{
			while( *p == '\r' || *p == '\n' ) p++;
			if( *p == '\0' ) break;

			const char * pRow	= p;
			while( *p != '\0' && *p != '\r' && *p != '\n' ) p++;
			int nLen			= (int)( p - pRow );

			if( nRow >= i_nStartRow )
			{
				if( nUsed + nLen + 1 >= i_nCap ) break;
				memcpy( o_szTable + nUsed, pRow, nLen );
				nUsed				+= nLen;
				o_szTable[ nUsed++ ]	= '\r';
				o_szTable[ nUsed ]		= '\0';
				nCopied++;
			}
			nRow++;
		}

		if( o_pnNextRow != NULL ) * o_pnNextRow = i_nStartRow + nCopied;
		return nCopied;
	}

} /* CClan */				} /* GameServer */
