#include "stdafx.h"

#include "ScreenClan.h"
#include "ScreenMgr.h"
#include "InterfaceMgr.h"
#include "LayoutMgr.h"
#include "GameClientShell.h"
#include "ClientMultiplayerMgr.h"
#include "../ClientShellShared/HanText.h"

#define CLAN_PANEL_Y		100
#define CLAN_TEXT_X			18
#define CLAN_ROW_H			16

CScreenClan*	g_pScreenClan = LTNULL;

//
// The network layer calls these; they do nothing when the window is closed,
// so a late reply from the server is harmless.
//
void ClanClientOnInfo( const char * i_pTable )
{
	if( g_pScreenClan ) g_pScreenClan->SetInfo( i_pTable );
}

void ClanClientOnMembers( const char * i_pTable )
{
	if( g_pScreenClan ) g_pScreenClan->SetMembers( i_pTable );
}

void ClanClientOnResult( unsigned char i_byResult )
{
	if( g_pScreenClan ) g_pScreenClan->SetResult( i_byResult );
}

void ClanClientOnApplies( const char * i_pTable )
{
	if( g_pScreenClan ) g_pScreenClan->SetApplications( i_pTable );
}

void ClanClientOnChat( const char * i_pNick, const char * i_pText )
{
	if( g_pScreenClan ) g_pScreenClan->AddChatLine( i_pNick, i_pText );
}

void ClanClientOnClanList( const char * i_pTable )
{
	if( g_pScreenClan ) g_pScreenClan->SetClanList( i_pTable );
}

static const char *	s_szRankName[ 5 ] =
{
	"Master", "Vice Master", "Officer", "Active Member", "Member"
};

CScreenClan::CScreenClan()
{
	m_pBtnClose		= LTNULL;
	m_pBtnRefresh	= LTNULL;
	m_pTitle		= LTNULL;
	m_hBack			= LTNULL;
	m_ptPanel.x		= 0;
	m_ptPanel.y		= CLAN_PANEL_Y;
	m_bHaveClan		= false;
	m_szClanName[ 0 ]	= '\0';
	m_szLeader[ 0 ]		= '\0';
	m_szNotice[ 0 ]		= '\0';
	m_nMaxMember	= 0;
	m_nMyRank		= 0;
	m_nMemberCount	= 0;
	m_nApplyCount	= 0;
	m_nApplySel		= 0;
	m_pBtnPrev		= LTNULL;
	m_pBtnNext		= LTNULL;
	m_pBtnApprove	= LTNULL;
	m_pBtnReject	= LTNULL;
	m_pBtnChat		= LTNULL;
	m_pBtnNotice	= LTNULL;
	m_pEditChat		= LTNULL;
	m_pEditNotice	= LTNULL;
	m_pEditName		= LTNULL;
	m_pBtnCreate	= LTNULL;
	m_pBtnSearch	= LTNULL;
	m_pBtnApply		= LTNULL;
	m_pBtnListPrev	= LTNULL;
	m_pBtnListNext	= LTNULL;
	m_nListCount	= 0;
	m_nListSel		= 0;
	m_bEditing		= false;
	for( int x = 0; x < CLAN_MAX_LIST_ROWS; x++ )
	{
		m_pList[ x ]			= LTNULL;
		m_szListName[ x ][ 0 ]	= '\0';
		m_nListNo[ x ]			= 0;
		m_nListMembers[ x ]		= 0;
		m_nListMax[ x ]			= 0;
	}
	m_nChatCount	= 0;
	for( int a = 0; a < CLAN_MAX_APPLY_ROWS; a++ ) m_szApplyUserNo[ a ][ 0 ] = '\0';
	for( int y = 0; y < CLAN_MAX_CHAT_ROWS; y++ )	m_szChat[ y ][ 0 ]	= '\0';
	for( int z = 0; z < CLAN_MAX_CHAT_ROWS; z++ )	m_pChat[ z ]		= LTNULL;

	for( int i = 0; i < CLAN_INFO_LINES; i++ )	m_pInfo[ i ]	= LTNULL;
	for( int k = 0; k < CLAN_MAX_APPLY_ROWS; k++ )	m_pApply[ k ]	= LTNULL;
	for( int j = 0; j < CLAN_MAX_MEMBER_ROWS; j++ )	m_pMember[ j ]	= LTNULL;
}

CScreenClan::~CScreenClan()
{
	Term();
}

