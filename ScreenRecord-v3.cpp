// ===========================================================================
//  ScreenRecord.cpp  -  merit / record screen (revo layout)
//
//  Built exactly like CScreenInventory: every control is created from a
//  tag pair (rect tag + texture tag) that CLayoutMgr reads out of the
//  [ScreenRecord] section of LAYOUT.TXT.  No coordinates and no texture
//  paths are written in this file.
//
//  Registration (3 small edits, see the report):
//   1. ScreenEnum.h        : ADD_SCREEN(RECORD, ScreenRecord)
//   2. SAScreenMgr.cpp     : case SCREEN_ID_RECORD: pScreen = debug_new(CScreenRecord); break;
//   3. InterfaceMgr/Main   : g_pInterfaceMgr->SwitchToScreen(SCREEN_ID_RECORD);
//
//  ASCII only on purpose: this tree builds as CP949 and a stray non-ASCII
//  byte swallows the next line.
// ===========================================================================

#include "stdafx.h"
#include "ScreenRecord.h"
#include "ScreenMgr.h"
#include "ScreenCommands.h"
#include "GameClientShell.h"

CScreenRecord* g_pScreenRecord = LTNULL;

namespace
{
	enum eLocalCommands
	{
		CMD_RECORD_EXIT = CMD_CUSTOM + 1,
		CMD_RECORD_FIND,
		CMD_RECORD_STEPUP,
		CMD_RECORD_TAB_0,
		CMD_RECORD_TAB_1,
		CMD_RECORD_TAB_2,
		CMD_RECORD_TAB_3,
		CMD_RECORD_STEP_0,
		CMD_RECORD_STEP_1,
		CMD_RECORD_STEP_2,
		CMD_RECORD_STEP_3,
		CMD_RECORD_STEP_4,
		CMD_RECORD_STEP_5,
		CMD_RECORD_STEP_6,
		CMD_RECORD_TREESCROLL,
		CMD_RECORD_RECSCROLL,
	};

	// rect tags of the four tabs (normal set); the premium set lives in
	// LTabSummaryExRt / LTabRecordExRt / LTabTrophyExRt / LTabRewardExRt
	const char* s_szTabRect[RECORD_NUM_TABS] =
	{
		"LTabRecordRt",
		"LTabTrophyRt",
		"LTabRewardRt",
		"LTabRecordExRt",
	};
}

CScreenRecord::CScreenRecord()
{
	g_pScreenRecord	= LTNULL;

	m_pFrmTitle		= LTNULL;
	m_pFrmDesc		= LTNULL;
	m_pBtnExit		= LTNULL;
	m_pBtnFind		= LTNULL;
	m_pBtnStepUp	= LTNULL;
	m_pFrmAchieveBar	= LTNULL;
	m_pFrmTrophyBar		= LTNULL;
	m_pBtnTreeScroll	= LTNULL;
	m_pBtnRecordScroll	= LTNULL;

	for (int i = 0; i < RECORD_NUM_TABS; i++)
		m_pBtnTab[i] = LTNULL;

	for (int i = 0; i < RECORD_NUM_STEPS; i++)
	{
		m_pBtnStepMedal[i]	= LTNULL;
		m_pFrmStepTitle[i]	= LTNULL;
		m_pFrmStepLine[i]	= LTNULL;
	}

	m_nCurTab	= 0;
	m_nCurStep	= 0;
}

CScreenRecord::~CScreenRecord()
{
	g_pScreenRecord = LTNULL;
}

LTBOOL CScreenRecord::Init(int nScreenID)
{
	g_pScreenRecord = this;

	return CScreenBase::Init(nScreenID);
}

// ---------------------------------------------------------------------------
// 9-slice back frame: BGTexture_0..8 placed at BackFrameTxPos_0..8
// (identical mechanism to CScreenInventory::CreateBackWindow)
// ---------------------------------------------------------------------------
void CScreenRecord::CreateBackWindow(eScreenID id)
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

