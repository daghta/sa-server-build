// ===========================================================================
//  ScreenLogin.cpp  -  login screen: account + password, then CQ_LoginEx
//
//  The two edit boxes take their rectangle from the [ScreenLogin] section of
//  LAYOUT.TXT (EdtIDRect, EdtPwRect).  The password is never printed and never
//  kept: only its sha256 goes to the server.
// ===========================================================================
#include "stdafx.h"
#include "ScreenLogin.h"
#include "ScreenMgr.h"
#include "ScreenCommands.h"
#include "InterfaceMgr.h"
#include "GameClientShell.h"
#include "Network.h"
#include "LoginExClient.h"

CScreenLogin* g_pScreenLogin = LTNULL;

namespace
{
	enum eLocalCommands
	{
		CMD_LOGIN_ENTER = CMD_CUSTOM + 1,
		CMD_LOGIN_CANCEL,
		CMD_LOGIN_ID,
		CMD_LOGIN_PW,
	};
}

CScreenLogin::CScreenLogin()
{
	m_pEditID		= LTNULL;
	m_pEditPw		= LTNULL;
	m_pBtnLogin		= LTNULL;
	m_pBtnCancel	= LTNULL;
}

CScreenLogin::~CScreenLogin()
{
}

LTBOOL CScreenLogin::Init(int nScreenID)
{
	g_pScreenLogin = this;
	return CScreenBase::Init(nScreenID);
}

void CScreenLogin::CreateBackWindow(eScreenID id)
{
	char szPos[32];
	char szTex[32];

	for (int i = 0; i < 9; i++)
	{
		sprintf(szPos, "BackFrameTxPos_%d", i);
		sprintf(szTex, "BGTexture_%d", i);
		AddFrame(szPos, szTex);
	}
}

LTBOOL CScreenLogin::Build()
{
	CreateBackWindow(SCREEN_ID_LOGIN);

	LTRect rcID = g_pLayoutMgr->GetScreenCustomRect(SCREEN_ID_LOGIN, "EdtIDRect");
	LTRect rcPW = g_pLayoutMgr->GetScreenCustomRect(SCREEN_ID_LOGIN, "EdtPwRect");

	m_pEditID = new CLTGUIEditBox();
	m_pEditID->Create(0, 0, rcID.right - rcID.left, rcID.bottom - rcID.top,
					RGB(255,255,255), RGB(0,0,0), 0xFFFFFFFF, D3D_TEXT_NORMAL, LTTRUE, CMD_LOGIN_ID, this);
	LTIntPt ptID;
	ptID.x = rcID.left;
	ptID.y = rcID.top;
	AddControl(m_pEditID, ptID);

	m_pEditPw = new CLTGUIEditBox();
	m_pEditPw->Create(0, 0, rcPW.right - rcPW.left, rcPW.bottom - rcPW.top,
					RGB(255,255,255), RGB(0,0,0), 0xFFFFFFFF, D3D_TEXT_NORMAL, LTTRUE, CMD_LOGIN_PW, this);
	LTIntPt ptPW;
	ptPW.x = rcPW.left;
	ptPW.y = rcPW.top;
	AddControl(m_pEditPw, ptPW);

	m_pBtnLogin		= AddButton(CMD_LOGIN_ENTER, "BtnLoginRt",
								"BtnLoginN", "BtnLoginH",
								"BtnLoginD", "BtnLoginC", LTTRUE);

	m_pBtnCancel	= AddButton(CMD_LOGIN_CANCEL, "BtnCancelRt",
								"BtnCancelN", "BtnCancelH",
								"BtnCancelD", "BtnCancelC", LTTRUE);

	return LTTRUE;
}

void CScreenLogin::Term()
{
	m_pEditID		= LTNULL;
	m_pEditPw		= LTNULL;
	m_pBtnLogin		= LTNULL;
	m_pBtnCancel	= LTNULL;
}

void CScreenLogin::OnFocus(LTBOOL bFocus)
{
	if (bFocus && m_pEditID)
	{
		m_pEditID->ForceAddEditBox();
	}
	CScreenBase::OnFocus(bFocus);
}

uint32 CScreenLogin::OnCommand(uint32 dwCommand, uint32 dwParam1, uint32 dwParam2)
{
	switch (dwCommand)
	{
	case CMD_LOGIN_ENTER:
		{
			const char* szID = m_pEditID ? m_pEditID->GetText() : "";
			const char* szPW = m_pEditPw ? m_pEditPw->GetText() : "";

			unsigned char byDigest[32];
			LoginExClient::Sha256((const unsigned char*)szPW, (int)strlen(szPW), byDigest);

			g_pNetwork->CS_LoginEx(szID, byDigest);

			g_Network_Connect();
			g_pInterfaceMgr->SwitchToScreen(SCREEN_ID_MAIN);
		}
		return 1;

	case CMD_LOGIN_CANCEL:
		g_pLTClient->Shutdown();
		return 1;
	}

	return CScreenBase::OnCommand(dwCommand, dwParam1, dwParam2);
}
