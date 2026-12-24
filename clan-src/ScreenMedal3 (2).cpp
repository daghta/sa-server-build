#include "stdafx.h"

#include "ScreenMedal.h"
#include "ScreenMgr.h"
#include "InterfaceMgr.h"
#include "LayoutMgr.h"
#include "GameClientShell.h"

//
// Player info / medal screen, built on the Revo client's own art.
//
// Every box on this screen is a quad of a real texture that ships with the
// client (SA_INTERFACE\Menu\Textures\Medal\*.dtx).  The layout is the one in
// the approved drawing: window frame, tab row, category tree on the left, the
// progress list in the middle, the 4 x 7 medal grid under it and the four
// badge frames on the right.
//
// No mission or medal data exists on the server yet, so every string below is
// placeholder text and the numbers are sample values.
//

#define MEDAL_TEX_DIR		"SA_INTERFACE\\Menu\\Textures\\Medal\\"

// 800 x 600 client space
#define WIN_X				16
#define WIN_Y				40
#define WIN_W				768
#define WIN_H				520
#define WIN_TITLE_H			28

#define TAB_X0				26
#define TAB_STEP			126
#define TAB_Y				74
#define TAB_W				117
#define TAB_H				24
#define TAB_SRC_Y			1
#define TAB_SRC_H			25

#define LEFT_X				26
#define LEFT_Y				112
#define LEFT_W				190
#define LEFT_H				396

#define MID1_X				226
#define MID1_Y				112
#define MID1_W				336
#define MID1_H				190

#define MID2_X				226
#define MID2_Y				312
#define MID2_W				336
#define MID2_H				196

#define RIGHT_X				566
#define RIGHT_Y				112
#define RIGHT_W				190
#define RIGHT_H				396

// descframe: a framed panel.  Its art is 512 x 457 inside a 512 x 512 canvas,
// the rest of the canvas is transparent.
#define DF_INSET_L			6
#define DF_INSET_T			10
#define DF_INSET_R			6
#define DF_INSET_B			6
#define DF_ART_W			512
#define DF_ART_H			457

// texture slots
enum
{
	MT_DESCFRAME = 0,
	MT_USERINFO,
	MT_BARN,
	MT_BARH,
	MT_WHITE,
	MT_TAB,						// tab art: ON, OFF, OVER
	MT_MEDAL = MT_TAB + 3,		// 4 groups x 7 ranks x 2 states
	MT_SMALL = MT_MEDAL + 56,	// 4 small framed medals
	MT_COUNT = MT_SMALL + 4
};

CScreenMedal*	g_pScreenMedal = LTNULL;

//
// Placeholder content: the mission and medal systems do not exist yet.
//
static const char * s_szTree[ MEDAL_TREE_ROWS ] =
{
	"MILITARY MERIT",
	"   Honor unit",
	"   Rank duty",
	"   Special medal",
	"   Sidearm",
	"   Melee",
	"   Special weapon",
	"COMBAT SUPPORT",
	"   Combat support",
	"   Intel support",
	"   Advance support",
	"   Special support",
	"WAR",
	"   Team deathmatch",
	"   Bomb mission",
	"   Head-on",
	"   Survival",
	"OPERATION",
	"   Mission win",
	"   Mission count",
	"   Return alive",
	"   Resupply ally",
};

static const char * s_szProgressName[ MEDAL_PROGRESS_ROWS ] =
{
	"Honor unit", "Rank duty", "Special medal", "Sidearm", "Melee",
	"Special weapon", "Combat support", "Intel support", "Advance support", "Special support",
};

static const int s_nProgressPct[ MEDAL_PROGRESS_ROWS ] =
{
	100, 25, 0, 100, 0, 100, 100, 100, 100, 100,
};

static const char * s_szGridName[ MEDAL_GRID_ROWS ] =
{
	"COMBAT", "SERVICE", "WAR", "OPERATION",
};

static const int s_nGridUnlocked[ MEDAL_GRID_ROWS ] =
{
	4, 3, 3, 1,
};

static const char * s_szBadgeName[ MEDAL_BADGE_ROWS ] =
{
	"COMBAT MEDAL", "SERVICE MEDAL", "WAR MEDAL", "OPERATION MEDAL",
};

static const char * s_szTabState[ 3 ] =
{
	"TABON", "TABOFF", "TABOVER",
};

static const char * s_szTabLabel[ 3 ] =
{
	"USER INFO", "EQUIPMENT", "MEDALS",
};

