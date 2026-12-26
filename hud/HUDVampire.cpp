// ---------------------------------------------------------------------------
//
// MODULE  : HUDVampire.cpp
//
// PURPOSE : the vampire mode HUD - HP bar, the countdown before the change, and
//           how many humans and how many vampires are left
//
// ---------------------------------------------------------------------------
//
// Everything is drawn with art the client already ships, and every number below
// is measured off that art, not guessed:
//
//   SA_INTERFACE/HUD/BAR/HEALTH_BAR.DTX   128x32, the drawn part is x 0..85 and
//                                         y 0..25.  "HP" sits in the left part
//                                         and the empty track starts at x 35.
//   SA_INTERFACE/HUD/BAR/ARMOR_BAR.DTX    the same bar, "AP", for a vampire
//   SA_INTERFACE/HUD/TIMER/t-0..9.DTX     16x32, the glyph is 16x21 with empty
//                                         rows under it
//   SA_INTERFACE/HUD/SCORE/BLUELIGHT.DTX  64x32 plate, the human marker
//   SA_INTERFACE/HUD/SCORE/REDLIGHT.DTX   64x32 plate, the vampire marker
//
// No colour is invented: the bar is the game's own art, the empty part of it is
// the same art at a lower alpha, and the two markers are the game's own plates.
//
// The numbers come from the server, not from a simulation:
//   CVampireState::Get()->GetHealthMax( role )  100 / 5000 / 2000
//   g_pPlayerStats->GetHealth()                 the local player's HP
//   g_nVampireRemainSec / g_byVampirePhase      the countdown
//   g_byVampireHumans / g_byVampireVampires     the two counts
//
// GetHealthPct() is deliberately not used: it answers 1.0 until the client
// simulates the vampire HP, so the bar would always read full.  The maximum
// comes from the mode, the current value from the player stats.
//
// Every number is a console variable:
//
//   vh_hud          1     0 hides the whole block
//   vh_x            -1    left edge in the 800x600 hud space, -1 centres it
//   vh_y            548   top edge
//   vh_bar_w        86    bar width, the art's own width
//   vh_bar_h        26    bar height, the art's own height
//   vh_digit_h      26    digit height, a digit is 0.76 of that wide
//   vh_gap          6     space between the pieces
//   vh_track_alpha  90    alpha of the empty part of the bar, 0..255
//   vh_show_counts  1     0 hides the two counts
//   vh_show_timer   1     0 hides the countdown
//   vh_fill_human   0xFFFFFF   fill colour while you are a human, 0xRRGGBB
//   vh_fill_vamp    0xFFFFFF   fill colour while you are a vampire
//
// ---------------------------------------------------------------------------

#include "stdafx.h"
#include "HUDMgr.h"
#include "InterfaceMgr.h"
#include "InterfaceResMgr.h"
#include "ClientUtilities.h"
#include "PlayerStats.h"
#include "Controlconstant.h"
#include "Vampire.h"

// The client keeps the last SN_VampireInfo in four globals that live in
// Network.cpp.  They are declared here instead of pulling Network.h into the
// HUD: that header carries six packet headers and a handful of using
// declarations the HUD has no business seeing.  A redeclaration must match the
// definition, so a change on the network side breaks this build loudly instead
// of quietly reading the wrong bytes.
extern unsigned short	g_nVampireRemainSec;
extern unsigned char	g_byVampireHumans;
extern unsigned char	g_byVampireVampires;
extern unsigned char	g_byVampirePhase;

#include "HUDVampire.h"

// the digit cell: 16 wide, the glyph is the top 21 rows of 32
#define VH_DIGIT_W			16.0f
#define VH_DIGIT_H			32.0f
#define VH_DIGIT_GLYPH_H	21.0f
#define VH_DIGIT_ASPECT		( VH_DIGIT_W / VH_DIGIT_GLYPH_H )
#define VH_DIGIT_V1			( VH_DIGIT_GLYPH_H / VH_DIGIT_H )