LTBOOL CScreenClan::Build()
{
	//
	// No layout entry of its own: the panel is the shared dialog background
	// and everything is placed here.
	//
	m_hBack		= g_pInterfaceResMgr->GetTexture( "SA_INTERFACE\\Menu\\Textures\\DlgMain\\TxBack.dtx" );

	uint32	nTexW	= 0;
	uint32	nTexH	= 0;
	g_pTexInterface->GetTextureDims( m_hBack, nTexW, nTexH );

	m_ptPanel.x	= (int)( ( (float)USABLE_WIDTH_I - (float)nTexW ) * 0.5f );
	m_ptPanel.y	= CLAN_PANEL_Y;

	g_pDrawPrim->SetUVWH( &m_Poly, 0.0f, 0.0f, 1.0f, 1.0f );
	g_pDrawPrim->SetRGBA( &m_Poly, 0xFFFFFFFF );
	g_pDrawPrim->SetXYWH( &m_Poly, (float)m_ptPanel.x, (float)m_ptPanel.y, (float)nTexW, (float)nTexH );

	m_pTitle	= new CSAD3DText();
	m_pTitle->CreateD3DText( 256, 20, true );
	m_pTitle->SetPosition( m_ptPanel.x + CLAN_TEXT_X, m_ptPanel.y + 12 );
	m_pTitle->SetTextColor( RGB(255,255,255), RGB(0,0,0) );
	m_pTitle->SetTransparent( true );

	for( int i = 0; i < CLAN_INFO_LINES; i++ )
	{
		m_pInfo[ i ]	= new CSAD3DText();
		m_pInfo[ i ]->CreateD3DText( 300, CLAN_ROW_H, false );
		m_pInfo[ i ]->SetPosition( m_ptPanel.x + CLAN_TEXT_X, m_ptPanel.y + 36 + ( CLAN_ROW_H * i ) );
		m_pInfo[ i ]->SetTextColor( RGB(220,220,220), RGB(0,0,0) );
		m_pInfo[ i ]->SetTransparent( true );
	}

	for( int j = 0; j < CLAN_MAX_MEMBER_ROWS; j++ )
	{
		m_pMember[ j ]	= new CSAD3DText();
		m_pMember[ j ]->CreateD3DText( 280, CLAN_ROW_H, false );
		m_pMember[ j ]->SetPosition( m_ptPanel.x + CLAN_TEXT_X, m_ptPanel.y + 128 + ( CLAN_ROW_H * j ) );
		m_pMember[ j ]->SetTextColor( RGB(200,200,200), RGB(0,0,0) );
		m_pMember[ j ]->SetTransparent( true );
	}

	for( int k = 0; k < CLAN_MAX_APPLY_ROWS; k++ )
	{
		m_pApply[ k ]	= new CSAD3DText();
		m_pApply[ k ]->CreateD3DText( 280, CLAN_ROW_H, false );
		m_pApply[ k ]->SetPosition( m_ptPanel.x + 190, m_ptPanel.y + 128 + ( CLAN_ROW_H * k ) );
		m_pApply[ k ]->SetTextColor( RGB(200,180,120), RGB(0,0,0) );
		m_pApply[ k ]->SetTransparent( true );
	}

	for( int w = 0; w < CLAN_MAX_CHAT_ROWS; w++ )
	{
		m_pChat[ w ]	= new CSAD3DText();
		m_pChat[ w ]->CreateD3DText( 280, CLAN_ROW_H, false );
		m_pChat[ w ]->SetPosition( m_ptPanel.x + 190, m_ptPanel.y + 232 + ( CLAN_ROW_H * w ) );
		m_pChat[ w ]->SetTextColor( RGB(160,200,160), RGB(0,0,0) );
		m_pChat[ w ]->SetTransparent( true );
	}

	for( int v = 0; v < CLAN_MAX_LIST_ROWS; v++ )
	{
		m_pList[ v ]	= new CSAD3DText();
		m_pList[ v ]->CreateD3DText( 280, CLAN_ROW_H, false );
		m_pList[ v ]->SetPosition( m_ptPanel.x + 190, m_ptPanel.y + 232 + ( CLAN_ROW_H * v ) );
		m_pList[ v ]->SetTextColor( RGB(200,200,200), RGB(0,0,0) );
		m_pList[ v ]->SetTransparent( true );
	}

	//
	// Buttons: the dialog art the create-room popup already uses.
	//
	char szStr[ 128 ]	= {0, };
	g_pLayoutMgr->GetString( "ScreenMain", "BtnCancelTxN", szStr, 128 );
	HTEXTURE hNormal	= g_pInterfaceResMgr->GetTexture( szStr );
	szStr[ 0 ]	= 0;
	g_pLayoutMgr->GetString( "ScreenMain", "BtnCancelTxH", szStr, 128 );
	HTEXTURE hSelected	= g_pInterfaceResMgr->GetTexture( szStr );

	m_pBtnClose	= debug_new( CLTGUIButton );
	if( m_pBtnClose->Create( CMD_CLAN_CLOSE, 0, hNormal, hSelected, LTNULL, this ) )
	{
		LTRect	rc	= g_pLayoutMgr->GetRect( "ScreenMain", "BtnRectCRCancel" );
		m_pBtnClose->SetRect( rc );
		m_pBtnClose->SetScale( g_pInterfaceResMgr->GetXRatio() );
		m_pBtnClose->SetBasePos( LTIntPt( m_ptPanel.x + CLAN_TEXT_X, m_ptPanel.y + (int)nTexH - 40 ) );
		AddControl( m_pBtnClose );
	}

	m_pBtnRefresh	= debug_new( CLTGUIButton );
	if( m_pBtnRefresh->Create( CMD_CLAN_REFRESH, 0, hNormal, hSelected, LTNULL, this ) )
	{
		LTRect	rc	= g_pLayoutMgr->GetRect( "ScreenMain", "BtnRectCRCancel" );
		m_pBtnRefresh->SetRect( rc );
		m_pBtnRefresh->SetScale( g_pInterfaceResMgr->GetXRatio() );
		m_pBtnRefresh->SetBasePos( LTIntPt( m_ptPanel.x + CLAN_TEXT_X + 100, m_ptPanel.y + (int)nTexH - 40 ) );
		AddControl( m_pBtnRefresh );
	}

	int	nBtnX	= m_ptPanel.x + CLAN_TEXT_X;
	int	nBtnY	= m_ptPanel.y + (int)nTexH - 40;

	struct { CLTGUIButton ** pp; uint32 nCmd; int nOff; } aBtns[ 4 ] =
	{
		{ &m_pBtnPrev,    CMD_CLAN_APP_PREV, 200 },
		{ &m_pBtnNext,    CMD_CLAN_APP_NEXT, 300 },
		{ &m_pBtnApprove, CMD_CLAN_APPROVE,  400 },
		{ &m_pBtnReject,  CMD_CLAN_REJECT,   500 },
	};

	for( int b = 0; b < 4; b++ )
	{
		* aBtns[ b ].pp	= debug_new( CLTGUIButton );
		if( ( * aBtns[ b ].pp )->Create( aBtns[ b ].nCmd, 0, hNormal, hSelected, LTNULL, this ) )
		{
			LTRect	rc	= g_pLayoutMgr->GetRect( "ScreenMain", "BtnRectCRCancel" );
			( * aBtns[ b ].pp )->SetRect( rc );
			( * aBtns[ b ].pp )->SetScale( g_pInterfaceResMgr->GetXRatio() );
			( * aBtns[ b ].pp )->SetBasePos( LTIntPt( nBtnX + aBtns[ b ].nOff, nBtnY ) );
			AddControl( * aBtns[ b ].pp );
		}
	}

	//
	// Chat box: hidden until the chat button is pressed, then it takes the
	// keyboard through SetCapture so the edit box gets the characters.
	//
	m_pEditChat	= new CLTGUIEditBox();
	m_pEditChat->Create( (uint16)( m_ptPanel.x + 190 ), (uint16)( m_ptPanel.y + 232 + ( CLAN_ROW_H * CLAN_MAX_CHAT_ROWS ) ),
						 240, 18, RGB(255,255,255), RGB(0,0,0), 0xFFFFFFFF,
						 D3D_TEXT_NORMAL, LTFALSE, CMD_CLAN_CHAT_SEND, this );
	m_pEditChat->Show( LTFALSE );
	AddControl( m_pEditChat );

	//
	// Notice box: sits on the notice line and only the master and the vice
	// master can open it, because the server rejects the rest anyway.
	//
	m_pEditNotice	= new CLTGUIEditBox();
	m_pEditNotice->Create( (uint16)( m_ptPanel.x + CLAN_TEXT_X ), (uint16)( m_ptPanel.y + 36 + ( CLAN_ROW_H * 4 ) ),
						   300, 18, RGB(255,255,255), RGB(0,0,0), 0xFFFFFFFF,
						   D3D_TEXT_NORMAL, LTFALSE, CMD_CLAN_NOTICE_EDIT, this );
	m_pEditNotice->Show( LTFALSE );
	AddControl( m_pEditNotice );

	m_pBtnChat	= debug_new( CLTGUIButton );
	if( m_pBtnChat->Create( CMD_CLAN_CHAT, 0, hNormal, hSelected, LTNULL, this ) )
	{
		LTRect	rc	= g_pLayoutMgr->GetRect( "ScreenMain", "BtnRectCRCancel" );
		m_pBtnChat->SetRect( rc );
		m_pBtnChat->SetScale( g_pInterfaceResMgr->GetXRatio() );
		m_pBtnChat->SetBasePos( LTIntPt( nBtnX + 600, nBtnY ) );
		AddControl( m_pBtnChat );
	}

	m_pBtnNotice	= debug_new( CLTGUIButton );
	if( m_pBtnNotice->Create( CMD_CLAN_NOTICE, 0, hNormal, hSelected, LTNULL, this ) )
	{
		LTRect	rc	= g_pLayoutMgr->GetRect( "ScreenMain", "BtnRectCRCancel" );
		m_pBtnNotice->SetRect( rc );
		m_pBtnNotice->SetScale( g_pInterfaceResMgr->GetXRatio() );
		m_pBtnNotice->SetBasePos( LTIntPt( nBtnX + 700, nBtnY ) );
		AddControl( m_pBtnNotice );
	}

	//
	// The other half of the window: a player without a clan gets a name box,
	// a clan list and the two buttons that act on it. Both sets of buttons sit
	// on the same row and UpdateButtons decides which set is visible.
	//
	m_pEditName	= new CLTGUIEditBox();
	m_pEditName->Create( (uint16)( m_ptPanel.x + CLAN_TEXT_X ), (uint16)( m_ptPanel.y + 36 ),
						 200, 18, RGB(255,255,255), RGB(0,0,0), 0xFFFFFFFF,
						 D3D_TEXT_NORMAL, LTFALSE, CMD_CLAN_CREATE_NAME, this );
	m_pEditName->Show( LTFALSE );
	AddControl( m_pEditName );

	struct { CLTGUIButton ** pp; uint32 nCmd; int nOff; } aMake[ 5 ] =
	{
		{ &m_pBtnCreate,   CMD_CLAN_CREATE,    0 },
		{ &m_pBtnSearch,   CMD_CLAN_SEARCH,  100 },
		{ &m_pBtnListPrev, CMD_CLAN_LIST_PREV, 200 },
		{ &m_pBtnListNext, CMD_CLAN_LIST_NEXT, 300 },
		{ &m_pBtnApply,    CMD_CLAN_APPLY,   400 },
	};

	for( int m = 0; m < 5; m++ )
	{
		* aMake[ m ].pp	= debug_new( CLTGUIButton );
		if( ( * aMake[ m ].pp )->Create( aMake[ m ].nCmd, 0, hNormal, hSelected, LTNULL, this ) )
		{
			LTRect	rc	= g_pLayoutMgr->GetRect( "ScreenMain", "BtnRectCRCancel" );
			( * aMake[ m ].pp )->SetRect( rc );
			( * aMake[ m ].pp )->SetScale( g_pInterfaceResMgr->GetXRatio() );
			( * aMake[ m ].pp )->SetBasePos( LTIntPt( nBtnX + aMake[ m ].nOff, nBtnY ) );
			AddControl( * aMake[ m ].pp );
		}
	}

	UpdateButtons();

	g_pScreenClan	= this;

	return CScreenBase::Build();
}