CScreenMedal::CScreenMedal()
{
	m_pBtnOK	= LTNULL;
	m_nTab		= 2;

	for( int i = 0; i < MT_COUNT; i++ )
	{
		m_hTex[ i ]		= LTNULL;
		m_nTexW[ i ]	= 0;
		m_nTexH[ i ]	= 0;
	}

	for( int i = 0; i < MEDAL_TEXT_ROWS; i++ )	m_pText[ i ]	= LTNULL;
}

CScreenMedal::~CScreenMedal()
{
	Term();
}

void CScreenMedal::LoadTexture( int nTex, const char * szName )
{
	char szPath[ 128 ]	= {0, };
	_snprintf( szPath, sizeof( szPath ) - 1, "%s%s.dtx", MEDAL_TEX_DIR, szName );

	m_hTex[ nTex ]	= g_pInterfaceResMgr->GetTexture( szPath );
	if( m_hTex[ nTex ] )
	{
		g_pTexInterface->GetTextureDims( m_hTex[ nTex ], m_nTexW[ nTex ], m_nTexH[ nTex ] );
	}
}

LTBOOL CScreenMedal::Build()
{
	char szName[ 64 ]	= {0, };

	LoadTexture( MT_DESCFRAME,	"DESCFRAME" );
	LoadTexture( MT_USERINFO,	"USERINFO" );
	LoadTexture( MT_BARN,		"ACHIEVEBARN" );
	LoadTexture( MT_BARH,		"ACHIEVBARH" );
	LoadTexture( MT_WHITE,		"WHITE" );

	for( int s = 0; s < 3; s++ )
	{
		LoadTexture( MT_TAB + s, s_szTabState[ s ] );
	}

	for( int g = 0; g < MEDAL_GRID_ROWS; g++ )
	{
		for( int r = 0; r < MEDAL_GRID_COLS; r++ )
		{
			for( int l = 0; l < 2; l++ )
			{
				_snprintf( szName, sizeof( szName ) - 1, "MEDAL%d_%d_%d", g, r + 1, l );
				LoadTexture( MT_MEDAL + ( ( g * MEDAL_GRID_COLS ) + r ) * 2 + l, szName );
			}
		}

		_snprintf( szName, sizeof( szName ) - 1, "SMALLMEDAL%d_7_0", g );
		LoadTexture( MT_SMALL + g, szName );
	}

	// text objects: title, tree, progress names, progress values, grid rows,
	// badge names, badge states, the OK label
	int nIdx	= 0;

	m_pText[ nIdx ]	= new CSAD3DText();
	m_pText[ nIdx ]->CreateD3DText( 200, 16, true );
	m_pText[ nIdx ]->SetTextColor( RGB(222,228,236), RGB(0,0,0) );
	m_pText[ nIdx ]->SetTransparent( true );
	nIdx++;

	for( int i = 0; i < MEDAL_TREE_ROWS; i++, nIdx++ )
	{
		m_pText[ nIdx ]	= new CSAD3DText();
		m_pText[ nIdx ]->CreateD3DText( 176, 14, s_szTree[ i ][ 0 ] != ' ' );
		m_pText[ nIdx ]->SetTextColor( RGB(226,230,240), RGB(0,0,0) );
		m_pText[ nIdx ]->SetTransparent( true );
	}

	for( int i = 0; i < MEDAL_PROGRESS_ROWS; i++, nIdx++ )
	{
		m_pText[ nIdx ]	= new CSAD3DText();
		m_pText[ nIdx ]->CreateD3DText( 200, 14 );
		m_pText[ nIdx ]->SetTextColor( RGB(210,214,224), RGB(0,0,0) );
		m_pText[ nIdx ]->SetTransparent( true );
	}

	for( int i = 0; i < MEDAL_PROGRESS_ROWS; i++, nIdx++ )
	{
		m_pText[ nIdx ]	= new CSAD3DText();
		m_pText[ nIdx ]->CreateD3DText( 44, 14 );
		m_pText[ nIdx ]->SetTextColor( RGB(150,220,150), RGB(0,0,0) );
		m_pText[ nIdx ]->SetTransparent( true );
	}

	for( int i = 0; i < MEDAL_GRID_ROWS; i++, nIdx++ )
	{
		m_pText[ nIdx ]	= new CSAD3DText();
		m_pText[ nIdx ]->CreateD3DText( 56, 12 );
		m_pText[ nIdx ]->SetTextColor( RGB(200,206,218), RGB(0,0,0) );
		m_pText[ nIdx ]->SetTransparent( true );
	}

	for( int i = 0; i < MEDAL_BADGE_ROWS; i++, nIdx++ )
	{
		m_pText[ nIdx ]	= new CSAD3DText();
		m_pText[ nIdx ]->CreateD3DText( 124, 14 );
		m_pText[ nIdx ]->SetTextColor( RGB(210,214,224), RGB(0,0,0) );
		m_pText[ nIdx ]->SetTransparent( true );
	}

	for( int i = 0; i < MEDAL_BADGE_ROWS; i++, nIdx++ )
	{
		m_pText[ nIdx ]	= new CSAD3DText();
		m_pText[ nIdx ]->CreateD3DText( 60, 12 );
		m_pText[ nIdx ]->SetTextColor( RGB(130,136,148), RGB(0,0,0) );
		m_pText[ nIdx ]->SetTransparent( true );
	}

	for( int i = 0; i < 3; i++, nIdx++ )
	{
		m_pText[ nIdx ]	= new CSAD3DText();
		m_pText[ nIdx ]->CreateD3DText( 110, 14, true );
		m_pText[ nIdx ]->SetTextColor( ( i == 2 ) ? RGB(255,214,120) : RGB(150,158,172), RGB(0,0,0) );
		m_pText[ nIdx ]->SetTransparent( true );
	}

	m_pText[ nIdx ]	= new CSAD3DText();
	m_pText[ nIdx ]->CreateD3DText( 40, 14, true );
	m_pText[ nIdx ]->SetTextColor( RGB(230,234,242), RGB(0,0,0) );
	m_pText[ nIdx ]->SetTransparent( true );

	g_pDrawPrim->SetUVWH( &m_PolyQuad, 0.0f, 0.0f, 1.0f, 1.0f );
	g_pDrawPrim->SetRGBA( &m_PolyQuad, 0xFFFFFFFF );
	g_pDrawPrim->SetXYWH( &m_PolyQuad, 0.0f, 0.0f, 1.0f, 1.0f );

	char szStr[ 128 ]	= {0, };
	g_pLayoutMgr->GetString( "ScreenMain", "BtnCancelTxN", szStr, 128 );
	HTEXTURE hNormal	= g_pInterfaceResMgr->GetTexture( szStr );
	szStr[ 0 ]	= 0;
	g_pLayoutMgr->GetString( "ScreenMain", "BtnCancelTxH", szStr, 128 );
	HTEXTURE hSelected	= g_pInterfaceResMgr->GetTexture( szStr );

	m_pBtnOK	= debug_new( CLTGUIButton );
	if( m_pBtnOK->Create( CMD_MEDAL_OK, 0, hNormal, hSelected, LTNULL, this ) )
	{
		LTRect	rc	= g_pLayoutMgr->GetRect( "ScreenMain", "BtnRectCRCancel" );
		m_pBtnOK->SetRect( rc );
		m_pBtnOK->SetScale( g_pInterfaceResMgr->GetXRatio() );
		m_pBtnOK->SetBasePos( LTIntPt( WIN_X + ( WIN_W / 2 ) - 30, WIN_Y + WIN_H - 42 ) );
		AddControl( m_pBtnOK );
	}

	g_pScreenMedal	= this;

	return CScreenBase::Build();
}

