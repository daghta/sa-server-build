// ===========================================================================
//  ScreenLogin.h  -  login / loading screen (revo layout)
//
//  Every rectangle and texture tag lives in the [ScreenLogin] section of
//  Game\SA_SCRIPTS\LAYOUT.TXT.  Nothing is hard coded here: the screen only
//  names tags.
//
//  This screen owns the way into the game:
//    Login  -> sends the login request and goes to the main screen
//    Logout -> shuts the client down
// ===========================================================================

#ifndef _SCREEN_LOGIN_H_
#define _SCREEN_LOGIN_H_

#include "ScreenBase.h"
#include "LayoutMgr.h"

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

	CLTGUIButton*	m_pBtnLogin;
	CLTGUIButton*	m_pBtnCancel;
};

extern CScreenLogin* g_pScreenLogin;

#endif // _SCREEN_LOGIN_H_
