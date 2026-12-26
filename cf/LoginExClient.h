// ===========================================================================
//  LoginExClient.h  -  the password login, client side
//
//  CQ_LoginEx: account (120 bytes) + sha256(password) (32 bytes).  The server
//  runs SA_LoginEx, which returns the stored salt/hash, and checks PBKDF2 over
//  the digest we send.  The password itself never leaves this machine.
// ===========================================================================
#pragma once

#include <windows.h>
#include <bcrypt.h>

#pragma comment(lib, "bcrypt.lib")

namespace LoginExClient
{
	inline bool Sha256( const unsigned char * i_pData, int i_nLen, unsigned char * o_pOut )
	{
		BCRYPT_ALG_HANDLE hAlg = NULL;
		BCRYPT_HASH_HANDLE hHash = NULL;
		bool bOk = false;

		if( BCryptOpenAlgorithmProvider( &hAlg, BCRYPT_SHA256_ALGORITHM, NULL, 0 ) < 0 )
		{
			return false;
		}
		if( BCryptCreateHash( hAlg, &hHash, NULL, 0, NULL, 0, 0 ) < 0 )
		{
			BCryptCloseAlgorithmProvider( hAlg, 0 );
			return false;
		}
		if( BCryptHashData( hHash, (PUCHAR)i_pData, (ULONG)i_nLen, 0 ) < 0 )
		{
			BCryptDestroyHash( hHash );
			BCryptCloseAlgorithmProvider( hAlg, 0 );
			return false;
		}
		if( BCryptFinishHash( hHash, o_pOut, 32, 0 ) < 0 )
		{
			bOk = false;
		}
		else
		{
			bOk = true;
		}

		BCryptDestroyHash( hHash );
		BCryptCloseAlgorithmProvider( hAlg, 0 );
		return bOk;
	}
}
