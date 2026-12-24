#ifndef _SCREEN_CLAN_H_
#define _SCREEN_CLAN_H_

#include "ScreenBase.h"
#include "ScreenCommands.h"

#define CMD_CLAN_CLOSE			( CMD_CUSTOM + 1 )
#define CMD_CLAN_REFRESH		( CMD_CUSTOM + 2 )
#define CMD_CLAN_APP_PREV		( CMD_CUSTOM + 3 )
#define CMD_CLAN_APP_NEXT		( CMD_CUSTOM + 4 )
#define CMD_CLAN_APPROVE		( CMD_CUSTOM + 5 )
#define CMD_CLAN_REJECT			( CMD_CUSTOM + 6 )
#define CMD_CLAN_CHAT			( CMD_CUSTOM + 7 )
#define CMD_CLAN_CHAT_SEND		( CMD_CUSTOM + 8 )
#define CMD_CLAN_NOTICE			( CMD_CUSTOM + 9 )
#define CMD_CLAN_NOTICE_EDIT	( CMD_CUSTOM + 10 )

#define CLAN_MAX_MEMBER_ROWS	12
#define CLAN_MAX_APPLY_ROWS		6
#define CLAN_INFO_LINES			5
#define CLAN_MAX_CHAT_ROWS		5
#define CLAN_CHAT_LINE_LEN		96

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

		void		SetInfo( const char * i_pTable );
		void		SetMembers( const char * i_pTable );
		void		SetResult( unsigned char i_byResult );
		void		SetApplications( const char * i_pTable );
		void		AddChatLine( const char * i_pNick, const char * i_pText );
		void		EndEdit();

	protected :

		uint32		OnCommand( uint32 dwCommand, uint32 dwParam1, uint32 dwParam2 );

		CLTGUIButton*	m_pBtnClose;
		CLTGUIButton*	m_pBtnRefresh;
		CLTGUIButton*	m_pBtnPrev;
		CLTGUIButton*	m_pBtnNext;
		CLTGUIButton*	m_pBtnApprove;
		CLTGUIButton*	m_pBtnReject;
		CLTGUIButton*	m_pBtnChat;
		CLTGUIButton*	m_pBtnNotice;
		CLTGUIEditBox*	m_pEditChat;
		CLTGUIEditBox*	m_pEditNotice;
		CSAD3DText*		m_pChat[ CLAN_MAX_CHAT_ROWS ];
		CSAD3DText*		m_pTitle;
		CSAD3DText*		m_pInfo[ CLAN_INFO_LINES ];
		CSAD3DText*		m_pMember[ CLAN_MAX_MEMBER_ROWS ];
		CSAD3DText*		m_pApply[ CLAN_MAX_APPLY_ROWS ];
		HTEXTURE		m_hBack;
		LTPoly_GT4		m_Poly;
		LTIntPt			m_ptPanel;

		bool			m_bHaveClan;
		char			m_szClanName[ 32 ];
		char			m_szLeader[ 32 ];
		char			m_szNotice[ 200 ];
		int				m_nMaxMember;
		int				m_nMyRank;
		int				m_nMemberCount;
		int				m_nApplyCount;
		int				m_nApplySel;
		char			m_szApplyUserNo[ CLAN_MAX_APPLY_ROWS ][ 20 ];
		char			m_szChat[ CLAN_MAX_CHAT_ROWS ][ CLAN_CHAT_LINE_LEN ];
		int				m_nChatCount;
		bool			m_bEditing;
};

extern CScreenClan*	g_pScreenClan;

#endif // _SCREEN_CLAN_H_