void CScreenClan::Term()
{
	SAFE_DELETE( m_pTitle );
	for( int i = 0; i < CLAN_INFO_LINES; i++ )		SAFE_DELETE( m_pInfo[ i ] );
	for( int j = 0; j < CLAN_MAX_MEMBER_ROWS; j++ )	SAFE_DELETE( m_pMember[ j ] );
	for( int k = 0; k < CLAN_MAX_APPLY_ROWS; k++ )	SAFE_DELETE( m_pApply[ k ] );
	for( int w = 0; w < CLAN_MAX_CHAT_ROWS; w++ )	SAFE_DELETE( m_pChat[ w ] );
	SAFE_DELETE( m_pEditChat );
	SAFE_DELETE( m_pEditNotice );
	SAFE_DELETE( m_pEditName );
	for( int v = 0; v < CLAN_MAX_LIST_ROWS; v++ )	SAFE_DELETE( m_pList[ v ] );
}

void CScreenClan::OnFocus( LTBOOL bFocus )
{
	if( bFocus )
	{
		g_Network.CS_ClanInfo();
		g_Network.CS_ClanMembers();
		g_Network.CS_ClanApplyList();
	}
	else
	{
		EndEdit();
	}

	CScreenBase::OnFocus( bFocus );
}

void CScreenClan::Escape()
{
	if( m_bEditing )
	{
		EndEdit();
		return;
	}

	g_pInterfaceMgr->SwitchToScreen( SCREEN_ID_MAIN );
}

