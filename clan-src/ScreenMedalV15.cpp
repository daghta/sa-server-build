#include "stdafx.h"

#include "ScreenMedal.h"
#include "ScreenMgr.h"
#include "InterfaceMgr.h"
#include "LayoutMgr.h"
#include "GameClientShell.h"

// ---------------------------------------------------------------------------
// Player info / medal screen, v15.
//
// The layout is the approved 790 x 593 drawing.  Every number below is in that
// space and SX()/SY() map it onto the client's 800 x 600 surface, so the screen
// fills the client the same way the drawing fills its canvas.
//
// Everything that repeats is data driven: the category tree (s_tree), the four
// boxes on the right (s_right), the seven grade columns (s_gradeX / s_reward).
// Adding a row is a table edit, not a drawing change.
//
// The mission and medal systems do not exist on the server yet, so every string
// here is placeholder text and every number is a sample value.
// ---------------------------------------------------------------------------

#define MEDAL_TEX_DIR	"SA_INTERFACE\\Menu\\Textures\\Medal\\"

#define REF_W			790.0f
#define REF_H			593.0f
#define CLI_W			800.0f
#define CLI_H			600.0f

static int SX( int v ) { return (int)( (float)v * CLI_W / REF_W + 0.5f ); }
static int SY( int v ) { return (int)( (float)v * CLI_H / REF_H + 0.5f ); }

// ---- measured geometry, reference space -----------------------------------
#define R_STRIP_H		14			// very thin strip on top
#define R_PLAYER_Y0		14
#define R_PLAYER_Y1		50			// player bar
#define R_TAB_Y0		50
#define R_TAB_Y1		88			// tab row
#define R_CONTENT_Y0	88			// content starts under the tabs
#define R_CONTENT_Y1	546
#define R_BOT_Y0		546

#define R_TREE_X		6
#define R_TREE_W		163
#define R_MID_X			192
#define R_MID_W			510
#define R_RPAN_X		703			// right panel outer frame
#define R_RPAN_W		86
#define R_BOX_X			709			// the four medal boxes
#define R_BOX_W			72
#define R_BOX_H			102			// 20 strip + 70 medal + 4 indicators
#define R_BOX_STRIP_H	20
#define R_BOX_MEDAL_Y	28			// medal top inside the box
#define R_BOX_MEDAL_W	70
#define R_BOX_MEDAL_H	70

#define R_ROW_TOP		91			// first tree row
#define R_ROW_STEP_T	267			// 26.7 px, kept in tenths

#define R_GB_X			219			// grade box
#define R_GB_Y			349
#define R_GB_W			478
#define R_GB_H			188
#define R_GB_NUM_Y		362
#define R_GB_RULE_Y		381
#define R_GB_SHIELD_Y	398
#define R_GB_REWARD_Y	452
#define R_GB_VALUE_Y	476
#define R_GB_EXP_Y		502

#define R_TAB_X0		8
#define R_TAB_STEP		102
#define R_TAB_W			100

// ---- colours (0xAARRGGBB for quads, RGB() for text) -----------------------
#define CL_STRIP_TOP	0xFF42414C
#define CL_STRIP_BOT	0xFF3A3B40
#define CL_DOT			0xFFCE7822
#define CL_TABROW		0xFF253340
#define CL_TREE_BG		0xFF0A1318
#define CL_PANEL_BG		0xFF1B2326
#define CL_SEP			0xFF0B1218
#define CL_RIGHT_BG		0xFF182022
#define CL_GRADE_BG		0xFF17181C
#define CL_BOX_BLACK	0xFF020304
#define CL_BOX_LIGHT	0xFF565E60
#define CL_GOLD			0xFFFFC428
#define CL_GOLD_DIM		0xFF343A3C
#define CL_ROW_OPEN		0xFF2A3438
#define CL_ROW_SEL		0xFF162228
#define CL_ROW_LINE		0xFF121C22
#define CL_WHITE		0xFFFFFFFF
#define CL_DESC			0xFFFDF6B3
#define CL_NUMBERS		0xFFFFFFA9
#define CL_REWARD		0xFFFFA800
#define CL_EXP			0xFFFFE5CE
#define CL_TABTXT		0xFFFFE28C
#define CL_TABDIM		0xFFA8B2BE
#define CL_RED			0xFFE4342C
#define CL_GREEN		0xFF266E34
#define CL_ORANGE		0xFFD6781E
#define CL_BOTTOM		0xFF2E3434

// texture slots
enum
{
	MT_DESCFRAME = 0,
	MT_WHITE,
	MT_TABON,
	MT_TABOFF,
	MT_TABOVER,
	MT_SHIELD,					// 7 grades x 2 states (STEPn_0 / STEPn_2)
	MT_MEDAL = MT_SHIELD + 14,	// 4 lit medals (SMALLMEDALg_7_1)
	MT_MEDAL_OFF = MT_MEDAL + 4,	// the same four, locked (SMALLMEDALg_7_0)
	MT_COUNT = MT_MEDAL_OFF + 4
};

