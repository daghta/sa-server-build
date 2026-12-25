// ---------------------------------------------------------------------------
// CPSSOLib.cpp - a STAND-IN, not the original Netmarble library.
//
// The original CPSSOLib_MT.lib is not in the source archive we have (the
// archive carries only NetmarbleLib/CPSSOLib.h, which declares two functions).
// This file implements those two declarations so the project links.  It is a
// stub: it reads the cookie as a plain "key=value; key=value" string, and
// IsCPTimeOut always returns false (never timed out).
//
// Only the Netmarble cookie login path calls these (Player/State/Login/Init.cpp,
// onNetmarbleLogin), and that path is closed by NetmarbleLogin=0 in Config.ini,
// so nothing on the normal ID/password login goes through this file.
// ---------------------------------------------------------------------------

#include "CPSSOLib.h"

#include <string.h>
#include <stdlib.h>

static bool FindPair( const char * szCpCookie, const char * szVar, const char ** ppszValue, int * pnLen )
{
	if( !szCpCookie || !szVar || !*szVar )	return false;

	const size_t nVar	= strlen( szVar );
	const char * p		= szCpCookie;

	while( p && *p )
	{
		while( *p == ' ' || *p == ';' || *p == '&' )	p++;

		const char * pEq = strchr( p, '=' );
		if( !pEq )								return false;

		if( (size_t)( pEq - p ) == nVar && 0 == strncmp( p, szVar, nVar ) )
		{
			const char * pVal	= pEq + 1;
			const char * pEnd	= pVal;
			while( *pEnd && *pEnd != ';' && *pEnd != '&' )	pEnd++;

			*ppszValue	= pVal;
			*pnLen		= (int)( pEnd - pVal );
			return true;
		}

		const char * pNext = strpbrk( pEq, ";&" );
		p = pNext ? pNext + 1 : NULL;
	}

	return false;
}

bool GetCPCookieValue( const char * szCpCookie, const char * szVar, char * pstrRtnValue )
{
	const char *	pValue	= NULL;
	int				nLen	= 0;

	if( !pstrRtnValue )								return false;
	if( !FindPair( szCpCookie, szVar, &pValue, &nLen ) )	return false;
	if( nLen <= 0 )									return false;

	memcpy( pstrRtnValue, pValue, (size_t)nLen );
	pstrRtnValue[ nLen ] = 0;

	return true;
}

bool IsCPTimeOut( const char * szCpCookie )
{
	// the stub never reports a timeout
	( void )szCpCookie;
	return false;
}