// the bar art: 128x32 texture, drawn part 86x26, the track starts at x 35
#define VH_BAR_TEX_W		128.0f
#define VH_BAR_TEX_H		32.0f
#define VH_BAR_ART_W		86.0f
#define VH_BAR_ART_H		26.0f
#define VH_BAR_TRACK_X		35.0f
#define VH_BAR_U1			( VH_BAR_ART_W / VH_BAR_TEX_W )
#define VH_BAR_V1			( VH_BAR_ART_H / VH_BAR_TEX_H )
#define VH_BAR_TRACK_U		( VH_BAR_TRACK_X / VH_BAR_TEX_W )
#define VH_BAR_TRACK_UW		( ( VH_BAR_ART_W - VH_BAR_TRACK_X ) / VH_BAR_TEX_W )

// the marker plates: 64x32
#define VH_ICON_ASPECT		2.0f


CHUDVampire::CHUDVampire()
{
	m_bInitted	= LTFALSE;
	m_hBarHuman	= LTNULL;
	m_hBarVamp	= LTNULL;
	m_hIconHuman= LTNULL;
	m_hIconVamp	= LTNULL;
	for( int i = 0; i < 10; ++ i )
	{
		m_hDigit[ i ] = LTNULL;
	}

	m_fX		= 0.0f;
	m_fY		= 548.0f;
	m_fBarW		= VH_BAR_ART_W;
	m_fBarH		= VH_BAR_ART_H;
	m_fDigitH	= 26.0f;
	m_fGap		= 6.0f;
}

// ---------------------------------------------------------------------------
// The HUD manager stops the whole HUD when one item's Init fails, so a missing
// texture must never fail here: the block simply does not draw.
// ---------------------------------------------------------------------------
LTBOOL CHUDVampire::Init()
{
	char szTex[ 128 ];
	int	 i;

	m_hBarHuman	= g_pInterfaceResMgr->GetTexture( "SA_INTERFACE/HUD/BAR/HEALTH_BAR.DTX" );
	m_hBarVamp	= g_pInterfaceResMgr->GetTexture( "SA_INTERFACE/HUD/BAR/ARMOR_BAR.DTX" );

	for( i = 0; i < 10; ++ i )
	{
		sprintf( szTex, "SA_INTERFACE/HUD/TIMER/t-%d.DTX", i );
		m_hDigit[ i ] = g_pInterfaceResMgr->GetTexture( szTex );
	}

	m_hIconHuman = g_pInterfaceResMgr->GetTexture( "SA_INTERFACE/HUD/SCORE/BLUELIGHT.DTX" );
	m_hIconVamp	 = g_pInterfaceResMgr->GetTexture( "SA_INTERFACE/HUD/SCORE/REDLIGHT.DTX" );

	m_bInitted = LTTRUE;
	if( m_hBarHuman == LTNULL || m_hBarVamp == LTNULL ||
		m_hIconHuman == LTNULL || m_hIconVamp == LTNULL )
	{
		m_bInitted = LTFALSE;
	}
	for( i = 0; i < 10; ++ i )
	{
		if( m_hDigit[ i ] == LTNULL )
		{
			m_bInitted = LTFALSE;
		}
	}

	UpdateLayout();

	return LTTRUE;
}

void CHUDVampire::Term()
{
	m_bInitted	= LTFALSE;
	m_hBarHuman	= LTNULL;
	m_hBarVamp	= LTNULL;
	m_hIconHuman= LTNULL;
	m_hIconVamp	= LTNULL;
	for( int i = 0; i < 10; ++ i )
	{
		m_hDigit[ i ] = LTNULL;
	}
}

