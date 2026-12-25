#include "StdAfx.h"

#include "./BigHead.h"
#include "./CharacterFX.h"
#include "./GameClientShell.h"
#include "./SFXMgr.h"
#include "./GameDocument.h"
#include "./MissionMgr.h"

#include "CommonUtilities.h"
#include "ClientServerShared.h"
#include "ModelButeMgr.h"
#include "iltmodel.h"

// ---------------------------------------------------------------------------
// bighead - client side.
//
// The room is a bighead room when its name says so.  That is the same switch
// the original BIG_FAT_MODE_TEST used (ScreenMain checked the channel name),
// and it keeps the mode off in every other room without touching the shared
// room option.  When the server grows a real room option, IsActive() is the
// one function that changes.
// ---------------------------------------------------------------------------

// Head size per level.  Level 0 is untouched.  Positive levels grow, negative
// levels shrink, both linearly, so the nine levels are nine sizes.
#define BIGHEAD_SCALE_UP		0.25f	// +1 .. +3  ->  1.25 / 1.50 / 1.75
#define BIGHEAD_SCALE_DOWN		0.05f	// -1 .. -5  ->  0.95 .. 0.75

CBigHeadState *
CBigHeadState::Get()
{
	static CBigHeadState s_State;
	return &s_State;
}

CBigHeadState::CBigHeadState()
{
	m_nRound		= -1;
	m_bRoundKnown	= false;

	for( int i = 0; i < MAX_PLAYERS; ++ i )
	{
		m_aHooked[ i ].hObject	= LTNULL;
		m_aHooked[ i ].nPlayer	= -1;
	}
	Reset();
}

bool
CBigHeadState::IsActive()
{
	const char * pName = g_GameDoc.GetChannelName();
	if( pName == LTNULL || pName[ 0 ] == 0 )
	{
		return false;
	}

	for( const char * p = pName; *p != 0; ++ p )
	{
		if( ( p[ 0 ] == 'b' || p[ 0 ] == 'B' ) &&
			( p[ 1 ] == 'i' || p[ 1 ] == 'I' ) &&
			( p[ 2 ] == 'g' || p[ 2 ] == 'G' ) &&
			( p[ 3 ] == 'h' || p[ 3 ] == 'H' ) &&
			( p[ 4 ] == 'e' || p[ 4 ] == 'E' ) &&
			( p[ 5 ] == 'a' || p[ 5 ] == 'A' ) &&
			( p[ 6 ] == 'd' || p[ 6 ] == 'D' ) )
		{
			return true;
		}
	}
	return false;
}

void
CBigHeadState::Reset()
{
	for( int i = 0; i < MAX_PLAYERS; ++ i )
	{
		ResetPlayer( i );
		Unhook( i );
	}
}

void
CBigHeadState::ResetPlayer( int nPlayer )
{
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return;
	}
	m_nLevel[ nPlayer ]	= 0;
	m_nReach[ nPlayer ]	= 0;
}

void
CBigHeadState::OnKill( int nKiller, int nVictim, HOBJECT hKillerObj, HOBJECT hVictimObj )
{
	if( LTFALSE == IsActive() )
	{
		return;
	}
	if( nKiller < 0 || nKiller >= MAX_PLAYERS || nVictim < 0 || nVictim >= MAX_PLAYERS )
	{
		return;
	}

	// a new round starts everyone at 0 again.  This is the only resync the
	// client does; between rounds the level is derived from the same kills
	// every other client receives.
	const int nRound = (int)g_pMissionMgr->GetCurrentRound();
	if( m_bRoundKnown == false || nRound != m_nRound )
	{
		Reset();
		m_nRound		= nRound;
		m_bRoundKnown	= true;
	}

	if( nKiller == nVictim )
	{
		// suicide: the victim drops a level, nobody climbs
		if( m_nLevel[ nVictim ] > LEVEL_MIN )
		{
			-- m_nLevel[ nVictim ];
		}
		EnsureHooked( hVictimObj, nVictim );
		return;
	}

	// killer up by one, but a killer coming from a negative level lands on 1
	int nLevel = m_nLevel[ nKiller ];
	if( nLevel < 0 )
	{
		nLevel = 1;
	}
	else if( nLevel < LEVEL_MAX )
	{
		++ nLevel;
	}
	m_nLevel[ nKiller ] = nLevel;

	if( nLevel >= REACH_LEVEL )
	{
		++ m_nReach[ nKiller ];
	}

	// victim down by one, floored at the minimum
	if( m_nLevel[ nVictim ] > LEVEL_MIN )
	{
		-- m_nLevel[ nVictim ];
	}

	// the head has to grow on the kill, not on the next respawn.  The scale is
	// read by the node callback every frame, so updating the level is enough;
	// hooking is only needed the first time we see this character object.
	EnsureHooked( hKillerObj, nKiller );
	EnsureHooked( hVictimObj, nVictim );
}

int
CBigHeadState::GetLevel( int nPlayer ) const
{
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return 0;
	}
	return m_nLevel[ nPlayer ];
}

uint32
CBigHeadState::GetReach( int nPlayer ) const
{
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return 0;
	}
	return m_nReach[ nPlayer ];
}

float
CBigHeadState::GetScale( int nPlayer ) const
{
	const int nLevel = GetLevel( nPlayer );
	if( nLevel > 0 )
	{
		return 1.0f + ( BIGHEAD_SCALE_UP * (float)nLevel );
	}
	if( nLevel < 0 )
	{
		return 1.0f + ( BIGHEAD_SCALE_DOWN * (float)nLevel );
	}
	return 1.0f;
}

