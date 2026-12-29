#pragma once

// ===========================================================================
//  Share/Packet/LoginRevo.h
//
//  The login the deployed SAREVO client actually speaks:
//
//      111  client -> server   4 bytes, no payload
//      112  server -> client   36 bytes, 32-byte nonce at +4
//      113  client -> server   388 bytes, 384 opaque bytes at +4
//      101  server -> client   213 bytes, result +4, index +8, text +0xc
//
//  Read out of SAREVO/game/CShell.dll, 3,973,120 bytes,
//  md5 5467eece716992ec2b609c45b88ea035. See flows/01-login.md.
//
//  This file sits next to Login.h and includes it, so CPacket and the build
//  flavour includes come from exactly where they always do.
//
//  Login.h is not touched. CQ_Login (100) and SA_Login (101) keep their 2009
//  shape, and a 2009 client keeps logging in the old way.
// ===========================================================================
#include "./Login.h"

namespace Packet {			namespace Login {

enum						{ s_nRevoLoginCode = 111 };

// ---------------------------------------------------------------------------
//  111 CQ_LoginRevo - client -> server, 4 bytes, no payload.
//  The client sends this before it knows anything about the account, and the
//  account never appears in clear on the wire.
// ---------------------------------------------------------------------------
struct CQ_LoginRevo
:	public					CPacket
{
	enum					{ s_nCode = s_nRevoLoginCode + 0, };		// 111
};

// ---------------------------------------------------------------------------
//  112 SN_LoginNonce - server -> client, 36 bytes.
//  The client requires exactly 0x24 bytes (0x1015ede7) and takes the 32 bytes
//  at +4 as the nonce it echoes back inside the ciphertext (0x1015edf1,
//  0x1015ee02).
// ---------------------------------------------------------------------------
struct SN_LoginNonce
:	public					CPacket
{
	enum					{ s_nCode = s_nRevoLoginCode + 1, };		// 112

	unsigned char			m_byNonce[ 32 ];
};

// ---------------------------------------------------------------------------
//  113 CQ_LoginRevoAnswer - client -> server, 388 bytes.
//  384 bytes of RSA-3072 OAEP-SHA256 ciphertext. There is no key for it in
//  this distribution, so it is carried and discarded, never decrypted.
// ---------------------------------------------------------------------------
struct CQ_LoginRevoAnswer
:	public					CPacket
{
	enum					{ s_nCode = s_nRevoLoginCode + 2, };		// 113

	unsigned char			m_byOpaque[ 384 ];
};

// ---------------------------------------------------------------------------
//  101 SA_LoginRevo - server -> client, 213 bytes.
//  Result byte at +4 (0 = success), index dword at +8, text at +0xc, 201
//  bytes, NUL padded (0x1015f1d7, 0x1015f21d, 0x1015f30b).
//
//  This is not SA_Login. The deployed client reads a text field at +0xc that
//  the 2009 struct does not have. Keep the two apart.
// ---------------------------------------------------------------------------
struct SA_LoginRevo
:	public					CPacket
{
	enum					{ s_nCode = 101, };	// the login reply, same code as SA_Login

	struct E_RESULT {		enum ENUM {
		SUCCESS				= 0,
		FAIL_REFUSED		= 12,	// inside the client's 0..12 switch (0x1015f494)
	}; /* ENUM */			}; /* E_RESULT */

	unsigned char			m_byResult;		// +0x004
										// +0x005..+0x007 padding
	int						m_nIndex;		// +0x008
	char					m_strText[ 201 ];// +0x00c
};

} /* Login */				} /* Packet */
