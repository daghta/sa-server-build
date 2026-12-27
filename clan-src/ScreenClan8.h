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
#define CMD_CLAN_CREATE			( CMD_CUSTOM + 11 )
#define CMD_CLAN_CREATE_NAME	( CMD_CUSTOM + 12 )
#define CMD_CLAN_SEARCH			( CMD_CUSTOM + 13 )
#define CMD_CLAN_APPLY			( CMD_CUSTOM + 14 )
#define CMD_CLAN_LIST_PREV		( CMD_CUSTOM + 15 )
#define CMD_CLAN_LIST_NEXT		( CMD_CUSTOM + 16 )
#define CMD_CLAN_MEMBER_PREV	( CMD_CUSTOM + 17 )
#define CMD_CLAN_MEMBER_NEXT	( CMD_CUSTOM + 18 )

//
// Rows on screen, and rows the window can hold. The server sends the whole
// list, split into frames that fit the packet budget, so the window keeps the
// full list and shows one screen of it at a time.
//
#define CLAN_MAX_MEMBER_ROWS	12
#define CLAN_MEMBER_CAPACITY	50
#define CLAN_MAX_APPLY_ROWS		6
#define CLAN_APPLY_CAPACITY		64
#define CLAN_INFO_LINES			5
#define CLAN_MAX_CHAT_ROWS		5
#define CLAN_CHAT_LINE_LEN		96
#define CLAN_MAX_LIST_ROWS		6
#define CLAN_LIST_CAPACITY		64
#define CLAN_PROFILE_LINES		14
#define CLAN_LIST_NAME_LEN		24
#define CLAN_NICK_LEN			24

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
		void		SetClanList( const char * i_pTable );
		void		SetProfile( const char * i_pTable );
		void		UpdateButtons();
		virtual LTBOOL	OnLButtonDown( int x, int y );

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
		CLTGUIButton*	m_pBtnCreate;
		CLTGUIButton*	m_pBtnSearch;
		CLTGUIButton*	m_pBtnApply;
		CLTGUIButton*	m_pBtnListPrev;
		CLTGUIButton*	m_pBtnListNext;
		CLTGUIButton*	m_pBtnMemPrev;
		CLTGUIButton*	m_pBtnMemNext;
		CLTGUIEditBox*	m_pEditChat;
		CLTGUIEditBox*	m_pEditNotice;
		CLTGUIEditBox*	m_pEditName;
		CSAD3DText*		m_pList[ CLAN_MAX_LIST_ROWS ];
		CSAD3DText*		m_pProfile[ CLAN_PROFILE_LINES ];
		HTEXTURE		m_hSlotTex[ 6 ];
		LTPoly_GT4		m_PolySlot[ 6 ];
		int				m_nSlotCode[ 6 ];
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
		int				m_nMemberTotal;
		int				m_nMemberStart;
		int				m_nApplyCount;
		int				m_nApplyTotal;
		int				m_nApplyStart;
		int				m_nApplySel;
		char			m_szApplyUserNo[ CLAN_APPLY_CAPACITY ][ 20 ];
		char			m_szApplyNick[ CLAN_APPLY_CAPACITY ][ CLAN_NICK_LEN ];
		char			m_szChat[ CLAN_MAX_CHAT_ROWS ][ CLAN_CHAT_LINE_LEN ];
		char			m_szListName[ CLAN_LIST_CAPACITY ][ CLAN_LIST_NAME_LEN ];
		int				m_nListNo[ CLAN_LIST_CAPACITY ];
		int				m_nListMembers[ CLAN_LIST_CAPACITY ];
		int				m_nListMax[ CLAN_LIST_CAPACITY ];
		int				m_nListCount;
		int				m_nListTotal;
		int				m_nListStart;
		int				m_nListSel;
		char			m_szMemberUserNo[ CLAN_MEMBER_CAPACITY ][ 20 ];
		char			m_szMemberNick[ CLAN_MEMBER_CAPACITY ][ CLAN_NICK_LEN ];
		int				m_nMemberRank[ CLAN_MEMBER_CAPACITY ];
		bool			m_bProfileOpen;
		char			m_szPfNick[ 40 ];
		char			m_szPfLevelName[ 24 ];
		__int64			m_llPfExp;
		__int64			m_llPfMoney;
		int				m_nPfLevel;
		int				m_nPfRank;
		int				m_nPfKill;
		int				m_nPfDeath;
		int				m_nPfHKill;
		int				m_nPfHDeath;
		int				m_nPfWin;
		int				m_nPfLose;
		int				m_nPfDraw;
		int				m_nPfMaxKill;
		int				m_nPfCharA[ 3 ];
		int				m_nPfCharB[ 3 ];
		int				m_nPfEquip[ 6 ];
		int				m_nChatCount;
		bool			m_bEditing;
};

extern CScreenClan*	g_pScreenClan;

#endif // _SCREEN_CLAN_H_