//
// clanNo|name|leaderNick|notice|markIndex|maxMember|myRank
//
void CScreenClan::SetInfo( const char * i_pTable )
{
	if( i_pTable == NULL || i_pTable[ 0 ] == '\0' )
	{
		m_bHaveClan	= false;
		UpdateButtons();
		return;
	}

	char	szWork[ 512 ];
	strncpy( szWork, i_pTable, sizeof( szWork ) - 1 );
	szWork[ sizeof( szWork ) - 1 ]	= '\0';

	char *	pTok	= strtok( szWork, "|" );
	if( pTok == NULL ) return;

	strtok( NULL, "|" );
	char *	pName	= strtok( NULL, "|" );
	char *	pLeader	= strtok( NULL, "|" );
	char *	pNotice	= strtok( NULL, "|" );
	strtok( NULL, "|" );
	char *	pMax	= strtok( NULL, "|" );
	char *	pRank	= strtok( NULL, "\r" );

	strncpy( m_szClanName, pName ? pName : "", sizeof( m_szClanName ) - 1 );
	m_szClanName[ sizeof( m_szClanName ) - 1 ]	= '\0';
	strncpy( m_szLeader, pLeader ? pLeader : "", sizeof( m_szLeader ) - 1 );
	m_szLeader[ sizeof( m_szLeader ) - 1 ]		= '\0';
	strncpy( m_szNotice, pNotice ? pNotice : "", sizeof( m_szNotice ) - 1 );
	m_szNotice[ sizeof( m_szNotice ) - 1 ]		= '\0';
	m_nMaxMember	= pMax ? atoi( pMax ) : 0;
	m_nMyRank		= pRank ? atoi( pRank ) : 0;
	m_bHaveClan		= true;
	UpdateButtons();
}

