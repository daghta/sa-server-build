#include "StdAfx.h"

#include "./Stock.h"

namespace LogicObject {		namespace Player {

Stock::Stock()
{
	m_strNick[ 0 ]			= '\0';
	m_strClan[ 0 ]			= '\0';
	m_nUserType			= 0;
}

void
Stock::SetNick( const char * i_strNick )
{
	for( int i = 0; i < TYPE::s_nUserNick; i++ )
	{
		m_strNick[ i ]		= i_strNick[ i ];
		if( m_strNick[ i ] == '\0' )
		{
			break;
		}
	}
	m_strNick[ TYPE::s_nUserNick - 1 ] = '\0';
}

const char *
Stock::GetNick() const
{
	return m_strNick;
}

void
Stock::SetClan( const char * i_strClan )
{
	for( int i = 0; i < TYPE::s_nClan; i++ )
	{
		m_strClan[ i ]		= i_strClan[ i ];
		if( m_strClan[ i ] == '\0' )
		{
			break;
		}
	}
	m_strClan[ TYPE::s_nClan - 1 ] = '\0';
}

const char *
Stock::GetClan() const
{
	return m_strClan;
}

} /* Player */				} /* LogicObject */