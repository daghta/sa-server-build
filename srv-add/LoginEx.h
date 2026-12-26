#pragma once

// The password login. Include this AFTER Share/Packet/Login.h, so CPacket and
// the other Packet::Login types are already defined.
//
// Two things live here:
//   Packet::Login::CQ_LoginEx   the client packet: account + sha256(password)
//   ...::LoginEx::Verify        the PBKDF2 check, using Windows CNG only

#include <windows.h>
#include <bcrypt.h>

#pragma comment(lib, "bcrypt.lib")

namespace Packet {			namespace Login {

struct CQ_LoginEx
:	public					CPacket
{
	enum					{ s_nCode = 110 };
	enum					{ s_nAccount = 120, s_nDigest = 32 };

	void					Set( const char * i_szAccount, const unsigned char * i_pDigest )
	{
		int i;
		for( i = 0; i < s_nAccount; i++ )
		{
			m_strAccount[ i ]	= i_szAccount[ i ];
			if( m_strAccount[ i ] == '\0' )
			{
				break;
			}
		}
		m_strAccount[ s_nAccount - 1 ] = '\0';

		for( i = 0; i < s_nDigest; i++ )
		{
			m_byDigest[ i ]	= i_pDigest[ i ];
		}

		this->SetLength( sizeof( CQ_LoginEx ) );
	}

	const char *			GetAccount() const	{ return m_strAccount; }
	const unsigned char *	GetDigest() const	{ return m_byDigest; }

private:
	char					m_strAccount[ s_nAccount ];
	unsigned char			m_byDigest[ s_nDigest ];
};

} /* Login */				} /* Packet */

namespace GameServer {		namespace Player {			namespace State {
namespace Login {			namespace LoginEx {

inline int					HexVal( char i_c )
{
	if( i_c >= '0' && i_c <= '9' )	return i_c - '0';
	if( i_c >= 'a' && i_c <= 'f' )	return i_c - 'a' + 10;
	if( i_c >= 'A' && i_c <= 'F' )	return i_c - 'A' + 10;
	return -1;
}

// Hex text in, bytes out. Returns false on an odd length or a bad character.
inline bool					HexToBytes( const char * i_szHex, unsigned char * o_pOut, int i_nOutLen )
{
	if( i_szHex == NULL || o_pOut == NULL )
	{
		return false;
	}
	for( int i = 0; i < i_nOutLen; i++ )
	{
		int hi = HexVal( i_szHex[ i * 2 ] );
		int lo = HexVal( i_szHex[ i * 2 + 1 ] );
		if( hi < 0 || lo < 0 )
		{
			return false;
		}
		o_pOut[ i ] = (unsigned char)( ( hi << 4 ) | lo );
	}
	return true;
}

// The one place the password format lives. The site and this code must agree:
//   input = sha256(password)  (the 32 bytes the client sends)
//   hash  = PBKDF2-HMAC-SHA256(input, salt, iter, 32)
// The comparison is byte by byte over the whole length, never an early exit.
inline bool					Verify( const char * i_szDigestHex,
									const char * i_szSaltHex,
									int i_nIter,
									const char * i_szHashHex )
{
	unsigned char digest[ 32 ];
	unsigned char salt[ 16 ];
	unsigned char want[ 32 ];
	unsigned char got[ 32 ];

	if( !HexToBytes( i_szDigestHex, digest, 32 ) )	return false;
	if( !HexToBytes( i_szSaltHex, salt, 16 ) )		return false;
	if( !HexToBytes( i_szHashHex, want, 32 ) )		return false;
	if( i_nIter < 1000 || i_nIter > 10000000 )		return false;

	BCRYPT_ALG_HANDLE hAlg = NULL;
	if( BCryptOpenAlgorithmProvider( &hAlg, BCRYPT_SHA256_ALGORITHM, NULL, BCRYPT_ALG_HANDLE_HMAC_FLAG ) < 0 )
	{
		return false;
	}

	NTSTATUS st = BCryptDeriveKeyPBKDF2( hAlg, digest, 32, salt, 16,
										 (ULONGLONG)i_nIter, got, 32, 0 );

	BCryptCloseAlgorithmProvider( hAlg, 0 );

	if( st < 0 )
	{
		return false;
	}

	unsigned char diff = 0;
	for( int i = 0; i < 32; i++ )
	{
		diff |= (unsigned char)( got[ i ] ^ want[ i ] );
	}
	return diff == 0;
}

} /* LoginEx */				} /* Login */				} /* State */
} /* Player */				} /* GameServer */
