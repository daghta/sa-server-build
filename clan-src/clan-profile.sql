/* ============================================================
   Clan profile read.
   One row of text for the client: every field the profile window
   shows, from the tables the game already fills.
   Fields, in order, separated by '|':
     nick, level_no, level_name, exp, money,
     kill, death, head_kill, head_death, win, lose, draw,
     max_kill, rank,
     char_a_model, char_a_head, char_a_body,
     char_b_model, char_b_head, char_b_body,
     equip1 .. equip6
   ============================================================ */
IF OBJECT_ID('dbo.SP_GS_CLAN_PROFILE_R', 'P') IS NOT NULL
	DROP PROCEDURE [dbo].[SP_GS_CLAN_PROFILE_R]
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_PROFILE_R]
(
	@i_user_no     varchar(20),
	@o_result_str  varchar(2000) OUTPUT,
	@o_sp_rtn      int OUTPUT
)
AS
BEGIN
	SET @o_sp_rtn      = -1
	SET @o_result_str  = ''

	IF @i_user_no IS NULL OR Len(@i_user_no) < 1
	BEGIN
		SET @o_sp_rtn = -1
		RETURN
	END

	SELECT	@o_result_str =
			IsNull(U.user_nick, '') + '|' +
			CAST(IsNull(R.level_no, 0) AS varchar(10)) + '|' +
			IsNull(R.level_name, '') + '|' +
			CAST(IsNull(R.user_exp, 0) AS varchar(20)) + '|' +
			CAST(IsNull(R.user_money, 0) AS varchar(20)) + '|' +
			CAST(IsNull(R.kill_cnt, 0) AS varchar(10)) + '|' +
			CAST(IsNull(R.death_cnt, 0) AS varchar(10)) + '|' +
			CAST(IsNull(R.h_kill_cnt, 0) AS varchar(10)) + '|' +
			CAST(IsNull(R.h_death_cnt, 0) AS varchar(10)) + '|' +
			CAST(IsNull(R.win_cnt, 0) AS varchar(10)) + '|' +
			CAST(IsNull(R.lose_cnt, 0) AS varchar(10)) + '|' +
			CAST(IsNull(R.draw_cnt, 0) AS varchar(10)) + '|' +
			CAST(IsNull(R.max_kill_cnt, 0) AS varchar(10)) + '|' +
			CAST(IsNull(R.user_rank, 0) AS varchar(10)) + '|' +
			CAST(IsNull(C.a_model_id, 0) AS varchar(10)) + '|' +
			CAST(IsNull(C.a_headskin_id, 0) AS varchar(10)) + '|' +
			CAST(IsNull(C.a_bodyskin_id, 0) AS varchar(10)) + '|' +
			CAST(IsNull(C.b_model_id, 0) AS varchar(10)) + '|' +
			CAST(IsNull(C.b_headskin_id, 0) AS varchar(10)) + '|' +
			CAST(IsNull(C.b_bodyskin_id, 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no AND slot_no = 1), 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no AND slot_no = 2), 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no AND slot_no = 3), 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no AND slot_no = 4), 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no AND slot_no = 5), 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no AND slot_no = 6), 0) AS varchar(10))
	FROM	MB_USR U WITH(NOLOCK)
	LEFT JOIN GM_RESULT R    WITH(NOLOCK) ON R.user_no = U.user_no
	LEFT JOIN GM_CHARACTER C WITH(NOLOCK) ON C.user_no = U.user_no
	WHERE	U.user_no = @i_user_no

	IF @o_result_str IS NULL OR Len(@o_result_str) < 1
	BEGIN
		SET @o_result_str = ''
		SET @o_sp_rtn     = -2
		RETURN
	END

	SET @o_sp_rtn = 0
	RETURN
END
GO