// text slots; one object per width/format, reused for every row of its kind
enum
{
	TXT_SERVER = 0,
	TXT_PLAYER,
	TXT_EXIT,
	TXT_MENU,
	TXT_TAB,
	TXT_TITLE,
	TXT_DESC,
	TXT_TREE,
	TXT_NUM,
	TXT_RTITLE,
	TXT_RWARD,
	TXT_EXPV,
	TXT_SMALL,
	TXT_OK,
	TXT_COUNT
};

CScreenMedal*	g_pScreenMedal = LTNULL;

// ---------------------------------------------------------------------------
// Medal definitions
//
// The screen draws from a definition per medal, not from numbers written into
// this file.  The definitions come from MEDALS.TXT next to the client, in the
// same loose-text style the game already uses for its own data files.  If the
// file is missing the built-in defaults below are used, so the screen still
// draws.
//
// The client only displays.  Whether a medal is earned is decided on the
// server; nProgress is the number that arrives from it and is 0 until the
// server sends one.
// ---------------------------------------------------------------------------
#define MEDAL_GRADES	7

struct MEDAL_DEF
{
	char	szId[ 24 ];
	char	szName[ 24 ];
	char	szCategory[ 24 ];
	char	szCondition[ 200 ];
	int		nTarget[ MEDAL_GRADES ];
	int		nReward[ MEDAL_GRADES ];
	int		nProgress;
};

static MEDAL_DEF	s_medal[ MEDAL_RIGHT_BOXES ];
static int			s_nSelected	= 0;		// which medal the grade box shows

static void MedalDefaults()
{
	static const int	tn[ MEDAL_GRADES ]		= { 1, 2, 4, 6, 12, 20, 40 };
	static const int	rn[ MEDAL_GRADES ]		= { 1500, 2000, 3000, 5000, 10000, 15000, 20000 };
	static const char*	nm[ MEDAL_RIGHT_BOXES ]	= { "Battlefield", "Military", "War", "Operation" };
	static const char*	id[ MEDAL_RIGHT_BOXES ]	= { "battlefield", "military", "war", "operation" };

	for( int i = 0; i < MEDAL_RIGHT_BOXES; i++ )
	{
		_snprintf( s_medal[ i ].szId, sizeof( s_medal[ i ].szId ) - 1, "%s", id[ i ] );
		_snprintf( s_medal[ i ].szName, sizeof( s_medal[ i ].szName ) - 1, "%s", nm[ i ] );
		_snprintf( s_medal[ i ].szCategory, sizeof( s_medal[ i ].szCategory ) - 1, "%s", nm[ i ] );
		_snprintf( s_medal[ i ].szCondition, sizeof( s_medal[ i ].szCondition ) - 1, "- No condition set." );

		for( int g = 0; g < MEDAL_GRADES; g++ )
		{
			s_medal[ i ].nTarget[ g ]	= tn[ g ];
			s_medal[ i ].nReward[ g ]	= rn[ g ];
		}

		s_medal[ i ].nProgress	= 0;
	}
}

static char* MedalTrim( char* p )
{
	while( *p == ' ' || *p == '\t' )	p++;

	int n = (int)strlen( p );
	while( n > 0 && ( p[ n - 1 ] == ' ' || p[ n - 1 ] == '\t' || p[ n - 1 ] == '\r' || p[ n - 1 ] == '\n' ) )
	{
		p[ --n ] = '\0';
	}

	return p;
}

// "1,2,4,6,12,20,40" -> int[7]
static void MedalParseInts( char* szVal, int* pOut, int nCount )
{
	char* p	= szVal;

	for( int i = 0; i < nCount && p && *p; i++ )
	{
		pOut[ i ]	= atoi( p );

		char* c		= strchr( p, ',' );
		p			= c ? c + 1 : LTNULL;
	}
}

static bool MedalLoadFile( const char* szPath )
{
	FILE* fp	= fopen( szPath, "rt" );
	if( !fp )	return false;

	char	szLine[ 256 ]	= {0, };
	int		n				= -1;
	bool	bAny			= false;

	while( fgets( szLine, sizeof( szLine ) - 1, fp ) )
	{
		char* p	= MedalTrim( szLine );
		if( *p == '\0' || *p == ';' || *p == '#' )	continue;

		if( *p == '[' )
		{
			n++;
			if( n >= MEDAL_RIGHT_BOXES )	break;

			bAny	= true;
			continue;
		}

		if( n < 0 )		continue;

		char* eq	= strchr( p, '=' );
		if( !eq )		continue;

		*eq		= '\0';

		char* k	= MedalTrim( p );
		char* v	= MedalTrim( eq + 1 );

		if( !_stricmp( k, "id" ) )				_snprintf( s_medal[ n ].szId, sizeof( s_medal[ n ].szId ) - 1, "%s", v );
		else if( !_stricmp( k, "name" ) )		_snprintf( s_medal[ n ].szName, sizeof( s_medal[ n ].szName ) - 1, "%s", v );
		else if( !_stricmp( k, "category" ) )	_snprintf( s_medal[ n ].szCategory, sizeof( s_medal[ n ].szCategory ) - 1, "%s", v );
		else if( !_stricmp( k, "condition" ) )	_snprintf( s_medal[ n ].szCondition, sizeof( s_medal[ n ].szCondition ) - 1, "%s", v );
		else if( !_stricmp( k, "targets" ) )	MedalParseInts( v, s_medal[ n ].nTarget, MEDAL_GRADES );
		else if( !_stricmp( k, "rewards" ) )	MedalParseInts( v, s_medal[ n ].nReward, MEDAL_GRADES );
		else if( !_stricmp( k, "progress" ) )	s_medal[ n ].nProgress = atoi( v );
	}

	fclose( fp );

	return bAny;
}

