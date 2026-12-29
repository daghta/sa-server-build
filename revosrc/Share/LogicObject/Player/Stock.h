#pragma once

#include "./Type.h"

namespace LogicObject {		namespace Player {

struct Stock //角色的称呼和级别
{
	typedef					::LogicObject::Player::Type
							TYPE;

							Stock();

	void					SetNick( const char * i_strNick );
	const char *			GetNick() const;

	void					SetClan( const char * i_strClan );
	const char *			GetClan() const;

	unsigned char			m_byGrade;
	int						m_nUserType;

private:
	char					m_strNick[ TYPE::s_nUserNick ];
	char					m_strClan[ TYPE::s_nClan ];
};

} /* Player */				} /* LogicObject */