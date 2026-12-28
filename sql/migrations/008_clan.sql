-- 008_clan.sql - the clan tables and their procedures, from clan-src/clan3.sql
-- and clan-src/clan-profile.sql, in one migration so the harness database has them.
--
-- The joins onto MB_USR carry COLLATE DATABASE_DEFAULT on the MB_USR side:
-- the 2009 schema's MB_USR.user_no is Korean_Wansung_CI_AS and this database's
-- default is not, so without it the procedures fail to compile with Msg 468.

/* ============================================================
   Sudden Attack 2009 - clan system, stage 1
   Additive only. Nothing here touches MB_USR, GM_CHARACTER,
   GM_INVEN or the shop tables.
   Convention: every procedure returns
     @o_sp_rtn     int          0 = ok, negative = reason
     @o_result_str varchar(8000) rows separated by CHAR(13),
                                 fields separated by '|'
   which is what the server reads with ReadRawString and parses
   with ITable, the same way SP_GS_GM_LEVEL_R works.
   ============================================================ */

IF OBJECT_ID('dbo.CLAN', 'U') IS NULL
CREATE TABLE [dbo].[CLAN](
	[clan_no]      [int] IDENTITY(1,1) NOT NULL,
	[clan_name]    [nvarchar](20) NOT NULL,
	[leader_no]    [varchar](14) NOT NULL,
	[clan_notice]  [nvarchar](200) NULL,
	[mark_index]   [int] NOT NULL CONSTRAINT [DF_CLAN_mark] DEFAULT (0),
	[max_member]   [int] NOT NULL CONSTRAINT [DF_CLAN_max] DEFAULT (50),
	[create_time]  [datetime] NOT NULL CONSTRAINT [DF_CLAN_time] DEFAULT (GETDATE()),
 CONSTRAINT [PK_CLAN] PRIMARY KEY CLUSTERED ([clan_no] ASC)
) ON [PRIMARY]
GO

--
-- The four numbers the client carries for a clan mark (two background ids, two
-- emblem ids) and the clan effect. Additive and guarded, so this migration can
-- run again on a database that already has them, and nothing here changes the
-- columns the earlier work relies on.
--
IF COL_LENGTH('dbo.CLAN', 'mark_back_id') IS NULL
	ALTER TABLE [dbo].[CLAN] ADD [mark_back_id] [int] NOT NULL CONSTRAINT [DF_CLAN_markback] DEFAULT (0)
GO
IF COL_LENGTH('dbo.CLAN', 'emblem_id') IS NULL
	ALTER TABLE [dbo].[CLAN] ADD [emblem_id] [int] NOT NULL CONSTRAINT [DF_CLAN_emblem] DEFAULT (0)
GO
IF COL_LENGTH('dbo.CLAN', 'effect_id') IS NULL
	ALTER TABLE [dbo].[CLAN] ADD [effect_id] [int] NOT NULL CONSTRAINT [DF_CLAN_effect] DEFAULT (0)
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UQ_CLAN_name')
CREATE UNIQUE NONCLUSTERED INDEX [UQ_CLAN_name] ON [dbo].[CLAN]([clan_name] ASC) ON [PRIMARY]
GO

IF OBJECT_ID('dbo.CLAN_MEMBER', 'U') IS NULL
CREATE TABLE [dbo].[CLAN_MEMBER](
	[user_no]    [varchar](14) NOT NULL,
	[clan_no]    [int] NOT NULL,
	[clan_rank]  [int] NOT NULL CONSTRAINT [DF_CM_rank] DEFAULT (4),
	[join_time]  [datetime] NOT NULL CONSTRAINT [DF_CM_time] DEFAULT (GETDATE()),
 CONSTRAINT [PK_CLAN_MEMBER] PRIMARY KEY CLUSTERED ([user_no] ASC)
) ON [PRIMARY]
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_CLAN_MEMBER_clan')
CREATE NONCLUSTERED INDEX [IX_CLAN_MEMBER_clan] ON [dbo].[CLAN_MEMBER]([clan_no] ASC) ON [PRIMARY]
GO