void CScreenMedal::Term()
{
	for( int i = 0; i < MEDAL_TEXT_ROWS; i++ )	SAFE_DELETE( m_pText[ i ] );
}

void CScreenMedal::OnFocus( LTBOOL bFocus )
{
	CScreenBase::OnFocus( bFocus );
}

void CScreenMedal::Escape()
{
	g_pInterfaceMgr->SwitchToScreen( SCREEN_ID_CLAN );
}

uint32 CScreenMedal::OnCommand( uint32 dwCommand, uint32 dwParam1, uint32 dwParam2 )
{
	switch( dwCommand )
	{
	case CMD_MEDAL_OK :
		g_pInterfaceMgr->SwitchToScreen( SCREEN_ID_CLAN );
		break;

	case CMD_MEDAL_TAB_INFO :
	case CMD_MEDAL_TAB_EQUIP :
		break;

	case CMD_MEDAL_TAB_MEDAL :
		m_nTab	= 2;
		break;
	}

	return 1;
}

// one quad of a loaded texture; source and destination are in pixels
void CScreenMedal::DrawTex( int nTex, int sx, int sy, int sw, int sh,
							int dx, int dy, int dw, int dh, uint32 argb )
{
	if( nTex < 0 || nTex >= MT_COUNT )	return;
	if( m_hTex[ nTex ] == LTNULL )		return;
	if( sw < 1 || sh < 1 || dw < 1 || dh < 1 )	return;

	float tw	= (float)( m_nTexW[ nTex ] ? m_nTexW[ nTex ] : 1 );
	float th	= (float)( m_nTexH[ nTex ] ? m_nTexH[ nTex ] : 1 );

	g_pDrawPrim->SetTexture( m_hTex[ nTex ] );
	g_pDrawPrim->SetRGBA( &m_PolyQuad, argb );
	g_pDrawPrim->SetUVWH( &m_PolyQuad, (float)sx / tw, (float)sy / th, (float)sw / tw, (float)sh / th );
	g_pDrawPrim->SetXYWH( &m_PolyQuad, (float)dx, (float)dy, (float)dw, (float)dh );
	g_pDrawPrim->DrawPrim( &m_PolyQuad );
}