// how many grades of this medal are done, from the progress the server sent
static int MedalDoneGrades( int nMedal )
{
	int n = 0;

	for( int g = 0; g < MEDAL_GRADES; g++ )
	{
		if( s_medal[ nMedal ].nProgress >= s_medal[ nMedal ].nTarget[ g ] )	n++;
	}

	return n;
}


// ---- data tables ----------------------------------------------------------
struct TREE_ROW
{
	const char*	szLabel;
	int			nLevel;			// 0 = top level, 1 = child
	bool		bExpander;
	bool		bOpen;
	bool		bPremium;		// drawn red
	bool		bSelected;
};

static const TREE_ROW s_tree[ MEDAL_TREE_ROWS ] =
{
	{ "Premium Merit",		0, false, false, true,  false },
	{ "Amazing Merit I",	0, true,  false, false, false },
	{ "Amazing Merit II",	0, true,  false, false, false },
	{ "Amazing Merit III",	0, true,  false, false, false },
	{ "Promotion Merit",	0, true,  false, false, false },
	{ "Extended Merit I",	0, true,  true,  false, false },
	{ "Save",				1, false, false, false, false },
	{ "Special",			1, false, false, false, false },
	{ "Suicide Success",	1, false, false, false, false },
	{ "MVP",				1, false, false, false, true  },
	{ "Daily Quest Clear",	1, false, false, false, false },
	{ "Weekly Quest Clear",	1, false, false, false, false },
	{ "Extended Merit II",	0, true,  false, false, false },
	{ "Extended Merit III",	0, true,  false, false, false },
	{ "Extended Merit IV",	0, true,  false, false, false },
	{ "Extended Merit V",	0, true,  false, false, false },
	{ "Extended Merit VI",	0, true,  false, false, false },
};


static const char* s_tabLabel[ MEDAL_TAB_COUNT ] =
{
	"Record", "Merit", "Reward", "Ranking", "Help",
};


static const int s_gradeX[ MEDAL_GRADE_COLS ]	= { 247, 315, 383, 453, 523, 593, 663 };

// box tops; a 100 px pitch, respacing is a table edit
static const int s_boxY[ MEDAL_RIGHT_BOXES ]	= { 90, 195, 300, 405 };

