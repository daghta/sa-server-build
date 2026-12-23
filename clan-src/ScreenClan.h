#ifndef _SCREEN_CLAN_H_
#define _SCREEN_CLAN_H_

#include "ScreenBase.h"
#include "ScreenCommands.h"

//
// The clan window. It has no entry in the shipped layout tables, so it draws
// its own panel and positions its own controls instead of going through
// CreateBackWindow / the layout tags.
//
#define CMD_CLAN_CLOSE			( CMD_CUSTOM + 1 )

class CSAD3DText;

class CScreenClan : public CScreenBase
{
	public :

		CScreenClan();
		virtual ~CScreenClan();

		LTBOOL		Build();
		void		Term();
		void		OnFocus( LTBOOL bFocus );
		void		Escape();
		LTBOOL		Render( HSURFACE hDestSurf );

	protected :

		uint32		OnCommand( uint32 dwCommand, uint32 dwParam1, uint32 dwParam2 );

		CLTGUIButton*	m_pBtnClose;
		CSAD3DText*		m_pTitle;
		HTEXTURE		m_hBack;
		LTPoly_GT4		m_Poly;
		LTIntPt			m_ptPanel;
};

#endif // _SCREEN_CLAN_H_