void CScreenMedal::DrawFill( int x, int y, int w, int h, uint32 argb )
{
	DrawTex( MT_WHITE, 0, 0, 8, 8, x, y, w, h, argb );
}

// the descframe panel, nine-sliced so the border keeps its thickness
void CScreenMedal::DrawPanel( int x, int y, int w, int h, uint32 argb )
{
	int l	= DF_INSET_L;
	int t	= DF_INSET_T;
	int r	= DF_INSET_R;
	int b	= DF_INSET_B;
	int W	= DF_ART_W;
	int H	= DF_ART_H;

	// corners
	DrawTex( MT_DESCFRAME, 0, 0, l, t, x, y, l, t, argb );
	DrawTex( MT_DESCFRAME, W - r, 0, r, t, x + w - r, y, r, t, argb );
	DrawTex( MT_DESCFRAME, 0, H - b, l, b, x, y + h - b, l, b, argb );
	DrawTex( MT_DESCFRAME, W - r, H - b, r, b, x + w - r, y + h - b, r, b, argb );

	// edges
	DrawTex( MT_DESCFRAME, l, 0, W - l - r, t, x + l, y, w - l - r, t, argb );
	DrawTex( MT_DESCFRAME, l, H - b, W - l - r, b, x + l, y + h - b, w - l - r, b, argb );
	DrawTex( MT_DESCFRAME, 0, t, l, H - t - b, x, y + t, l, h - t - b, argb );
	DrawTex( MT_DESCFRAME, W - r, t, r, H - t - b, x + w - r, y + t, r, h - t - b, argb );

	// centre
	DrawTex( MT_DESCFRAME, l, t, W - l - r, H - t - b, x + l, y + t, w - l - r, h - t - b, argb );
}