CScreenMedal::CScreenMedal()
{
	m_pBtnOK	= LTNULL;
	m_nTab		= 1;				// the medal tab is the second one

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
	LoadTexture( MT_WHITE,		"WHITE" );
	LoadTexture( MT_TABON,		"TABON" );
	LoadTexture( MT_TABOFF,		"TABOFF" );
	LoadTexture( MT_TABOVER,	"TABOVER" );

	for( int g = 0; g < MEDAL_GRADE_COLS; g++ )
	{
		_snprintf( szName, sizeof( szName ) - 1, "STEP%d_0", g + 1 );
		LoadTexture( MT_SHIELD + g * 2, szName );

		_snprintf( szName, sizeof( szName ) - 1, "STEP%d_2", g + 1 );
		LoadTexture( MT_SHIELD + g * 2 + 1, szName );
	}

	for( int b = 0; b < MEDAL_RIGHT_BOXES; b++ )
	{
		_snprintf( szName, sizeof( szName ) - 1, "SMALLMEDAL%d_7_1", b );
		LoadTexture( MT_MEDAL + b, szName );

		_snprintf( szName, sizeof( szName ) - 1, "SMALLMEDAL%d_7_0", b );
		LoadTexture( MT_MEDAL_OFF + b, szName );
	}

	// definitions first, then the loose file overrides them if it is there
	MedalDefaults();
	MedalLoadFile( "MEDALS.TXT" );

	// text objects: width and font height are fixed at creation, the position
	// and the colour are set on every draw
	m_pText[ TXT_SERVER ]	= new CSAD3DText();
	m_pText[ TXT_SERVER ]->CreateD3DTextWithFontSize( SX( 120 ), 16, 12, true );
	m_pText[ TXT_SERVER ]->SetTransparent( true );

	m_pText[ TXT_PLAYER ]	= new CSAD3DText();
	m_pText[ TXT_PLAYER ]->CreateD3DTextWithFontSize( SX( 150 ), 18, 14, true );
	m_pText[ TXT_PLAYER ]->SetTransparent( true );

	m_pText[ TXT_EXIT ]		= new CSAD3DText();
	m_pText[ TXT_EXIT ]->CreateD3DTextWithFontSize( SX( 56 ), 20, 16, true );
	m_pText[ TXT_EXIT ]->SetTransparent( true );

	m_pText[ TXT_MENU ]		= new CSAD3DText();
	m_pText[ TXT_MENU ]->CreateD3DTextWithFontSize( SX( 120 ), 16, 12, true );
	m_pText[ TXT_MENU ]->SetTransparent( true );

	m_pText[ TXT_TAB ]		= new CSAD3DText();
	m_pText[ TXT_TAB ]->CreateD3DTextWithFontSize( SX( R_TAB_W ), 16, 12, true );
	m_pText[ TXT_TAB ]->SetTransparent( true );

	m_pText[ TXT_TITLE ]	= new CSAD3DText();
	m_pText[ TXT_TITLE ]->CreateD3DTextWithFontSize( SX( 120 ), 20, 16, true );
	m_pText[ TXT_TITLE ]->SetTransparent( true );

	m_pText[ TXT_DESC ]		= new CSAD3DText();
	m_pText[ TXT_DESC ]->CreateD3DTextWithFontSize( SX( 470 ), 16, 12, false );
	m_pText[ TXT_DESC ]->SetTransparent( true );

	m_pText[ TXT_TREE ]		= new CSAD3DText();
	m_pText[ TXT_TREE ]->CreateD3DTextWithFontSize( SX( 140 ), 16, 12, false );
	m_pText[ TXT_TREE ]->SetTransparent( true );

	m_pText[ TXT_NUM ]		= new CSAD3DText();
	m_pText[ TXT_NUM ]->CreateD3DTextWithFontSize( SX( 44 ), 16, 12, true );
	m_pText[ TXT_NUM ]->SetTransparent( true );

	m_pText[ TXT_RTITLE ]	= new CSAD3DText();
	m_pText[ TXT_RTITLE ]->CreateD3DTextWithFontSize( SX( 68 ), 16, 12, false );
	m_pText[ TXT_RTITLE ]->SetTransparent( true );

	m_pText[ TXT_RWARD ]	= new CSAD3DText();
	m_pText[ TXT_RWARD ]->CreateD3DTextWithFontSize( SX( 64 ), 16, 12, true );
	m_pText[ TXT_RWARD ]->SetTransparent( true );

	m_pText[ TXT_EXPV ]		= new CSAD3DText();
	m_pText[ TXT_EXPV ]->CreateD3DTextWithFontSize( SX( 64 ), 16, 12, false );
	m_pText[ TXT_EXPV ]->SetTransparent( true );

	m_pText[ TXT_SMALL ]	= new CSAD3DText();
	m_pText[ TXT_SMALL ]->CreateD3DTextWithFontSize( SX( 80 ), 16, 12, false );
	m_pText[ TXT_SMALL ]->SetTransparent( true );

	m_pText[ TXT_OK ]		= new CSAD3DText();
	m_pText[ TXT_OK ]->CreateD3DTextWithFontSize( SX( 60 ), 18, 12, true );
	m_pText[ TXT_OK ]->SetTransparent( true );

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
		m_pBtnOK->SetBasePos( LTIntPt( SX( 395 ) - 30, SY( 554 ) ) );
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
		m_nTab	= 1;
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

// text: position and colour change on every call, the object holds the format
void CScreenMedal::PutText( int nText, int x, int y, const char * sz, unsigned int uFormat, uint32 argb )
{
	if( nText < 0 || nText >= MEDAL_TEXT_ROWS )	return;
	if( m_pText[ nText ] == LTNULL || sz == LTNULL )	return;

	COLORREF rgb	= RGB( ( argb >> 16 ) & 0xFF, ( argb >> 8 ) & 0xFF, argb & 0xFF );
	m_pText[ nText ]->SetTextColor( rgb, RGB( 0, 0, 0 ) );
	m_pText[ nText ]->SetPosition( x, y );
	m_pText[ nText ]->DrawD3DText( sz, strlen( sz ), uFormat, D3D_TEXT_NORMAL, false );
}

// the descframe panel, nine-sliced so the border keeps its thickness
void CScreenMedal::DrawPanel( int x, int y, int w, int h, uint32 argb )
{
	const int l	= 6;
	const int t	= 10;
	const int r	= 6;
	const int b	= 6;
	const int W	= 512;
	const int H	= 457;

	DrawTex( MT_DESCFRAME, 0, 0, l, t, x, y, l, t, argb );
	DrawTex( MT_DESCFRAME, W - r, 0, r, t, x + w - r, y, r, t, argb );
	DrawTex( MT_DESCFRAME, 0, H - b, l, b, x, y + h - b, l, b, argb );
	DrawTex( MT_DESCFRAME, W - r, H - b, r, b, x + w - r, y + h - b, r, b, argb );

	DrawTex( MT_DESCFRAME, l, 0, W - l - r, t, x + l, y, w - l - r, t, argb );
	DrawTex( MT_DESCFRAME, l, H - b, W - l - r, b, x + l, y + h - b, w - l - r, b, argb );
	DrawTex( MT_DESCFRAME, 0, t, l, H - t - b, x, y + t, l, h - t - b, argb );
	DrawTex( MT_DESCFRAME, W - r, t, r, H - t - b, x + w - r, y + t, r, h - t - b, argb );

	DrawTex( MT_DESCFRAME, l, t, W - l - r, H - t - b, x + l, y + t, w - l - r, h - t - b, argb );
}

// ---------------------------------------------------------------------------
// header: thin strip, player bar, five beveled tabs
// ---------------------------------------------------------------------------
void CScreenMedal::DrawHeader()
{
	// a) strip 0..14, gradient, orange dotted rule at y 11
	for( int y = 0; y < R_STRIP_H; y++ )
	{
		float f	= (float)y / (float)( R_STRIP_H - 1 );
		int r	= (int)( 66 - 8 * f );
		int g	= (int)( 65 - 6 * f );
		int b	= (int)( 76 - 12 * f );
		DrawFill( 0, SY( y ), SX( 790 ), SY( 1 ) + 1, 0xFF000000 | ( r << 16 ) | ( g << 8 ) | b );
	}

	for( int x = 0; x < 790; x += 8 )
	{
		DrawFill( SX( x ), SY( 11 ), SX( 4 ), 1, CL_DOT );
	}

	// b) player bar 14..50, dark at the top then a lit middle
	static const int kKey[ 7 ][ 4 ] =
	{
		{ 14,  10, 14, 14 },
		{ 20,  45, 56, 62 },
		{ 26,  50, 63, 70 },
		{ 32,  54, 69, 76 },
		{ 40,  64, 78, 79 },
		{ 46,  50, 65, 70 },
		{ 49,  47, 61, 64 },
	};

	for( int y = R_PLAYER_Y0; y <= R_PLAYER_Y1 - 1; y++ )
	{
		int a = 0;
		int b = 6;
		for( int k = 0; k < 6; k++ )
		{
			if( y >= kKey[ k ][ 0 ] && y <= kKey[ k + 1 ][ 0 ] )	{ a = k; b = k + 1; break; }
		}

		float f	= ( kKey[ b ][ 0 ] == kKey[ a ][ 0 ] ) ? 0.0f
				  : (float)( y - kKey[ a ][ 0 ] ) / (float)( kKey[ b ][ 0 ] - kKey[ a ][ 0 ] );
		int r	= (int)( kKey[ a ][ 1 ] + ( kKey[ b ][ 1 ] - kKey[ a ][ 1 ] ) * f );
		int g	= (int)( kKey[ a ][ 2 ] + ( kKey[ b ][ 2 ] - kKey[ a ][ 2 ] ) * f );
		int bb	= (int)( kKey[ a ][ 3 ] + ( kKey[ b ][ 3 ] - kKey[ a ][ 3 ] ) * f );

		DrawFill( 0, SY( y ), SX( 790 ), SY( 1 ) + 1, 0xFF000000 | ( r << 16 ) | ( g << 8 ) | bb );
	}

	// server box
	DrawFill( SX( 8 ), SY( 18 ), SX( 137 ), SY( 28 ), 0xFF06080A );
	DrawFill( SX( 8 ), SY( 18 ), SX( 137 ), 1, 0xFF3A4242 );
	DrawFill( SX( 8 ), SY( 45 ), SX( 137 ), 1, 0xFF3A4242 );
	DrawFill( SX( 8 ), SY( 18 ), 1, SY( 28 ), 0xFF3A4242 );
	DrawFill( SX( 144 ), SY( 18 ), 1, SY( 28 ), 0xFF3A4242 );
	PutText( TXT_SERVER, SX( 12 ), SY( 26 ), "Sudden Attack 2009", DT_LEFT | DT_SINGLELINE, CL_RED );

	// the little green button with a down arrow
	DrawFill( SX( 124 ), SY( 22 ), SX( 16 ), SY( 20 ), CL_GREEN );
	for( int i = 0; i < 4; i++ )
	{
		DrawFill( SX( 129 + i ), SY( 29 + i ), SX( 6 - i * 2 ), SY( 1 ) + 1, 0xFFEBF5EB );
	}

	// level badge: 18 x 22 shield with a small 1
	DrawFill( SX( 155 ), SY( 22 ), SX( 17 ), SY( 14 ), 0xFF96782E );
	DrawFill( SX( 156 ), SY( 23 ), SX( 15 ), SY( 12 ), 0xFF2C322C );
	for( int i = 0; i < 7; i++ )
	{
		DrawFill( SX( 155 + i ), SY( 36 + i ), SX( 17 - i * 2 ), SY( 1 ) + 1, 0xFF96782E );
	}
	PutText( TXT_SMALL, SX( 160 ), SY( 34 ), "1", DT_LEFT | DT_SINGLELINE, 0xFFFFF0C8 );

	// player name
	PutText( TXT_PLAYER, SX( 178 ), SY( 26 ), "PLAYER", DT_LEFT | DT_SINGLELINE, CL_RED );

	// exit: orange icon + gold text
	DrawFill( SX( 700 ), SY( 24 ), SX( 22 ), SY( 20 ), CL_ORANGE );
	DrawFill( SX( 700 ), SY( 24 ), SX( 22 ), 1, 0xFFFFBE5A );
	DrawFill( SX( 700 ), SY( 43 ), SX( 22 ), 1, 0xFFFFBE5A );
	DrawFill( SX( 706 ), SY( 30 ), SX( 8 ), SY( 12 ), 0xFFFAF0E1 );
	DrawFill( SX( 714 ), SY( 34 ), SX( 4 ), SY( 4 ), 0xFFFAF0E1 );
	PutText( TXT_EXIT, SX( 780 - 56 ), SY( 26 ), "EXIT", DT_RIGHT | DT_SINGLELINE, 0xFFFFD046 );

	// c) tab row 50..88
	DrawFill( 0, SY( R_TAB_Y0 ), SX( 790 ), SY( R_TAB_Y1 - R_TAB_Y0 ), CL_TABROW );
	DrawFill( 0, SY( R_TAB_Y0 ), SX( 790 ), 1, 0xFF4D5655 );

	for( int t = 0; t < MEDAL_TAB_COUNT; t++ )
	{
		int		x	= R_TAB_X0 + t * R_TAB_STEP;
		bool	bSel	= ( t == m_nTab );
		int		top	= bSel ? 54 : 58;			// the selected tab stands 4 px taller
		int		hiR	= bSel ? 58 : 42;
		int		loR	= bSel ? 70 : 30;
		int		hiG	= bSel ? 74 : 58;
		int		loG	= bSel ? 84 : 42;
		int		hiB	= bSel ? 84 : 70;
		int		loB	= bSel ? 90 : 52;

		// face: dark gradient, lighter on the selected tab
		for( int y = top; y < R_TAB_Y1; y++ )
		{
			float	f	= (float)( y - top ) / (float)( R_TAB_Y1 - 1 - top );
			int		r	= (int)( hiR + ( loR - hiR ) * f );
			int		g	= (int)( hiG + ( loG - hiG ) * f );
			int		b	= (int)( hiB + ( loB - hiB ) * f );
			DrawFill( SX( x ), SY( y ), SX( R_TAB_W ), SY( 1 ) + 1,
					  0xFF000000 | ( r << 16 ) | ( g << 8 ) | b );
		}

		// 1 px light edge on the top and the left, 1 px shadow on the bottom and
		// the right; the selected tab drops its bottom edge so it joins the content
		DrawFill( SX( x ), SY( top ), SX( R_TAB_W ), 1, 0xFF8A9296 );
		DrawFill( SX( x ), SY( top ), 1, SY( R_TAB_Y1 - top ), 0xFF8A9296 );

		if( !bSel )
		{
			DrawFill( SX( x ), SY( R_TAB_Y1 - 1 ), SX( R_TAB_W ), 1, 0xFF0A0E12 );
			DrawFill( SX( x + R_TAB_W - 1 ), SY( top ), 1, SY( R_TAB_Y1 - top ), 0xFF0A0E12 );
		}

		PutText( TXT_TAB, SX( x ), SY( top + 11 ), s_tabLabel[ t ], DT_CENTER | DT_SINGLELINE,
				 bSel ? 0xFFFFFFFF : 0xFFC8D0D4 );
	}

	// blue up arrow + link on the right
	for( int i = 0; i < 7; i++ )
	{
		DrawFill( SX( 649 - i ), SY( 64 + i ), SX( 1 + i * 2 ), SY( 1 ) + 1, 0xFF4A84CC );
	}
	PutText( TXT_MENU, SX( 780 - 120 ), SY( 68 ), "Main Menu", DT_RIGHT | DT_SINGLELINE, CL_TABTXT );
}

// ---------------------------------------------------------------------------
// left category tree
// ---------------------------------------------------------------------------
void CScreenMedal::DrawTree()
{
	DrawFill( SX( R_TREE_X ), SY( R_CONTENT_Y0 ), SX( R_TREE_W ), SY( R_CONTENT_Y1 - R_CONTENT_Y0 ), CL_TREE_BG );
	DrawFill( SX( R_TREE_X + R_TREE_W - 1 ), SY( R_CONTENT_Y0 ), 1, SY( R_CONTENT_Y1 - R_CONTENT_Y0 ), CL_SEP );

	// faint column guides
	for( int gx = 44; gx <= 132; gx += 44 )
	{
		DrawFill( SX( R_TREE_X + gx ), SY( R_CONTENT_Y0 + 2 ), 1, SY( R_CONTENT_Y1 - R_CONTENT_Y0 - 6 ), 0xFF101A20 );
	}

	for( int i = 0; i < MEDAL_TREE_ROWS; i++ )
	{
		const TREE_ROW&	row	= s_tree[ i ];
		int				ry	= R_ROW_TOP + ( i * R_ROW_STEP_T ) / 10;
		int				rh	= R_ROW_STEP_T / 10;

		if( row.bSelected )
		{
			DrawFill( SX( R_TREE_X + 1 ), SY( ry ), SX( R_TREE_W - 8 ), SY( rh - 1 ), CL_ROW_SEL );
		}
		else if( row.bOpen )
		{
			DrawFill( SX( R_TREE_X + 1 ), SY( ry ), SX( R_TREE_W - 8 ), SY( rh - 1 ), CL_ROW_OPEN );
		}

		if( row.bExpander )
		{
			PutText( TXT_SMALL, SX( 11 ), SY( ry + 6 ), row.bOpen ? "-" : "+",
					 DT_LEFT | DT_SINGLELINE, 0xFFFFF0B4 );
		}

		uint32 argb	= row.bPremium ? CL_RED : ( row.bSelected ? 0xFFFFFFEB : 0xFFFEFEA0 );

		PutText( TXT_TREE, SX( row.nLevel ? 41 : 24 ), SY( ry + 6 ), row.szLabel,
				 DT_LEFT | DT_SINGLELINE, argb );

		DrawFill( SX( R_TREE_X + 2 ), SY( ry + rh - 1 ), SX( R_TREE_W - 12 ), 1, CL_ROW_LINE );
	}

	DrawFill( SX( R_TREE_X + R_TREE_W - 7 ), SY( R_CONTENT_Y0 + 4 ), SX( 4 ), SY( 140 ), 0xFF1A242A );
}

// ---------------------------------------------------------------------------
// centre: title, the four bullet lines, the date
// ---------------------------------------------------------------------------
void CScreenMedal::DrawCentre()
{
	DrawFill( SX( R_MID_X ), SY( R_CONTENT_Y0 ), SX( R_MID_W ), SY( R_CONTENT_Y1 - R_CONTENT_Y0 ), CL_PANEL_BG );
	DrawPanel( SX( R_MID_X ), SY( R_CONTENT_Y0 ), SX( R_MID_W ), SY( R_CONTENT_Y1 - R_CONTENT_Y0 ), 0xFFFFFFFF );

	DrawFill( SX( R_MID_X + 4 ), SY( 92 ), SX( R_MID_W - 8 ), SY( 24 ), 0xFF394949 );
	PutText( TXT_TITLE, SX( 205 ), SY( 96 ), "MVP", DT_LEFT | DT_SINGLELINE, CL_WHITE );

	// the condition of the selected medal, as the definition file spells it
	PutText( TXT_DESC, SX( 212 ), SY( 140 ), s_medal[ s_nSelected ].szCondition,
			 DT_LEFT | DT_SINGLELINE, CL_DESC );

	PutText( TXT_SMALL, SX( 690 - 80 ), SY( 325 ), "2014. 1. 24", DT_RIGHT | DT_SINGLELINE, CL_DESC );
}

// ---------------------------------------------------------------------------
// the grade box: seven columns, a shield and two numbers each
// ---------------------------------------------------------------------------
void CScreenMedal::DrawGradeBox()
{
	DrawFill( SX( R_GB_X ), SY( R_GB_Y ), SX( R_GB_W ), SY( R_GB_H ), CL_GRADE_BG );
	DrawFill( SX( R_GB_X ), SY( R_GB_Y ), SX( R_GB_W ), 1, CL_TABROW );
	DrawFill( SX( R_GB_X ), SY( R_GB_Y + R_GB_H - 1 ), SX( R_GB_W ), 1, CL_TABROW );
	DrawFill( SX( R_GB_X ), SY( R_GB_Y ), 1, SY( R_GB_H ), CL_TABROW );
	DrawFill( SX( R_GB_X + R_GB_W - 1 ), SY( R_GB_Y ), 1, SY( R_GB_H ), CL_TABROW );
	DrawFill( SX( R_GB_X + 2 ), SY( R_GB_RULE_Y ), SX( R_GB_W - 4 ), 1, CL_TABROW );

	const MEDAL_DEF&	def	= s_medal[ s_nSelected ];
	int				nDone	= MedalDoneGrades( s_nSelected );

	for( int i = 0; i < MEDAL_GRADE_COLS; i++ )
	{
		int		cx		= s_gradeX[ i ];
		char	szNum[ 16 ]	= {0, };
		char	szVal[ 16 ]	= {0, };

		// the gold shield for a grade that is done, the dark one for the rest
		bool	bDone	= ( def.nProgress >= def.nTarget[ i ] );

		_snprintf( szNum, sizeof( szNum ) - 1, "%d", def.nTarget[ i ] );
		PutText( TXT_NUM, SX( cx - 44 ), SY( R_GB_NUM_Y ), szNum, DT_RIGHT | DT_SINGLELINE, CL_NUMBERS );

		DrawTex( MT_SHIELD + i * 2 + ( bDone ? 0 : 1 ), 0, 0, 64, 64,
				 SX( cx - 26 ), SY( R_GB_SHIELD_Y ), SX( 64 ), SY( 64 ), 0xFFFFFFFF );

		DrawFill( SX( cx - 4 ), SY( 428 ), SX( 8 ), SY( 14 ), CL_SEP );

		PutText( TXT_RWARD, SX( cx - 32 ), SY( R_GB_REWARD_Y ), "REWARD", DT_CENTER | DT_SINGLELINE, CL_REWARD );

		_snprintf( szVal, sizeof( szVal ) - 1, "%d", def.nReward[ i ] );
		PutText( TXT_NUM, SX( cx - 44 ), SY( R_GB_VALUE_Y ), szVal, DT_RIGHT | DT_SINGLELINE, CL_NUMBERS );

		PutText( TXT_EXPV, SX( cx - 32 ), SY( R_GB_EXP_Y ), "EXP", DT_CENTER | DT_SINGLELINE, CL_EXP );
	}

	// the grade the player is working towards
	int nCur	= ( nDone >= MEDAL_GRADE_COLS ) ? MEDAL_GRADE_COLS - 1 : nDone;
	int hx	= s_gradeX[ nCur ] - 27;
	int hy	= R_GB_SHIELD_Y - 2;
	DrawFill( SX( hx ), SY( hy ), SX( 54 ), 1, 0xFFC6A65C );
	DrawFill( SX( hx ), SY( hy + 53 ), SX( 54 ), 1, 0xFFC6A65C );
	DrawFill( SX( hx ), SY( hy ), 1, SY( 54 ), 0xFFC6A65C );
	DrawFill( SX( hx + 53 ), SY( hy ), 1, SY( 54 ), 0xFFC6A65C );
}

// ---------------------------------------------------------------------------
// the four boxes on the right
// ---------------------------------------------------------------------------
void CScreenMedal::DrawRightColumn()
{
	DrawFill( SX( R_RPAN_X ), SY( R_CONTENT_Y0 ), SX( R_RPAN_W ), SY( R_CONTENT_Y1 - R_CONTENT_Y0 ), CL_RIGHT_BG );
	DrawPanel( SX( R_RPAN_X ), SY( R_CONTENT_Y0 ), SX( R_RPAN_W ), SY( R_CONTENT_Y1 - R_CONTENT_Y0 ), 0xFFFFFFFF );

	for( int b = 0; b < MEDAL_RIGHT_BOXES; b++ )
	{
		int by	= s_boxY[ b ];

		DrawFill( SX( R_BOX_X - 1 ), SY( by - 1 ), SX( R_BOX_W + 2 ), SY( R_BOX_H + 2 ), CL_BOX_BLACK );
		DrawFill( SX( R_BOX_X ), SY( by ), SX( R_BOX_W ), SY( R_BOX_H ), CL_BOX_BLACK );
		DrawFill( SX( R_BOX_X ), SY( by ), SX( R_BOX_W ), 1, CL_BOX_LIGHT );
		DrawFill( SX( R_BOX_X ), SY( by ), 1, SY( R_BOX_H ), CL_BOX_LIGHT );
		DrawFill( SX( R_BOX_X ), SY( by + R_BOX_H - 1 ), SX( R_BOX_W ), 1, 0xFF030507 );
		DrawFill( SX( R_BOX_X + R_BOX_W - 1 ), SY( by ), 1, SY( R_BOX_H ), 0xFF030507 );

		DrawFill( SX( R_BOX_X + 1 ), SY( by + 1 ), SX( R_BOX_W - 2 ), SY( R_BOX_STRIP_H ), CL_TABROW );
		DrawFill( SX( R_BOX_X + 1 ), SY( by + R_BOX_STRIP_H + 1 ), SX( R_BOX_W - 2 ), 1, 0xFF080C0E );

		int nDone	= MedalDoneGrades( b );

		PutText( TXT_RTITLE, SX( R_BOX_X ), SY( by + 5 ), s_medal[ b ].szName,
				 DT_CENTER | DT_SINGLELINE, 0xFFFFD65A );

		// the art lives in the top-left 46 x 46 of the texture and the rest is
		// transparent, so the drawing itself is what fills the box
		DrawTex( ( nDone > 0 ) ? ( MT_MEDAL + b ) : ( MT_MEDAL_OFF + b ), 0, 0, 46, 46,
				 SX( R_BOX_X + ( R_BOX_W - R_BOX_MEDAL_W ) / 2 ), SY( by + R_BOX_MEDAL_Y ),
				 SX( R_BOX_MEDAL_W ), SY( R_BOX_MEDAL_H ), 0xFFFFFFFF );

		for( int k = 0; k < 10; k++ )
		{
			DrawFill( SX( R_BOX_X + 9 + k * 6 ), SY( by + R_BOX_H - 4 ), SX( 5 ), SY( 4 ),
					  ( k < nDone ) ? CL_GOLD : CL_GOLD_DIM );
		}
	}
}

void CScreenMedal::DrawBottomBar()
{
	DrawFill( 0, SY( R_BOT_Y0 ), SX( 790 ), SY( 593 - R_BOT_Y0 ), CL_BOTTOM );

	PutText( TXT_OK, SX( 395 - 30 ), SY( 556 ), "OK", DT_CENTER | DT_SINGLELINE, CL_WHITE );
}

LTBOOL CScreenMedal::Render( HSURFACE hDestSurf )
{
	DrawFill( 0, 0, SX( 790 ), SY( 593 ), CL_PANEL_BG );

	DrawHeader();

	DrawTree();
	DrawCentre();
	DrawGradeBox();
	DrawRightColumn();
	DrawBottomBar();

	return CScreenBase::Render( hDestSurf );
}