LTBOOL CScreenRecord::Build()
{
	CreateBackWindow(SCREEN_ID_RECORD);

	// title + description frames
	m_pFrmTitle	= AddFrame("TitleFramePos", "TitleFrame");
	m_pFrmDesc	= AddFrame("TitleFramePos", "DescFrame");

	// ---- tabs -------------------------------------------------------------
	m_pBtnTab[0] = AddButton(CMD_RECORD_TAB_0, "LTabRecordRt", "LTabRecordN", LTNULL, 0, "LTabRecordC");
	m_pBtnTab[1] = AddButton(CMD_RECORD_TAB_1, "LTabTrophyRt", "LTabTrophyN", LTNULL, 0, "LTabTrophyC");
	m_pBtnTab[2] = AddButton(CMD_RECORD_TAB_2, "LTabRewardRt", "LTabRewardN", LTNULL, 0, "LTabRewardC");
	// 4th slot uses the premium "ex" tab art; switch the tag pair to
	// LTabSummaryExRt / LTabSummaryExN / LTabSummaryExC when premium tabs
	// are enabled.
	m_pBtnTab[3] = AddButton(CMD_RECORD_TAB_3, "LTabRecordExRt", "LTabRecordExN", LTNULL, 0, "LTabRecordExC");

	for (int i = 0; i < RECORD_NUM_TABS; i++)
	{
		if (m_pBtnTab[i])
			m_pBtnTab[i]->SetCheck(i == 0);
	}

	// ---- top buttons ------------------------------------------------------
	m_pBtnExit	= AddButton(CMD_RECORD_EXIT,   "TBtnExitRt",   "TBtnExitN",   "TBtnExitH",   0, "TBtnExitC");
	m_pBtnFind	= AddButton(CMD_RECORD_FIND,   "TBtnFindRt",   "TBtnFindN",   "TBtnFindH",   0, "TBtnFindC");
	m_pBtnStepUp	= AddButton(CMD_RECORD_STEPUP, "TBtnStepUpRt", "BtnStepUpN",  "BtnStepUpH",  0, "BtnStepUpC");

	// ---- step medals 0..6 -------------------------------------------------
	char szRt[32], szN[32], szC[32], szH[32];

	for (int i = 0; i < RECORD_NUM_STEPS; i++)
	{
		sprintf(szRt, "StepMedal%dRt", i);
		sprintf(szN,  "StepMedal%dN",  i);
		sprintf(szC,  "StepMedal%dC",  i);
		sprintf(szH,  "StepMedal%dH",  i);

		m_pBtnStepMedal[i] = AddButton(CMD_RECORD_STEP_0 + i, szRt, szN, szH, 0, szC);
		if (m_pBtnStepMedal[i])
			m_pBtnStepMedal[i]->SetParam1(i);
	}

	// ---- step titles + separators ----------------------------------------
	for (int i = 0; i < RECORD_NUM_STEPS; i++)
	{
		sprintf(szRt, "StepTitle%dRt", i);
		sprintf(szN,  "StepTitle%dN",  i);
		m_pFrmStepTitle[i] = AddFrame(szRt, szN);

		sprintf(szN, "StepLine%d", i);
		m_pFrmStepLine[i] = AddFrame("StepLinePos", szN);
	}

	// ---- bars -------------------------------------------------------------
	m_pFrmAchieveBar = AddFrame("AchieveBarRt", "AchieveBarFrame", LTTRUE);
	m_pFrmTrophyBar  = AddFrame("TrophyBarRt",  "TrophyBarFrame",  LTTRUE);

	// ---- scrolls ----------------------------------------------------------
	m_pBtnTreeScroll   = AddDragButton(CMD_RECORD_TREESCROLL, "TreeScrollRt",
						"ScrollHandleN", "ScrollHandleH", LTNULL, "ScrollHandleC");
	m_pBtnRecordScroll = AddDragButton(CMD_RECORD_RECSCROLL, "RecordScrollRt",
						"ScrollHandleN", "ScrollHandleH", LTNULL, "ScrollHandleC");

	if (m_pBtnTreeScroll)
	{
		m_pBtnTreeScroll->SetLockX(LTTRUE);
		m_pBtnTreeScroll->SetLimitY(108, 541);
	}

	if (m_pBtnRecordScroll)
	{
		m_pBtnRecordScroll->SetLockX(LTTRUE);
		m_pBtnRecordScroll->SetLimitY(132, 538);
	}

	ShowTab(0);
	ShowStep(0);

	return LTTRUE;
}

void CScreenRecord::ShowTab(int nTab)
{
	m_nCurTab = nTab;

	for (int i = 0; i < RECORD_NUM_TABS; i++)
	{
		if (m_pBtnTab[i])
			m_pBtnTab[i]->SetCheck(i == nTab);
	}
}

void CScreenRecord::ShowStep(int nStep)
{
	m_nCurStep = nStep;

	for (int i = 0; i < RECORD_NUM_STEPS; i++)
	{
		if (m_pFrmStepTitle[i])
			m_pFrmStepTitle[i]->Show(i == nStep);

		if (m_pFrmStepLine[i])
			m_pFrmStepLine[i]->Show(i == nStep);
	}
}

void CScreenRecord::OnFocus(LTBOOL bFocus)
{
	if (bFocus)
	{
		ShowTab(m_nCurTab);
		ShowStep(m_nCurStep);
	}

	CScreenBase::OnFocus(bFocus);
}

LTBOOL CScreenRecord::Render(HSURFACE hDestSurf)
{
	return CScreenBase::Render(hDestSurf);
}

uint32 CScreenRecord::OnCommand(uint32 dwCommand, uint32 dwParam1, uint32 dwParam2)
{
	switch (dwCommand)
	{
	case CMD_RECORD_EXIT:
		g_pInterfaceMgr->SwitchToScreen(SCREEN_ID_MAIN);
		return 1;

	case CMD_RECORD_FIND:
		return 1;

	case CMD_RECORD_STEPUP:
		return 1;

	case CMD_RECORD_TAB_0:
	case CMD_RECORD_TAB_1:
	case CMD_RECORD_TAB_2:
	case CMD_RECORD_TAB_3:
		ShowTab((int)(dwCommand - CMD_RECORD_TAB_0));
		return 1;
	}

	if (dwCommand >= CMD_RECORD_STEP_0 && dwCommand < CMD_RECORD_STEP_0 + RECORD_NUM_STEPS)
	{
		ShowStep((int)(dwCommand - CMD_RECORD_STEP_0));
		return 1;
	}

	return CScreenBase::OnCommand(dwCommand, dwParam1, dwParam2);
}

void CScreenRecord::Term()
{
	CScreenBase::Term();
}