LTBOOL CScreenMedal::Render( HSURFACE hDestSurf )
{
	// window: the panel art for the body, the player info art for the title bar
	DrawPanel( WIN_X, WIN_Y, WIN_W, WIN_H, 0xFFFFFFFF );
	DrawTex( MT_USERINFO, 0, 0, 392, WIN_TITLE_H, WIN_X, WIN_Y, WIN_W, WIN_TITLE_H, 0xFFFFFFFF );

	m_pText[ 0 ]->SetPosition( WIN_X + 12, WIN_Y + 8 );
	m_pText[ 0 ]->DrawD3DText( "PLAYER INFO", 11, DT_LEFT, D3D_TEXT_NORMAL, false );

	// tabs
	for( int t = 0; t < 3; t++ )
	{
		int nState	= ( t == m_nTab ) ? 0 : 1;
		DrawTex( MT_TAB + nState, 0, 0, 120, 26,
				 TAB_X0 + t * TAB_STEP, TAB_Y, 120, 26, 0xFFFFFFFF );

		m_pText[ 55 + t ]->SetPosition( TAB_X0 + t * TAB_STEP + 12, TAB_Y + 8 );
		m_pText[ 55 + t ]->DrawD3DText( s_szTabLabel[ t ], strlen( s_szTabLabel[ t ] ), DT_LEFT, D3D_TEXT_NORMAL, false );
	}

	// panels
	DrawPanel( LEFT_X, LEFT_Y, LEFT_W, LEFT_H, 0xFFB4C0C8 );
	DrawPanel( MID1_X, MID1_Y, MID1_W, MID1_H, 0xFFB4C0C8 );
	DrawPanel( MID2_X, MID2_Y, MID2_W, MID2_H, 0xFFB4C0C8 );
	DrawPanel( RIGHT_X, RIGHT_Y, RIGHT_W, RIGHT_H, 0xFFB4C0C8 );

	// category tree
	for( int i = 0; i < MEDAL_TREE_ROWS; i++ )
	{
		m_pText[ 1 + i ]->SetPosition( LEFT_X + 10, LEFT_Y + 10 + i * 16 );
		m_pText[ 1 + i ]->DrawD3DText( s_szTree[ i ], strlen( s_szTree[ i ] ), DT_LEFT, D3D_TEXT_NORMAL, false );
	}

	// progress list
	for( int i = 0; i < MEDAL_PROGRESS_ROWS; i++ )
	{
		int ry	= MID1_Y + 10 + i * 17;
		int nPct	= s_nProgressPct[ i ];

		m_pText[ 23 + i ]->SetPosition( MID1_X + 10, ry );
		m_pText[ 23 + i ]->DrawD3DText( s_szProgressName[ i ], strlen( s_szProgressName[ i ] ), DT_LEFT, D3D_TEXT_NORMAL, false );

		char szPct[ 16 ]	= {0, };
		_snprintf( szPct, sizeof( szPct ) - 1, "%d%%", nPct );
		m_pText[ 33 + i ]->SetPosition( MID1_X + MID1_W - 34, ry );
		m_pText[ 33 + i ]->DrawD3DText( szPct, strlen( szPct ), DT_LEFT, D3D_TEXT_NORMAL, false );

		int nBarW	= MID1_W - 60;
		DrawTex( MT_BARN, 0, 20, 512, 24, MID1_X + 10, ry + 11, nBarW, 6, 0xFF55606A );
		if( nPct > 0 )
		{
			int nFill	= ( nBarW * nPct ) / 100;
			if( nFill < 2 )	nFill	= 2;
			DrawTex( MT_BARH, 0, 20, 512 * nPct / 100, 24, MID1_X + 10, ry + 11, nFill, 6, 0xFF78D778 );
		}
	}

	// medal grid: 4 groups x 7 ranks
	int gx	= MID2_X + 66;
	int gy	= MID2_Y + 12;
	int nCellW	= 34;
	int nCellH	= 34;
	int nGapX	= 4;
	int nGapY	= 8;

	for( int g = 0; g < MEDAL_GRID_ROWS; g++ )
	{
		int cy	= gy + g * ( nCellH + nGapY );

		m_pText[ 43 + g ]->SetPosition( MID2_X + 8, cy + 12 );
		m_pText[ 43 + g ]->DrawD3DText( s_szGridName[ g ], strlen( s_szGridName[ g ] ), DT_LEFT, D3D_TEXT_NORMAL, false );

		for( int c = 0; c < MEDAL_GRID_COLS; c++ )
		{
			int cx		= gx + c * ( nCellW + nGapX );
			bool bOpen	= ( c < s_nGridUnlocked[ g ] );

			DrawTex( MT_MEDAL + ( ( g * MEDAL_GRID_COLS ) + c ) * 2 + 1,
					 0, 0, 64, 64, cx, cy, nCellW, nCellH,
					 bOpen ? 0xFFFFFFFF : 0xFF9AA0A6 );
		}

		// marker under the next medal to earn
		if( s_nGridUnlocked[ g ] > 0 )
		{
			int mx	= gx + ( s_nGridUnlocked[ g ] - 1 ) * ( nCellW + nGapX ) + nCellW + 1;
			DrawFill( mx, cy - 2, 2, nCellH + 4, 0xFF6ED26E );
		}
	}

	// the four badge frames
	for( int b = 0; b < MEDAL_BADGE_ROWS; b++ )
	{
		int by	= RIGHT_Y + 12 + b * 76;

		DrawTex( MT_SMALL + b, 0, 0, 46, 46, RIGHT_X + 10, by, 46, 46, 0xFFFFFFFF );

		m_pText[ 47 + b ]->SetPosition( RIGHT_X + 66, by + 12 );
		m_pText[ 47 + b ]->DrawD3DText( s_szBadgeName[ b ], strlen( s_szBadgeName[ b ] ), DT_LEFT, D3D_TEXT_NORMAL, false );

		m_pText[ 51 + b ]->SetPosition( RIGHT_X + 66, by + 28 );
		m_pText[ 51 + b ]->DrawD3DText( "locked", 6, DT_LEFT, D3D_TEXT_NORMAL, false );
	}

	// the OK label sits on the button
	m_pText[ 58 ]->SetPosition( WIN_X + ( WIN_W / 2 ) - 10, WIN_Y + WIN_H - 36 );
	m_pText[ 58 ]->DrawD3DText( "OK", 2, DT_LEFT, D3D_TEXT_NORMAL, false );

	return CScreenBase::Render( hDestSurf );
}