int
CBigHeadState::FindSlot( HOBJECT hObject ) const
{
	if( hObject == LTNULL )
	{
		return -1;
	}
	for( int i = 0; i < MAX_PLAYERS; ++ i )
	{
		if( m_aHooked[ i ].hObject == hObject )
		{
			return i;
		}
	}
	return -1;
}

float
CBigHeadState::GetScaleForObject( HOBJECT hObject )
{
	if( LTFALSE == IsActive() )
	{
		return 1.0f;
	}

	const int iSlot = FindSlot( hObject );
	if( iSlot < 0 )
	{
		return 1.0f;
	}
	return GetScale( m_aHooked[ iSlot ].nPlayer );
}

void
CBigHeadState::Unhook( int iSlot )
{
	if( iSlot < 0 || iSlot >= MAX_PLAYERS )
	{
		return;
	}
	if( m_aHooked[ iSlot ].hObject != LTNULL && g_pModelLT != LTNULL )
	{
		g_pModelLT->RemoveNodeControlFn( m_aHooked[ iSlot ].hObject,
										CBigHeadState::NodeControlFn, this );
	}
	m_aHooked[ iSlot ].hObject	= LTNULL;
	m_aHooked[ iSlot ].nPlayer	= -1;
}

void
CBigHeadState::EnsureHooked( HOBJECT hObject, int nPlayer )
{
	if( hObject == LTNULL || g_pModelLT == LTNULL )
	{
		return;
	}
	if( nPlayer < 0 || nPlayer >= MAX_PLAYERS )
	{
		return;
	}

	const int iExisting = FindSlot( hObject );
	if( iExisting >= 0 )
	{
		m_aHooked[ iExisting ].nPlayer = nPlayer;
		return;
	}

	// the same player got a new object (respawn): drop the old handle first
	for( int i = 0; i < MAX_PLAYERS; ++ i )
	{
		if( m_aHooked[ i ].nPlayer == nPlayer )
		{
			Unhook( i );
			break;
		}
	}

	// find the head node from the model's own skeleton, so the name comes from
	// the data and not from a hard coded string
	CCharacterFX * pFX = g_pGameClientShell->GetSFXMgr()->GetCharacterFX( hObject );
	if( pFX == LTNULL )
	{
		return;
	}

	const ModelSkeleton eSkeleton = pFX->GetModelSkeleton();
	if( eSkeleton == eModelSkeletonInvalid )
	{
		return;
	}

	const int cNodes = g_pModelButeMgr->GetSkeletonNumNodes( eSkeleton );
	for( int iNode = 0; iNode < cNodes; ++ iNode )
	{
		const ModelNode eNode = (ModelNode)iNode;
		if( HL_HEAD != g_pModelButeMgr->GetSkeletonNodeLocation( eSkeleton, eNode ) )
		{
			continue;
		}

		const char * pszNode = g_pModelButeMgr->GetSkeletonNodeName( eSkeleton, eNode );
		if( pszNode == LTNULL )
		{
			break;
		}

		HMODELNODE hNode = INVALID_MODEL_NODE;
		if( g_pModelLT->GetNode( hObject, const_cast< char * >( pszNode ), hNode ) != LT_OK )
		{
			break;
		}

		if( g_pModelLT->AddNodeControlFn( hObject, hNode,
										  CBigHeadState::NodeControlFn, this ) != LT_OK )
		{
			break;
		}

		for( int i = 0; i < MAX_PLAYERS; ++ i )
		{
			if( m_aHooked[ i ].hObject == LTNULL )
			{
				m_aHooked[ i ].hObject	= hObject;
				m_aHooked[ i ].nPlayer	= nPlayer;
				return;
			}
		}
		break;
	}
}

void
CBigHeadState::NodeControlFn( const NodeControlData & data, void * pUserData )
{
	CBigHeadState * pThis = (CBigHeadState *)pUserData;

	if( pThis == LTNULL || data.m_pNodeTransform == LTNULL )
	{
		return;
	}

	const float fScale = pThis->GetScaleForObject( data.m_hModel );
	if( fScale > 0.999f && fScale < 1.001f )
	{
		return;
	}

	// Scale the head about its own origin: translate the origin to zero, scale,
	// translate back, then fold in the node's existing transform.  Same shape as
	// the body lean in PlayerLean.cpp, with a scale where that one has a
	// rotation.  Because the pivot does not move, the head grows out of the
	// neck instead of sinking into the shoulders.
	LTVector vPivot;
	data.m_pNodeTransform->GetTranslation( vPivot );

	LTMatrix mToOrigin, mScale, mBack, mResult;

	mToOrigin.Identity();
	mToOrigin.m[0][3] = -vPivot.x;
	mToOrigin.m[1][3] = -vPivot.y;
	mToOrigin.m[2][3] = -vPivot.z;

	mScale.Identity();
	mScale.m[0][0] = fScale;
	mScale.m[1][1] = fScale;
	mScale.m[2][2] = fScale;

	mBack.Identity();
	mBack.m[0][3] = vPivot.x;
	mBack.m[1][3] = vPivot.y;
	mBack.m[2][3] = vPivot.z;

	mResult = mToOrigin * mScale * mBack * ( *data.m_pNodeTransform );

	*data.m_pNodeTransform = mResult;
}
