#ifndef _SCREEN_MEDAL_H_
#define _SCREEN_MEDAL_H_

#include "ScreenBase.h"
#include "ScreenCommands.h"

#define CMD_MEDAL_OK			( CMD_CUSTOM + 40 )
#define CMD_MEDAL_TAB_INFO		( CMD_CUSTOM + 41 )
#define CMD_MEDAL_TAB_EQUIP		( CMD_CUSTOM + 42 )
#define CMD_MEDAL_TAB_MEDAL		( CMD_CUSTOM + 43 )

#define MEDAL_TREE_ROWS			22
#define MEDAL_PROGRESS_ROWS		10
#define MEDAL_GRID_ROWS			4
#define MEDAL_GRID_COLS			7
#define MEDAL_BADGE_ROWS		4
#define MEDAL_TEXT_ROWS			64

class CSAD3DText;

class CScreenMedal : public CScreenBase
{
	public :

		CScreenMedal();
		virtual ~CScreenMedal();

		LTBOOL		Build();
		void		Term();
		void		OnFocus( LTBOOL bFocus );
		void		Escape();
		LTBOOL		Render( HSURFACE hDestSurf );

	protected :

		uint32		OnCommand( uint32 dwCommand, uint32 dwParam1, uint32 dwParam2 );

		void		LoadTexture( int nTex, const char * szName );
		void		DrawTex( int nTex, int sx, int sy, int sw, int sh,
						 int dx, int dy, int dw, int dh, uint32 argb );
		void		DrawPanel( int x, int y, int w, int h, uint32 argb );
		void		DrawFill( int x, int y, int w, int h, uint32 argb );

		CLTGUIButton*	m_pBtnOK;
		CSAD3DText*		m_pText[ MEDAL_TEXT_ROWS ];
		HTEXTURE		m_hTex[ 96 ];
		uint32			m_nTexW[ 96 ];
		uint32			m_nTexH[ 96 ];
		LTPoly_GT4		m_PolyQuad;
		int				m_nTab;
};

extern CScreenMedal*	g_pScreenMedal;

#endif // _SCREEN_MEDAL_H_
