#!/bin/sh
#
# Builds and runs the clan proofs on any Linux box with g++:
#
#   clan-client-parse-test  the three client list parsers on multi-row tables,
#                           with the old nested-strtok versions alongside them
#   clan-server-test        the chat frame length, the list pagers over 50
#                           members and 64 clans, the roster fill, the info row
#   clan-e2e-test           server frames -> client parser: 50 members in,
#                           50 members out, every frame under 256 bytes
#
# The parse helpers and the page sender are extracted verbatim from the two
# source files, so the tests run the shipped code and not a copy of it.
#
set -e

here=$(cd "$(dirname "$0")" && pwd)
src=$(cd "$here/.." && pwd)
out=${1:-/tmp/clan-tests}

rm -rf "$out"
mkdir -p "$out/x/Jolyo/NJean/Application" "$out/x/a/b/c/d"

# the packet header the clan structs include
cat > "$out/x/Jolyo/NJean/Application/Packet.h" <<'PKT'
#pragma once
struct CPacket
{
	short	m_nLength;
	short	m_nCommand;
	CPacket( short nLength, short nCommand ) : m_nLength( nLength ), m_nCommand( nCommand ) {}
	CPacket() {}
	short	GetLength()					{ return m_nLength; }
	void	SetLength( int nLength )	{ m_nLength = (short)nLength; }
	short	GetCommand()				{ return m_nCommand; }
	void	SetCommand( short n )		{ m_nCommand = n; }
};
PKT

cp "$src/ClanMgr3.h"    "$out/x/ClanMgr3.h"
cp "$src/ClanPacket5.h" "$out/x/a/b/c/d/ClanPacket5.h"

# the client parser, verbatim
awk '/---- clan table parsing/{f=1} /^static const char \*[ \t]*s_szRankName/{f=0} f' \
	"$src/ScreenClan8.cpp" > "$out/x/clan_parse_extract.h"

# the server page sender, verbatim
awk '/^template< class T >$/{f=1} /^Lobby::onClanCreate/{f=0} f' "$src/Lobby8.cpp" \
	| sed '$ { /^void$/d }' > "$out/x/send_pages_extract.h"

for t in clan-client-parse-test clan-server-test clan-e2e-test; do
	echo "== $t"
	g++ -std=c++11 -O0 -Wall -Wno-format -Wno-class-memaccess -Wno-unused-but-set-variable \
		-I"$out/x" -I"$here" -o "$out/$t" "$here/$t.cpp"
	"$out/$t"
	echo
done

echo "all three suites ran"