//
// userNo|nick|rank  per row, rows separated by CR
//
void CScreenClan::SetMembers( const char * i_pTable )
{
	m_nMemberCount	= 0;
	if( i_pTable == NULL ) return;

	char	szWork[ 4096 ];
	strncpy( szWork, i_pTable, sizeof( szWork ) - 1 );
	szWork[ sizeof( szWork ) - 1 ]	= '\0';

	char *	pRow	= strtok( szWork, "\r\n" );
	while( pRow != NULL && m_nMemberCount < CLAN_MAX_MEMBER_ROWS )
	{
		char *	pUserNo	= strtok( pRow, "|" );
		char *	pNick	= strtok( NULL, "|" );
		char *	pRank	= strtok( NULL, "|" );

		if( pNick != NULL )
		{
			char	szLine[ 96 ];
			int		nRank	= pRank ? atoi( pRank ) : 4;
			if( nRank < 0 || nRank > 4 ) nRank = 4;

			_snprintf( szLine, sizeof( szLine ) - 1, "%-20s  %s", pNick, s_szRankName[ nRank ] );
			szLine[ sizeof( szLine ) - 1 ]	= '\0';
			if( m_pMember[ m_nMemberCount ] ) m_pMember[ m_nMemberCount ]->DrawD3DText( szLine, strlen( szLine ), DT_LEFT, D3D_TEXT_NORMAL, false );

			m_nMemberCount++;
		}

		pRow	= strtok( NULL, "\r\n" );
	}

	for( int i = m_nMemberCount; i < CLAN_MAX_MEMBER_ROWS; i++ )
	{
		if( m_pMember[ i ] ) m_pMember[ i ]->DrawD3DText( "", 0 );
	}
}

//
// userNo|nick  per row
//
void CScreenClan::SetApplications( const char * i_pTable )
{
	m_nApplyCount	= 0;
	m_nApplySel		= 0;

	if( i_pTable == NULL )
	{
		for( int k = 0; k < CLAN_MAX_APPLY_ROWS; k++ )
		{
			if( m_pApply[ k ] ) m_pApply[ k ]->DrawD3DText( "", 0 );
			m_szApplyUserNo[ k ][ 0 ]	= '\0';
		}
		return;
	}

	char	szWork[ 4096 ];
	strncpy( szWork, i_pTable, sizeof( szWork ) - 1 );
	szWork[ sizeof( szWork ) - 1 ]	= '\0';

	char *	pRow	= strtok( szWork, "\r\n" );
	while( pRow != NULL && m_nApplyCount < CLAN_MAX_APPLY_ROWS )
	{
		char *	pUserNo	= strtok( pRow, "|" );
		char *	pNick	= strtok( NULL, "|" );

		if( pUserNo != NULL )
		{
			strncpy( m_szApplyUserNo[ m_nApplyCount ], pUserNo, 19 );
			m_szApplyUserNo[ m_nApplyCount ][ 19 ]	= '\0';

			char	szLine[ 96 ];
			_snprintf( szLine, sizeof( szLine ) - 1, "%s", pNick ? pNick : pUserNo );
			szLine[ sizeof( szLine ) - 1 ]	= '\0';
			if( m_pApply[ m_nApplyCount ] ) m_pApply[ m_nApplyCount ]->DrawD3DText( szLine, strlen( szLine ), DT_LEFT, D3D_TEXT_NORMAL, false );

			m_nApplyCount++;
		}

		pRow	= strtok( NULL, "\r\n" );
	}

	for( int k = m_nApplyCount; k < CLAN_MAX_APPLY_ROWS; k++ )
	{
		if( m_pApply[ k ] ) m_pApply[ k ]->DrawD3DText( "", 0 );
		m_szApplyUserNo[ k ][ 0 ]	= '\0';
	}
}

