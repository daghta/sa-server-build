// ===========================================================================
//  ScreenLogin.cpp  -  login / loading screen (revo layout)
//
//  Built like CScreenRecord: every control comes from a tag pair that
//  CLayoutMgr reads out of the [ScreenLogin] section of LAYOUT.TXT.
//
//    BackFrameTxPos_0..8 + BGTexture_0..8  -> the 9 loading tiles
//    BtnLoginRt + BtnLoginN/H/D/C          -> the login button
//    BtnCancelRt + BtnCancelN/H/D/C        -> the logout button
//
//  Login  : g_Network_Connect() then SwitchToScreen(SCREEN_ID_MAIN)
//  Logout : g_pLTClient->Shutdown()
//
//  ASCII only on purpose: this tree builds as CP949 and a stray non-ASCII
//  byte swallows the next line.
// ===========================================================================

#include "stdafx.h"
#include "ScreenLogin.h"
#include "ScreenMgr.h"
#include "InterfaceMgr.h"
#include "GameClientShell.h"
#include "Network.h"

CScreenLogin* g_pScreenLogin = LTNULL;

namespace
{
	enum eLocalCommands
	{
		CMD_LOGIN_ENTER = CMD_CUSTOM + 1,
		CMD_LOGIN_CANCEL,
	};
}

CScreenLogin::CScreenLogin()
{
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

// ---------------------------------------------------------------------------
// 9-slice back frame: BGTexture_0..8 placed at BackFrameTxPos_0..8
// ---------------------------------------------------------------------------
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
	m_pBtnLogin		= LTNULL;
	m_pBtnCancel	= LTNULL;
}

void CScreenLogin::OnFocus(LTBOOL bFocus)
{
	if (bFocus)
	{
		SetFocus(LTTRUE);
	}
}

uint32 CScreenLogin::OnCommand(uint32 dwCommand, uint32 dwParam1, uint32 dwParam2)
{
	switch (dwCommand)
	{
	case CMD_LOGIN_ENTER:
		{
			// send the login request if the gate has not connected yet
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