IF OBJECT_ID('dbo.CLAN_APPLY', 'U') IS NULL
CREATE TABLE [dbo].[CLAN_APPLY](
	[user_no]    [varchar](14) NOT NULL,
	[clan_no]    [int] NOT NULL,
	[apply_time] [datetime] NOT NULL CONSTRAINT [DF_CA_time] DEFAULT (GETDATE()),
 CONSTRAINT [PK_CLAN_APPLY] PRIMARY KEY CLUSTERED ([user_no] ASC)
) ON [PRIMARY]
GO

/* ranks: 0 master, 1 vice master, 2 officer, 3 active member, 4 member */

IF OBJECT_ID('dbo.SP_GS_CLAN_C', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_C]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_C]
	@i_user_no   varchar(14),
	@i_name      nvarchar(20),
	@i_max       int,
	@i_cost      bigint,
	@i_min_level int = 0,
	@o_clan_no   int OUTPUT,
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET XACT_ABORT ON
	SET @o_sp_rtn = -1
	SET @o_clan_no = 0
	SET @o_result_str = ''

	BEGIN TRY
		BEGIN TRANSACTION

		/* serialise create attempts for this user: a racing call waits here
		   and then sees the member row, so the cost can only be taken once */
		IF EXISTS (SELECT 1 FROM CLAN_MEMBER WITH (UPDLOCK, HOLDLOCK) WHERE user_no = @i_user_no)
		BEGIN
			ROLLBACK TRANSACTION
			SET @o_sp_rtn = -2
			RETURN
		END

		DECLARE @v_money bigint, @v_level int
		SELECT @v_money = user_money, @v_level = ISNULL(level_no, 0)
		FROM GM_RESULT WITH (UPDLOCK, HOLDLOCK)
		WHERE user_no = @i_user_no

		IF @v_money IS NULL
		BEGIN
			ROLLBACK TRANSACTION
			SET @o_sp_rtn = -1
			RETURN
		END

		/* rank gate: @i_min_level = 0 turns it off (production default) */
		IF @i_min_level > 0 AND @v_level < @i_min_level
		BEGIN
			ROLLBACK TRANSACTION
			SET @o_sp_rtn = -7
			RETURN
		END

		IF @v_money < @i_cost
		BEGIN
			ROLLBACK TRANSACTION
			SET @o_sp_rtn = -6
			RETURN
		END

		IF EXISTS (SELECT 1 FROM CLAN WITH (UPDLOCK, HOLDLOCK) WHERE clan_name = @i_name)
		BEGIN
			ROLLBACK TRANSACTION
			SET @o_sp_rtn = -3
			RETURN
		END

		UPDATE GM_RESULT SET user_money = user_money - @i_cost, upt_time = GETDATE()
		WHERE user_no = @i_user_no
		IF @@ROWCOUNT <> 1
		BEGIN
			ROLLBACK TRANSACTION
			SET @o_sp_rtn = -1
			RETURN
		END

		INSERT INTO CLAN (clan_name, leader_no, max_member) VALUES (@i_name, @i_user_no, @i_max)
		SET @o_clan_no = CAST(SCOPE_IDENTITY() AS int)

		INSERT INTO CLAN_MEMBER (user_no, clan_no, clan_rank) VALUES (@i_user_no, @o_clan_no, 0)
		DELETE FROM CLAN_APPLY WHERE user_no = @i_user_no

		COMMIT TRANSACTION
		SET @o_sp_rtn = 0
	END TRY
	BEGIN CATCH
		IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION
		SET @o_clan_no = 0
		SET @o_sp_rtn = -1
		SET @o_result_str = LEFT(ISNULL(ERROR_MESSAGE(), ''), 200)
	END CATCH
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_R', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_R]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_R]
	@i_user_no   varchar(14),
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0
	SET @o_result_str = ''

	SELECT @o_result_str = @o_result_str + CAST(C.clan_no AS varchar(10)) + '|' + C.clan_name + '|' +
	       C.leader_no + '|' + ISNULL(C.clan_notice, N'') + '|' + CAST(C.mark_index AS varchar(10)) + '|' +
	       CAST(C.max_member AS varchar(10)) + '|' + CAST(M.clan_rank AS varchar(10)) + '|' +
	       CAST(ISNULL(C.mark_back_id, 0) AS varchar(10)) + '|' + CAST(ISNULL(C.emblem_id, 0) AS varchar(10)) + '|' +
	       CAST(ISNULL(C.effect_id, 0) AS varchar(10)) + CHAR(13)
	FROM CLAN C INNER JOIN CLAN_MEMBER M ON M.clan_no = C.clan_no
	WHERE M.user_no = @i_user_no

	IF @@ROWCOUNT = 0 SET @o_sp_rtn = -5
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_MEMBER_R', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_MEMBER_R]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_MEMBER_R]
	@i_clan_no   int,
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0
	SET @o_result_str = ''

	SELECT @o_result_str = @o_result_str + M.user_no + '|' + ISNULL(U.user_nick, M.user_no) + '|' +
	       CAST(M.clan_rank AS varchar(10)) + CHAR(13)
	FROM CLAN_MEMBER M LEFT OUTER JOIN MB_USR U ON U.user_no COLLATE DATABASE_DEFAULT = M.user_no
	WHERE M.clan_no = @i_clan_no
	ORDER BY M.clan_rank ASC, M.join_time ASC
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_MEMBER_I', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_MEMBER_I]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_MEMBER_I]
	@i_user_no   varchar(14),
	@i_clan_no   int,
	@i_rank      int,
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = -1
	SET @o_result_str = ''

	IF EXISTS (SELECT 1 FROM CLAN_MEMBER WHERE user_no = @i_user_no) BEGIN SET @o_sp_rtn = -2 RETURN END
	IF (SELECT COUNT(*) FROM CLAN_MEMBER WHERE clan_no = @i_clan_no) >=
	   (SELECT max_member FROM CLAN WHERE clan_no = @i_clan_no)  BEGIN SET @o_sp_rtn = -4 RETURN END

	INSERT INTO CLAN_MEMBER (user_no, clan_no, clan_rank) VALUES (@i_user_no, @i_clan_no, @i_rank)
	DELETE FROM CLAN_APPLY WHERE user_no = @i_user_no

	SET @o_sp_rtn = 0
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_MEMBER_D', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_MEMBER_D]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_MEMBER_D]
	@i_user_no   varchar(14),
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = -1
	SET @o_result_str = ''

	IF NOT EXISTS (SELECT 1 FROM CLAN_MEMBER WHERE user_no = @i_user_no) RETURN

	DELETE FROM CLAN_MEMBER WHERE user_no = @i_user_no
	SET @o_sp_rtn = 0
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_NOTICE_U', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_NOTICE_U]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_NOTICE_U]
	@i_clan_no   int,
	@i_notice    nvarchar(200),
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = -1
	SET @o_result_str = ''

	IF NOT EXISTS (SELECT 1 FROM CLAN WHERE clan_no = @i_clan_no) RETURN
	UPDATE CLAN SET clan_notice = @i_notice WHERE clan_no = @i_clan_no
	SET @o_sp_rtn = 0
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_NAME_U', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_NAME_U]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_NAME_U]
	@i_clan_no   int,
	@i_name      nvarchar(20),
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0
	SET @o_result_str = ''

	IF @i_name IS NULL OR LEN(@i_name) < 1
	BEGIN
		SET @o_sp_rtn = -1
		RETURN
	END

	/* the name is unique across the table, so a rename cannot collide */
	IF EXISTS (SELECT 1 FROM CLAN WHERE clan_name = @i_name AND clan_no <> @i_clan_no)
	BEGIN
		SET @o_sp_rtn = -3
		RETURN
	END

	UPDATE CLAN SET clan_name = @i_name WHERE clan_no = @i_clan_no
	IF @@ROWCOUNT <> 1
	BEGIN
		SET @o_sp_rtn = -1
		RETURN
	END
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_MARK_U', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_MARK_U]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_MARK_U]
	@i_clan_no   int,
	@i_mark      int,
	@i_back_id   int,
	@i_emblem_id int,
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0
	SET @o_result_str = ''

	UPDATE CLAN SET mark_index = @i_mark, mark_back_id = @i_back_id, emblem_id = @i_emblem_id
	WHERE clan_no = @i_clan_no

	IF @@ROWCOUNT <> 1 SET @o_sp_rtn = -1
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_EFFECT_U', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_EFFECT_U]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_EFFECT_U]
	@i_clan_no   int,
	@i_effect    int,
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0
	SET @o_result_str = ''

	UPDATE CLAN SET effect_id = @i_effect WHERE clan_no = @i_clan_no

	IF @@ROWCOUNT <> 1 SET @o_sp_rtn = -1
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_APPLY_C', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_APPLY_C]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_APPLY_C]
	@i_user_no   varchar(14),
	@i_clan_no   int,
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = -1
	SET @o_result_str = ''

	IF EXISTS (SELECT 1 FROM CLAN_MEMBER WHERE user_no = @i_user_no) RETURN
	IF NOT EXISTS (SELECT 1 FROM CLAN WHERE clan_no = @i_clan_no) RETURN

	IF EXISTS (SELECT 1 FROM CLAN_APPLY WHERE user_no = @i_user_no)
		UPDATE CLAN_APPLY SET clan_no = @i_clan_no, apply_time = GETDATE() WHERE user_no = @i_user_no
	ELSE
		INSERT INTO CLAN_APPLY (user_no, clan_no) VALUES (@i_user_no, @i_clan_no)

	SET @o_sp_rtn = 0
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_APPLY_R', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_APPLY_R]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_APPLY_R]
	@i_clan_no   int,
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0
	SET @o_result_str = ''

	SELECT @o_result_str = @o_result_str + A.user_no + '|' + ISNULL(U.user_nick, A.user_no) + CHAR(13)
	FROM CLAN_APPLY A LEFT OUTER JOIN MB_USR U ON U.user_no COLLATE DATABASE_DEFAULT = A.user_no
	WHERE A.clan_no = @i_clan_no