void CScreenClan::SetResult( unsigned char i_byResult )
{
	if( i_byResult != 0 )
	{
		m_bHaveClan	= false;
	}

	UpdateButtons();
}

LTBOOL CScreenClan::Render( HSURFACE hDestSurf )
{
	if( m_hBack )
	{
		g_pDrawPrim->SetTexture( m_hBack );
		g_pDrawPrim->DrawPrim( &m_Poly );
	}

	if( m_pTitle )
	{
		m_pTitle->DrawD3DText( "CLAN", 4, DT_LEFT, D3D_TEXT_SHADOW, false );
	}

	char	szLine[ 256 ];

	if( m_bHaveClan )
	{
		_snprintf( szLine, sizeof( szLine ) - 1, "Name : %s", m_szClanName );
		m_pInfo[ 0 ]->DrawD3DText( szLine, strlen( szLine ), DT_LEFT, D3D_TEXT_NORMAL, false );

		_snprintf( szLine, sizeof( szLine ) - 1, "Leader : %s", m_szLeader );
		m_pInfo[ 1 ]->DrawD3DText( szLine, strlen( szLine ), DT_LEFT, D3D_TEXT_NORMAL, false );

		_snprintf( szLine, sizeof( szLine ) - 1, "Members : %d / %d", m_nMemberCount, m_nMaxMember );
		m_pInfo[ 2 ]->DrawD3DText( szLine, strlen( szLine ), DT_LEFT, D3D_TEXT_NORMAL, false );

		int nRank	= ( m_nMyRank >= 0 && m_nMyRank <= 4 ) ? m_nMyRank : 4;
		_snprintf( szLine, sizeof( szLine ) - 1, "My rank : %s", s_szRankName[ nRank ] );
		m_pInfo[ 3 ]->DrawD3DText( szLine, strlen( szLine ), DT_LEFT, D3D_TEXT_NORMAL, false );

		_snprintf( szLine, sizeof( szLine ) - 1, "Notice : %s", m_szNotice );
		m_pInfo[ 4 ]->DrawD3DText( szLine, strlen( szLine ), DT_LEFT, D3D_TEXT_NORMAL, false );
	}
	else
	{
		m_pInfo[ 0 ]->DrawD3DText( "You are not in a clan.", 23, DT_LEFT, D3D_TEXT_NORMAL, false );
		for( int i = 1; i < CLAN_INFO_LINES; i++ ) m_pInfo[ i ]->DrawD3DText( "", 0 );
	}

	//
	// Applications: the selected one is marked with a leading '>'.
	//
	if( m_pApply[ 0 ] )
	{
		char szHead[ 64 ];
		_snprintf( szHead, sizeof( szHead ) - 1, "Applications (%d)", m_nApplyCount );
		m_pApply[ 0 ]->DrawD3DText( szHead, strlen( szHead ), DT_LEFT, D3D_TEXT_SHADOW, false );
	}

	if( m_pChat[ 0 ] && m_bHaveClan )
	{
		for( int w = 0; w < CLAN_MAX_CHAT_ROWS; w++ )
		{
			m_pChat[ w ]->DrawD3DText( m_szChat[ w ], strlen( m_szChat[ w ] ), DT_LEFT, D3D_TEXT_NORMAL, false );
		}
	}

	//
	// No clan yet: the right column shows the clans the server knows about,
	// and the selected row is marked the same way the application list marks it.
	//
	if( m_pList[ 0 ] && ( m_bHaveClan == false ) )
	{
		if( m_nListCount == 0 )
		{
			const char * pNone	= "No clans yet. Press Search.";
			m_pList[ 0 ]->DrawD3DText( pNone, strlen( pNone ), DT_LEFT, D3D_TEXT_NORMAL, false );
			for( int v = 1; v < CLAN_MAX_LIST_ROWS; v++ ) m_pList[ v ]->DrawD3DText( "", 0 );
		}
		else
		{
			for( int v = 0; v < CLAN_MAX_LIST_ROWS; v++ )
			{
				if( v >= m_nListCount )
				{
					m_pList[ v ]->DrawD3DText( "", 0 );
					continue;
				}

				char szRow[ 96 ];
				_snprintf( szRow, sizeof( szRow ) - 1, "%s%s (%d/%d)",
						   ( v == m_nListSel ) ? "> " : "  ",
						   m_szListName[ v ], m_nListMembers[ v ], m_nListMax[ v ] );
				m_pList[ v ]->DrawD3DText( szRow, strlen( szRow ), DT_LEFT, D3D_TEXT_NORMAL, false );
			}
		}
	}

	return CScreenBase::Render( hDestSurf );
}

