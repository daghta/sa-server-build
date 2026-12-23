#include "stdafx.h"

#include "ScreenClan.h"
#include "ScreenMgr.h"
#include "InterfaceMgr.h"
#include "LayoutMgr.h"
#include "GameClientShell.h"
#include "../ClientShellShared/HanText.h"

#define CLAN_PANEL_X		120
#define CLAN_PANEL_Y		100

CScreenClan::CScreenClan()
{
	m_pBtnClose		= LTNULL;
	m_pTitle		= LTNULL;
	m_hBack			= LTNULL;
	m_ptPanel.x		= CLAN_PANEL_X;
	m_ptPanel.y		= CLAN_PANEL_Y;
}

CScreenClan::~CScreenClan()
{
	Term();
}

LTBOOL CScreenClan::Build()
{
	//
	// There is no clan entry in the shipped layout tables, so the panel, the
	// title and the buttons are all placed here rather than read from a table.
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
	m_pTitle->SetPosition( m_ptPanel.x + 18, m_ptPanel.y + 12 );
	m_pTitle->SetTextColor( RGB(255,255,255), RGB(0,0,0) );
	m_pTitle->SetTransparent( true );

	//
	// Close button, using the dialog button art the create-room popup already
	// uses. Its size comes from the layout rect; its position is ours.
	//
	char szStr[128]	= {0, };
	g_pLayoutMgr->GetString( "ScreenMain", "BtnCancelTxN", szStr, 128 );
	HTEXTURE hNormal	= g_pInterfaceResMgr->GetTexture( szStr );
	szStr[0]	= 0;
	g_pLayoutMgr->GetString( "ScreenMain", "BtnCancelTxH", szStr, 128 );
	HTEXTURE hSelected	= g_pInterfaceResMgr->GetTexture( szStr );

	m_pBtnClose	= debug_new( CLTGUIButton );
	if( m_pBtnClose->Create( CMD_CLAN_CLOSE, 0, hNormal, hSelected, LTNULL, this ) )
	{
		LTRect	rc	= g_pLayoutMgr->GetRect( "ScreenMain", "BtnRectCRCancel" );
		m_pBtnClose->SetRect( rc );
		m_pBtnClose->SetScale( g_pInterfaceResMgr->GetXRatio() );
		m_pBtnClose->SetBasePos( LTIntPt( m_ptPanel.x + 18, m_ptPanel.y + (int)nTexH - 40 ) );
		AddControl( m_pBtnClose );
	}

	return CScreenBase::Build();
}

void CScreenClan::Term()
{
	SAFE_DELETE( m_pTitle );
}

void CScreenClan::OnFocus( LTBOOL bFocus )
{
	CScreenBase::OnFocus( bFocus );
}

void CScreenClan::Escape()
{
	g_pInterfaceMgr->SwitchToScreen( SCREEN_ID_MAIN );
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
	}

	return 1;
}