void CHUDVampire::UpdateLayout()
{
	int nBarW	= GetConsoleInt( "vh_bar_w", (int)VH_BAR_ART_W );
	int nBarH	= GetConsoleInt( "vh_bar_h", (int)VH_BAR_ART_H );
	int nDigH	= GetConsoleInt( "vh_digit_h", 26 );
	int nGap	= GetConsoleInt( "vh_gap", 6 );

	if( nBarW < 40 )	nBarW = 40;
	if( nBarH < 8 )		nBarH = 8;
	if( nDigH < 8 )		nDigH = 8;
	if( nGap < 0 )		nGap = 0;

	m_fBarW		= (float)nBarW;
	m_fBarH		= (float)nBarH;
	m_fDigitH	= (float)nDigH;
	m_fGap		= (float)nGap;

	// the block: marker, two digits, the bar, two digits, marker
	const float fDigitW	= m_fDigitH * VH_DIGIT_ASPECT;
	const float fIconW	= m_fDigitH * VH_ICON_ASPECT;
	const float fBlockW	= fIconW + m_fGap + ( 2.0f * fDigitW ) + m_fGap
						+ m_fBarW
						+ m_fGap + ( 2.0f * fDigitW ) + m_fGap + fIconW;

	int nX = GetConsoleInt( "vh_x", -1 );
	if( nX < 0 )
	{
		nX = (int)( ( (float)USABLE_WIDTH_I - fBlockW ) * 0.5f );
	}
	m_fX = (float)nX;
	m_fY = (float)GetConsoleInt( "vh_y", 548 );
}

void CHUDVampire::Quad( LTPoly_GT4 & poly, HTEXTURE hTex,
						float fX, float fY, float fW, float fH,
						float fU, float fV, float fUW, float fVH, uint32 nColor )
{
	g_pDrawPrim->SetXYWH( &poly, fX, fY, fW, fH );
	SetupQuadUVs( poly, hTex, fU, fV, fUW, fVH );
	g_pDrawPrim->SetRGBA( &poly, nColor );
	g_pDrawPrim->SetTexture( hTex );
	g_pDrawPrim->DrawPrim( &poly, 1 );
}

void CHUDVampire::Digits2( int nValue, float fBoxX, float fY, float fDigitW, float fDigitH, uint32 nColor )
{
	if( nValue < 0 )	nValue = 0;
	if( nValue > 99 )	nValue = 99;

	const int nTens = nValue / 10;
	const int nOnes = nValue % 10;

	// a single digit sits in the second cell, so the number stays right aligned
	if( nTens > 0 )
	{
		Quad( m_Poly[ 0 ], m_hDigit[ nTens ], fBoxX, fY, fDigitW, fDigitH,
			  0.0f, 0.0f, 1.0f, VH_DIGIT_V1, nColor );
	}
	Quad( m_Poly[ 0 ], m_hDigit[ nOnes ], fBoxX + fDigitW, fY, fDigitW, fDigitH,
		  0.0f, 0.0f, 1.0f, VH_DIGIT_V1, nColor );
}

void CHUDVampire::HPBar( float fX, float fY, float fW, float fH )
{
	CVampireState * pState = CVampireState::Get();
	if( pState == LTNULL )
	{
		return;
	}

	const int nRole	= pState->GetLocalRole();
	HTEXTURE  hBar	= ( nRole == CVampireState::VAMPIRE ) ? m_hBarVamp : m_hBarHuman;

	// the empty part: the game's own bar, dimmed with alpha only
	int nAlpha = GetConsoleInt( "vh_track_alpha", 90 );
	if( nAlpha < 0 )	nAlpha = 0;
	if( nAlpha > 255 )	nAlpha = 255;

	Quad( m_Poly[ 0 ], hBar, fX, fY, fW, fH,
		  0.0f, 0.0f, VH_BAR_U1, VH_BAR_V1,
		  ( (uint32)nAlpha << 24 ) | 0x00FFFFFF );

	// the filled part, drawn over the track only: "HP" and the frame stay whole
	float fPct = 0.0f;
	const int nMax = pState->GetHealthMax( nRole );
	if( nMax > 0 && g_pPlayerStats != LTNULL )
	{
		fPct = (float)g_pPlayerStats->GetHealth() / (float)nMax;
	}
	if( fPct < 0.0f )	fPct = 0.0f;
	if( fPct > 1.0f )	fPct = 1.0f;

	// the fill colour is 0xRRGGBB, white by default, which leaves the game's own
	// bar exactly as it was drawn.  Human and vampire have a key each so the two
	// can be told apart by colour without touching the art.
	uint32 nFill = ( nRole == CVampireState::VAMPIRE )
				 ? (uint32)GetConsoleInt( "vh_fill_vamp", 0xFFFFFF )
				 : (uint32)GetConsoleInt( "vh_fill_human", 0xFFFFFF );
	nFill = ( nFill & 0x00FFFFFF ) | 0xFF000000;

	if( fPct > 0.0f )
	{
		const float fTrackX = ( VH_BAR_TRACK_X / VH_BAR_ART_W ) * fW;
		const float fTrackW = ( ( VH_BAR_ART_W - VH_BAR_TRACK_X ) / VH_BAR_ART_W ) * fW;

		Quad( m_Poly[ 0 ], hBar, fX + fTrackX, fY, fTrackW * fPct, fH,
			  VH_BAR_TRACK_U, 0.0f, VH_BAR_TRACK_UW * fPct, VH_BAR_V1, nFill );
	}
}

