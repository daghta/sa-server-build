// ===========================================================================
//  ScreenRecord.h  -  merit / record screen (revo layout)
//
//  Every rectangle and texture tag used by this screen lives in the
//  [ScreenRecord] section of  Game\SA_SCRIPTS\LAYOUT.TXT  (see the
//  LAYOUT-ScreenRecord-section.txt that ships with this file).
//  Nothing is hard coded here: the screen only names tags.
// ===========================================================================

#ifndef _SCREEN_RECORD_H_
#define _SCREEN_RECORD_H_

#include "ScreenBase.h"
#include "LayoutMgr.h"

#define RECORD_NUM_TABS		4
#define RECORD_NUM_STEPS	7

class CScreenRecord : public CScreenBase
{
public:
	CScreenRecord();
	virtual ~CScreenRecord();

	virtual LTBOOL	Init(int nScreenID);
	virtual LTBOOL	Build();
	virtual void	Term();
	virtual void	OnFocus(LTBOOL bFocus);
	virtual LTBOOL	Render(HSURFACE hDestSurf);
	virtual uint32	OnCommand(uint32 dwCommand, uint32 dwParam1, uint32 dwParam2);

	// data hooks - filled by the game when the screen opens
	void			SetStep(int nStep)			{ m_nCurStep = nStep; }
	int				GetStep()					{ return m_nCurStep; }
	void			SetTab(int nTab)			{ m_nCurTab = nTab; }
	int				GetTab()					{ return m_nCurTab; }

private:
	void			CreateBackWindow(eScreenID id);
	void			ShowTab(int nTab);
	void			ShowStep(int nStep);

	CLTGUIFrame*	m_pFrmTitle;
	CLTGUIFrame*	m_pFrmDesc;

	CLTGUIButton*	m_pBtnTab[RECORD_NUM_TABS];
	CLTGUIButton*	m_pBtnExit;
	CLTGUIButton*	m_pBtnFind;
	CLTGUIButton*	m_pBtnStepUp;

	CLTGUIButton*	m_pBtnStepMedal[RECORD_NUM_STEPS];
	CLTGUIFrame*	m_pFrmStepTitle[RECORD_NUM_STEPS];
	CLTGUIFrame*	m_pFrmStepLine[RECORD_NUM_STEPS];

	CLTGUIFrame*	m_pFrmAchieveBar;
	CLTGUIFrame*	m_pFrmTrophyBar;

	CLTGUIDragButton* m_pBtnTreeScroll;
	CLTGUIDragButton* m_pBtnRecordScroll;

	int				m_nCurTab;
	int				m_nCurStep;
};

extern CScreenRecord* g_pScreenRecord;

#endif // _SCREEN_RECORD_H_