uint32 CScreenClan::OnCommand( uint32 dwCommand, uint32 dwParam1, uint32 dwParam2 )
{
	switch( dwCommand )
	{
	case CMD_CLAN_CLOSE :
		{
			g_pInterfaceMgr->SwitchToScreen( SCREEN_ID_MAIN );
		}
		break;

	case CMD_CLAN_REFRESH :
		{
			g_Network.CS_ClanInfo();
			g_Network.CS_ClanMembers();
			g_Network.CS_ClanApplyList();
		}
		break;

	case CMD_CLAN_APP_PREV :
		{
			if( m_nApplyCount > 0 )
			{
				m_nApplySel--;
				if( m_nApplySel < 0 ) m_nApplySel = m_nApplyCount - 1;
			}
		}
		break;

	case CMD_CLAN_APP_NEXT :
		{
			if( m_nApplyCount > 0 )
			{
				m_nApplySel++;
				if( m_nApplySel >= m_nApplyCount ) m_nApplySel = 0;
			}
		}
		break;

	case CMD_CLAN_APPROVE :
		{
			if( m_nApplySel >= 0 && m_nApplySel < m_nApplyCount )
			{
				g_Network.CS_ClanApprove( m_szApplyUserNo[ m_nApplySel ] );
			}
		}
		break;

	case CMD_CLAN_REJECT :
		{
			if( m_nApplySel >= 0 && m_nApplySel < m_nApplyCount )
			{
				g_Network.CS_ClanReject( m_szApplyUserNo[ m_nApplySel ] );
			}
		}
		break;

	case CMD_CLAN_CHAT :
		{
			if( m_bEditing ) break;

			m_pEditChat->ClearText();
			m_pEditChat->Show( LTTRUE );
			m_pEditChat->ForceAddEditBox();
			SetCapture( m_pEditChat );
			m_bEditing	= true;
		}
		break;

	case CMD_CLAN_CHAT_SEND :
		{
			if( dwParam1 == UIM_EDIT_ENTER )
			{
				const char * pText	= m_pEditChat->GetText();
				if( pText != NULL && pText[ 0 ] != '\0' )
				{
					g_Network.CS_ClanChat( pText );
				}
				EndEdit();
			}
			else if( dwParam1 == UIM_EDIT_ESCAPE )
			{
				EndEdit();
			}
		}
		break;

	case CMD_CLAN_NOTICE :
		{
			if( m_bEditing ) break;
			if( m_nMyRank != 0 && m_nMyRank != 1 ) break;

			m_pEditNotice->SetText( m_szNotice );
			m_pEditNotice->Show( LTTRUE );
			m_pEditNotice->ForceAddEditBox();
			SetCapture( m_pEditNotice );
			m_bEditing	= true;
		}
		break;

	case CMD_CLAN_NOTICE_EDIT :
		{
			if( dwParam1 == UIM_EDIT_ENTER )
			{
				const char * pNotice	= m_pEditNotice->GetText();
				if( pNotice != NULL )
				{
					g_Network.CS_ClanNotice( pNotice );
				}
				EndEdit();
			}
			else if( dwParam1 == UIM_EDIT_ESCAPE )
			{
				EndEdit();
			}
		}
		break;

	case CMD_CLAN_CREATE :
		{
			if( m_bEditing || m_bHaveClan ) break;

			m_pEditName->ClearText();
			m_pEditName->Show( LTTRUE );
			m_pEditName->ForceAddEditBox();
			SetCapture( m_pEditName );
			m_bEditing	= true;
		}
		break;

	case CMD_CLAN_CREATE_NAME :
		{
			if( dwParam1 == UIM_EDIT_ENTER )
			{
				const char * pName	= m_pEditName->GetText();
				if( pName != NULL && pName[ 0 ] != '\0' )
				{
					g_Network.CS_ClanCreate( pName );
				}
				EndEdit();
			}
			else if( dwParam1 == UIM_EDIT_ESCAPE )
			{
				EndEdit();
			}
		}
		break;

	case CMD_CLAN_SEARCH :
		{
			if( m_bEditing || m_bHaveClan ) break;
			g_Network.CS_ClanSearch();
		}
		break;

	case CMD_CLAN_LIST_PREV :
		{
			if( m_nListCount > 0 )
			{
				m_nListSel--;
				if( m_nListSel < 0 ) m_nListSel = m_nListCount - 1;
			}
		}
		break;

	case CMD_CLAN_LIST_NEXT :
		{
			if( m_nListCount > 0 )
			{
				m_nListSel++;
				if( m_nListSel >= m_nListCount ) m_nListSel = 0;
			}
		}
		break;

	case CMD_CLAN_APPLY :
		{
			if( m_bEditing || m_bHaveClan ) break;
			if( m_nListSel >= 0 && m_nListSel < m_nListCount )
			{
				g_Network.CS_ClanApply( m_nListNo[ m_nListSel ] );
			}
		}
		break;
	}

	return 1;
}