void CHUDVampire::CountDown( float fCenterX, float fY, float fDigitW, float fDigitH, float fGap )
{
	const int nRemain = (int)g_nVampireRemainSec;
	if( nRemain <= 0 )
	{
		return;
	}

	int nMin = nRemain / 60;
	if( nMin > 99 )	nMin = 99;
	const int nSec = nRemain % 60;

	// minutes, a gap where the colon would be, seconds
	const float fW = ( 4.0f * fDigitW ) + fGap;
	const float fX = fCenterX - ( fW * 0.5f );

	Digits2( nMin, fX, fY, fDigitW, fDigitH, 0xFFFFFFFF );
	Digits2( nSec, fX + ( 2.0f * fDigitW ) + fGap, fY, fDigitW, fDigitH, 0xFFFFFFFF );
}

void CHUDVampire::Render()
{
	if( LTFALSE == m_bInitted )
	{
		return;
	}
	if( GetConsoleInt( "vh_hud", 1 ) == 0 )
	{
		return;
	}

	CVampireState * pState = CVampireState::Get();
	if( pState == LTNULL || LTFALSE == pState->IsActive() )
	{
		return;
	}

	const float fXRatio	= g_pInterfaceResMgr->GetXRatio();
	const float fYRatio	= g_pInterfaceResMgr->GetYRatio();

	const float fDW		= m_fDigitH * VH_DIGIT_ASPECT * fXRatio;
	const float fDH		= m_fDigitH * fYRatio;
	const float fIW		= m_fDigitH * VH_ICON_ASPECT * fXRatio;
	const float fIH		= m_fDigitH * fYRatio;
	const float fG		= m_fGap * fXRatio;
	const float fBarW	= m_fBarW * fXRatio;
	const float fBarH	= m_fBarH * fYRatio;

	const float fX = m_fX * fXRatio;
	const float fY = m_fY * fYRatio;

	const LTBOOL bCounts = ( GetConsoleInt( "vh_show_counts", 1 ) != 0 ) ? LTTRUE : LTFALSE;

	// marker, human count, bar, vampire count, marker
	float x = fX;

	if( bCounts )
	{
		Quad( m_Poly[ 0 ], m_hIconHuman, x, fY, fIW, fIH, 0.0f, 0.0f, 1.0f, 1.0f, 0xFFFFFFFF );
		x += fIW + fG;
		Digits2( (int)g_byVampireHumans, x, fY, fDW, fDH, 0xFFFFFFFF );
		x += ( 2.0f * fDW ) + fG;
	}

	const float fBarX = x;
	HPBar( fBarX, fY, fBarW, fBarH );
	x += fBarW + fG;

	if( bCounts )
	{
		Digits2( (int)g_byVampireVampires, x, fY, fDW, fDH, 0xFFFFFFFF );
		x += ( 2.0f * fDW ) + fG;
		Quad( m_Poly[ 0 ], m_hIconVamp, x, fY, fIW, fIH, 0.0f, 0.0f, 1.0f, 1.0f, 0xFFFFFFFF );
	}

	// the countdown sits above the bar while the mode is still waiting
	if( GetConsoleInt( "vh_show_timer", 1 ) != 0 && g_byVampirePhase == 0 )
	{
		CountDown( fBarX + ( fBarW * 0.5f ), fY - fDH - fG, fDW, fDH, fG );
	}
}