END
GO

IF OBJECT_ID('dbo.SP_GS_CLAN_APPLY_D', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_CLAN_APPLY_D]
GO
CREATE PROCEDURE [dbo].[SP_GS_CLAN_APPLY_D]
	@i_user_no   varchar(14),
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn    int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	DELETE FROM CLAN_APPLY WHERE user_no = @i_user_no
	SET @o_sp_rtn = 0
	SET @o_result_str = ''
END
GO

GO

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
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no COLLATE DATABASE_DEFAULT AND slot_no = 1), 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no COLLATE DATABASE_DEFAULT AND slot_no = 2), 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no COLLATE DATABASE_DEFAULT AND slot_no = 3), 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no COLLATE DATABASE_DEFAULT AND slot_no = 4), 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no COLLATE DATABASE_DEFAULT AND slot_no = 5), 0) AS varchar(10)) + '|' +
			CAST(IsNull((SELECT TOP 1 item_cd FROM GM_EQUIP WHERE user_no = U.user_no COLLATE DATABASE_DEFAULT AND slot_no = 6), 0) AS varchar(10))
	FROM	MB_USR U WITH(NOLOCK)
	LEFT JOIN GM_RESULT R    WITH(NOLOCK) ON R.user_no = U.user_no COLLATE DATABASE_DEFAULT
	LEFT JOIN GM_CHARACTER C WITH(NOLOCK) ON C.user_no = U.user_no COLLATE DATABASE_DEFAULT
	WHERE	U.user_no COLLATE DATABASE_DEFAULT = @i_user_no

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
