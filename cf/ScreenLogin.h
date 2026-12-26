// ===========================================================================
//  ScreenLogin.h  -  login screen with an account field and a password field
//
//  Every rectangle comes from the [ScreenLogin] section of LAYOUT.TXT:
//    EdtIDRect / EdtPwRect  -> the two edit boxes
//    BtnLoginRt + BtnLoginN/H/D/C -> the login button
//  Nothing is placed by hand in this file.
// ===========================================================================
#ifndef _SCREEN_LOGIN_H_
#define _SCREEN_LOGIN_H_

#include "ScreenBase.h"
#include "LayoutMgr.h"

class CLTGUIEditBox;

class CScreenLogin : public CScreenBase
{
public:
	CScreenLogin();
	virtual ~CScreenLogin();

	virtual LTBOOL	Init(int nScreenID);
	virtual LTBOOL	Build();
	virtual void	Term();
	virtual void	OnFocus(LTBOOL bFocus);
	virtual uint32	OnCommand(uint32 dwCommand, uint32 dwParam1, uint32 dwParam2);

private:
	void			CreateBackWindow(eScreenID id);

	CLTGUIEditBox*	m_pEditID;
	CLTGUIEditBox*	m_pEditPw;
	CLTGUIButton*	m_pBtnLogin;
	CLTGUIButton*	m_pBtnCancel;
};

extern CScreenLogin* g_pScreenLogin;

#endif // _SCREEN_LOGIN_H_