//
// Leave the text entry: hand the keyboard back to the screen and hide the
// boxes, whether the player pressed Enter or Escape.
//
void CScreenClan::EndEdit()
{
	if( m_pEditChat )
	{
		m_pEditChat->OnLostFocus();
		m_pEditChat->Show( LTFALSE );
	}

	if( m_pEditNotice )
	{
		m_pEditNotice->OnLostFocus();
		m_pEditNotice->Show( LTFALSE );
	}

	if( m_pEditName )
	{
		m_pEditName->OnLostFocus();
		m_pEditName->Show( LTFALSE );
	}

	SetCapture( LTNULL );
	m_bEditing	= false;
}

//
// The server sends "nick + text" to every member of the clan. The window keeps
// the last few lines and scrolls them up by one.
//
void CScreenClan::AddChatLine( const char * i_pNick, const char * i_pText )
{
	if( i_pNick == NULL )	i_pNick	= "";
	if( i_pText == NULL )	i_pText	= "";

	for( int w = 0; w < CLAN_MAX_CHAT_ROWS - 1; w++ )
	{
		strncpy( m_szChat[ w ], m_szChat[ w + 1 ], CLAN_CHAT_LINE_LEN - 1 );
		m_szChat[ w ][ CLAN_CHAT_LINE_LEN - 1 ]	= '\0';
	}

	_snprintf( m_szChat[ CLAN_MAX_CHAT_ROWS - 1 ], CLAN_CHAT_LINE_LEN - 1, "%s : %s", i_pNick, i_pText );
	m_szChat[ CLAN_MAX_CHAT_ROWS - 1 ][ CLAN_CHAT_LINE_LEN - 1 ]	= '\0';
	m_nChatCount++;
}

//
// clanNo|name|memberCount|maxMember  per row, rows separated by CR
//
void CScreenClan::SetClanList( const char * i_pTable )
{
	m_nListCount	= 0;
	m_nListSel		= 0;

	for( int v = 0; v < CLAN_MAX_LIST_ROWS; v++ )
	{
		m_szListName[ v ][ 0 ]	= '\0';
		m_nListNo[ v ]			= 0;
		m_nListMembers[ v ]		= 0;
		m_nListMax[ v ]			= 0;
	}

	if( i_pTable == NULL || i_pTable[ 0 ] == '\0' ) return;

	char	szWork[ 2048 ];
	strncpy( szWork, i_pTable, sizeof( szWork ) - 1 );
	szWork[ sizeof( szWork ) - 1 ]	= '\0';

	char *	pRow	= strtok( szWork, "\r\n" );
	while( pRow != NULL && m_nListCount < CLAN_MAX_LIST_ROWS )
	{
		char *	pNo		= strtok( pRow, "|" );
		char *	pName	= strtok( NULL, "|" );
		char *	pCount	= strtok( NULL, "|" );
		char *	pMax	= strtok( NULL, "\r\n" );

		if( pNo != NULL && pName != NULL )
		{
			m_nListNo[ m_nListCount ]		= atoi( pNo );
			strncpy( m_szListName[ m_nListCount ], pName, CLAN_LIST_NAME_LEN - 1 );
			m_szListName[ m_nListCount ][ CLAN_LIST_NAME_LEN - 1 ]	= '\0';
			m_nListMembers[ m_nListCount ]	= pCount ? atoi( pCount ) : 0;
			m_nListMax[ m_nListCount ]		= pMax ? atoi( pMax ) : 0;
			m_nListCount++;
		}

		pRow	= strtok( NULL, "\r\n" );
	}
}

//
// A player in a clan sees the member list, the applications, the chat and the
// notice button. A player without one sees the create box, the clan list and
// the two buttons that work on it. Both sets share the same row on screen.
//
void CScreenClan::UpdateButtons()
{
	bool	bInClan	= m_bHaveClan;

	if( m_pBtnPrev )		m_pBtnPrev->Show( bInClan );
	if( m_pBtnNext )		m_pBtnNext->Show( bInClan );
	if( m_pBtnApprove )		m_pBtnApprove->Show( bInClan );
	if( m_pBtnReject )		m_pBtnReject->Show( bInClan );
	if( m_pBtnChat )		m_pBtnChat->Show( bInClan );
	if( m_pBtnNotice )		m_pBtnNotice->Show( bInClan );

	if( m_pBtnCreate )		m_pBtnCreate->Show( bInClan == false );
	if( m_pBtnSearch )		m_pBtnSearch->Show( bInClan == false );
	if( m_pBtnListPrev )	m_pBtnListPrev->Show( bInClan == false );
	if( m_pBtnListNext )	m_pBtnListNext->Show( bInClan == false );
	if( m_pBtnApply )		m_pBtnApply->Show( bInClan == false );
}
