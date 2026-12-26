// ---------------------------------------------------------------------------
//
// MODULE  : HUDVampire.h
//
// PURPOSE : the vampire mode HUD - HP bar, the countdown before the change,
//           and the number of humans and vampires
//
// ---------------------------------------------------------------------------

#ifndef __HUD_VAMPIRE_H
#define __HUD_VAMPIRE_H

#include "HUDItem.h"
#include "LTPoly.h"

class CHUDVampire : public CHUDItem
{
public:
	CHUDVampire();

	virtual LTBOOL	Init();
	virtual void	Term();
	virtual void	Render();
	virtual void	Update() {}
	virtual void	ScreenDimChanged() {}
	virtual void	UpdateLayout();

private:
	void	Quad( LTPoly_GT4 & poly, HTEXTURE hTex,
			  float fX, float fY, float fW, float fH,
			  float fU, float fV, float fUW, float fVH, uint32 nColor );

	// two digits, right aligned in a two digit box, so 5 and 05 line up
	void	Digits2( int nValue, float fBoxX, float fY, float fDigitW, float fDigitH, uint32 nColor );

	void	HPBar( float fX, float fY, float fW, float fH );
	void	CountDown( float fCenterX, float fY, float fDigitW, float fDigitH, float fGap );

	LTBOOL		m_bInitted;
	HTEXTURE	m_hBarHuman;
	HTEXTURE	m_hBarVamp;
	HTEXTURE	m_hDigit[10];
	HTEXTURE	m_hIconHuman;
	HTEXTURE	m_hIconVamp;
	LTPoly_GT4	m_Poly[6];

	float		m_fX;
	float		m_fY;
	float		m_fBarW;
	float		m_fBarH;
	float		m_fDigitH;
	float		m_fGap;
};

#endif
