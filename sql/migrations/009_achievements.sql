-- 009_achievements.sql - the achievement / record counters and the quest state.
--
-- What this backs, and where it comes from (SAREVO/CShell.dll, image base
-- 0x10000000, archive entry dated 2026-12-05):
--
--   * the record page is 21 rows in four groups of 6, 4, 6 and 5. The row to
--     data mapping is the client function at 0x100c3bd0, called from the record
--     screen at 0x100c6656: rows 0-5 read the counter array at manager+0xC4,
--     rows 6-9 read +0xDC, rows 10-15 read +0xEC and rows 16-20 read +0x104.
--     Those arrays arrive in four server packets: 661 (6 x int32), 662 (4),
--     663 (6) and 664 (5).
--   * rows 0-5 are the six classes, with the thresholds 400 / 6800 / 6000 /
--     5000 / 3000 / 4000 that the client applies at 0x100c6a50.
--   * the quest traffic is 721 CN_RequestMission -> 722, 725 CN_QuestGiveUp ->
--     726 and 727 CN_QuestComplete -> 728, each carrying a quest id dword.
--
-- The stock 2009 schema has no table for any of this, and neither did the tree
-- before this migration. Additive only: nothing here touches MB_USR,
-- GM_CHARACTER, GM_INVEN, the shop tables or CLAN.
--
-- Convention, same as 008_clan.sql: every procedure returns
--   @o_sp_rtn     int          0 = ok, negative = reason
--   @o_result_str varchar(8000) rows separated by CHAR(13),
--                               fields separated by '|'
-- which is what the server reads with ReadRawString and parses with ITable.

/* ============================================================
   1. the 21 record counters, one row per slot per player
   ============================================================ */

IF OBJECT_ID('dbo.ACHIEVE_COUNTER', 'U') IS NULL
CREATE TABLE [dbo].[ACHIEVE_COUNTER](
	[user_no]     [varchar](14) NOT NULL,
	[slot]        [tinyint]     NOT NULL,		-- 0..20, the record page row
	[value]       [int]         NOT NULL CONSTRAINT [DF_ACHIEVE_COUNTER_value] DEFAULT (0),
	[update_time] [datetime]    NOT NULL CONSTRAINT [DF_ACHIEVE_COUNTER_time] DEFAULT (GETDATE()),
 CONSTRAINT [PK_ACHIEVE_COUNTER] PRIMARY KEY CLUSTERED ([user_no] ASC, [slot] ASC)
) ON [PRIMARY]
GO

-- the four pushes are per group, so the read has to be able to ask for a range
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ACHIEVE_COUNTER_slot')
CREATE NONCLUSTERED INDEX [IX_ACHIEVE_COUNTER_slot] ON [dbo].[ACHIEVE_COUNTER]([user_no] ASC, [slot] ASC) ON [PRIMARY]
GO

/* ============================================================
   2. quest state and definitions
   ============================================================ */

IF OBJECT_ID('dbo.QUEST_STATE', 'U') IS NULL
CREATE TABLE [dbo].[QUEST_STATE](
	[user_no]      [varchar](14) NOT NULL,
	[quest_id]     [int]         NOT NULL,
	[state]        [tinyint]     NOT NULL CONSTRAINT [DF_QUEST_STATE_state] DEFAULT (1),	-- 1 assigned, 2 completed, 3 given up
	[assign_time]  [datetime]    NULL,
	[update_time]  [datetime]    NOT NULL CONSTRAINT [DF_QUEST_STATE_time] DEFAULT (GETDATE()),
 CONSTRAINT [PK_QUEST_STATE] PRIMARY KEY CLUSTERED ([user_no] ASC, [quest_id] ASC)
) ON [PRIMARY]
GO

IF OBJECT_ID('dbo.QUEST_DEF', 'U') IS NULL
CREATE TABLE [dbo].[QUEST_DEF](
	[quest_id]     [int]         NOT NULL,
	[category]     [tinyint]     NOT NULL CONSTRAINT [DF_QUEST_DEF_cat] DEFAULT (0),
	[tier]         [tinyint]     NOT NULL CONSTRAINT [DF_QUEST_DEF_tier] DEFAULT (0),
	[title]        [nvarchar](100) NULL,
	[target]       [int]         NOT NULL CONSTRAINT [DF_QUEST_DEF_target] DEFAULT (1),
	[reward_exp]   [int]         NOT NULL CONSTRAINT [DF_QUEST_DEF_exp] DEFAULT (0),
	[reward_point] [int]         NOT NULL CONSTRAINT [DF_QUEST_DEF_point] DEFAULT (0),
 CONSTRAINT [PK_QUEST_DEF] PRIMARY KEY CLUSTERED ([quest_id] ASC)
) ON [PRIMARY]
GO

/* ============================================================
   3. the two quests the harness asks for
   ============================================================ */

IF NOT EXISTS (SELECT 1 FROM QUEST_DEF WHERE quest_id = 1)
INSERT INTO QUEST_DEF (quest_id, category, tier, title, target, reward_exp, reward_point)
VALUES (1, 1, 1, N'Harness quest one', 1, 100, 10)
GO

IF NOT EXISTS (SELECT 1 FROM QUEST_DEF WHERE quest_id = 2)
INSERT INTO QUEST_DEF (quest_id, category, tier, title, target, reward_exp, reward_point)
VALUES (2, 1, 1, N'Harness quest two', 1, 100, 10)
GO

/* ============================================================
   4. procedures
   ============================================================ */

IF OBJECT_ID('dbo.SP_GS_ACHIEVE_COUNTER_R', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_ACHIEVE_COUNTER_R]
GO
-- every slot the page asks for is returned, zero where the player has no row,
-- so the client always receives 21 values and never renders a stale group
CREATE PROCEDURE [dbo].[SP_GS_ACHIEVE_COUNTER_R]
	@i_user_no    varchar(14),
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn     int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0
	SET @o_result_str = ''

	SELECT @o_result_str = @o_result_str + CAST(S.slot AS varchar(4)) + '|' +
	       CAST(ISNULL(C.value, 0) AS varchar(12)) + CHAR(13)
	FROM ( SELECT 0 AS slot UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3
	       UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7
	       UNION ALL SELECT 8 UNION ALL SELECT 9 UNION ALL SELECT 10 UNION ALL SELECT 11
	       UNION ALL SELECT 12 UNION ALL SELECT 13 UNION ALL SELECT 14 UNION ALL SELECT 15
	       UNION ALL SELECT 16 UNION ALL SELECT 17 UNION ALL SELECT 18 UNION ALL SELECT 19
	       UNION ALL SELECT 20 ) S
	LEFT OUTER JOIN ACHIEVE_COUNTER C
	       ON C.user_no = @i_user_no AND C.slot = S.slot
	ORDER BY S.slot ASC
END
GO

IF OBJECT_ID('dbo.SP_GS_ACHIEVE_COUNTER_U', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_ACHIEVE_COUNTER_U]
GO
CREATE PROCEDURE [dbo].[SP_GS_ACHIEVE_COUNTER_U]
	@i_user_no    varchar(14),
	@i_slot       int,
	@i_value      int,
	@o_sp_rtn     int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0

	IF @i_slot < 0 OR @i_slot > 20 BEGIN SET @o_sp_rtn = -1 RETURN END
	IF @i_value < 0 SET @i_value = 0

	IF EXISTS ( SELECT 1 FROM ACHIEVE_COUNTER WHERE user_no = @i_user_no AND slot = @i_slot )
		UPDATE ACHIEVE_COUNTER
		   SET value = @i_value, update_time = GETDATE()
		 WHERE user_no = @i_user_no AND slot = @i_slot
	ELSE
		INSERT INTO ACHIEVE_COUNTER (user_no, slot, value) VALUES (@i_user_no, @i_slot, @i_value)
END
GO

IF OBJECT_ID('dbo.SP_GS_QUEST_R', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_QUEST_R]
GO
-- one player's quests: questId|state
CREATE PROCEDURE [dbo].[SP_GS_QUEST_R]
	@i_user_no    varchar(14),
	@o_result_str varchar(8000) OUTPUT,
	@o_sp_rtn     int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0
	SET @o_result_str = ''

	SELECT @o_result_str = @o_result_str + CAST(Q.quest_id AS varchar(12)) + '|' +
	       CAST(Q.state AS varchar(4)) + CHAR(13)
	FROM QUEST_STATE Q
	WHERE Q.user_no = @i_user_no
	ORDER BY Q.quest_id ASC
END
GO

IF OBJECT_ID('dbo.SP_GS_QUEST_ASSIGN', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_QUEST_ASSIGN]
GO
-- assign: 0 ok, -1 already assigned, -2 already completed, -3 no such quest
CREATE PROCEDURE [dbo].[SP_GS_QUEST_ASSIGN]
	@i_user_no    varchar(14),
	@i_quest_id   int,
	@o_sp_rtn     int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0

	IF NOT EXISTS ( SELECT 1 FROM QUEST_DEF WHERE quest_id = @i_quest_id )
	BEGIN SET @o_sp_rtn = -3 RETURN END

	DECLARE @state tinyint
	SELECT @state = state FROM QUEST_STATE WHERE user_no = @i_user_no AND quest_id = @i_quest_id
	IF @state = 1 BEGIN SET @o_sp_rtn = -1 RETURN END
	IF @state = 2 BEGIN SET @o_sp_rtn = -2 RETURN END

	IF @state IS NULL
		INSERT INTO QUEST_STATE (user_no, quest_id, state, assign_time)
		VALUES (@i_user_no, @i_quest_id, 1, GETDATE())
	ELSE
		UPDATE QUEST_STATE
		   SET state = 1, assign_time = GETDATE(), update_time = GETDATE()
		 WHERE user_no = @i_user_no AND quest_id = @i_quest_id
END
GO

IF OBJECT_ID('dbo.SP_GS_QUEST_COMPLETE', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_QUEST_COMPLETE]
GO
-- complete: 0 ok, -1 not assigned, -2 already completed
CREATE PROCEDURE [dbo].[SP_GS_QUEST_COMPLETE]
	@i_user_no    varchar(14),
	@i_quest_id   int,
	@o_sp_rtn     int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0

	DECLARE @state tinyint
	SELECT @state = state FROM QUEST_STATE WHERE user_no = @i_user_no AND quest_id = @i_quest_id
	IF @state IS NULL OR @state = 3 BEGIN SET @o_sp_rtn = -1 RETURN END
	IF @state = 2 BEGIN SET @o_sp_rtn = -2 RETURN END

	UPDATE QUEST_STATE
	   SET state = 2, update_time = GETDATE()
	 WHERE user_no = @i_user_no AND quest_id = @i_quest_id
END
GO

IF OBJECT_ID('dbo.SP_GS_QUEST_GIVEUP', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_QUEST_GIVEUP]
GO
-- give up: 0 ok, -1 not assigned
CREATE PROCEDURE [dbo].[SP_GS_QUEST_GIVEUP]
	@i_user_no    varchar(14),
	@i_quest_id   int,
	@o_sp_rtn     int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn = 0

	DECLARE @state tinyint
	SELECT @state = state FROM QUEST_STATE WHERE user_no = @i_user_no AND quest_id = @i_quest_id
	IF @state IS NULL OR @state <> 1 BEGIN SET @o_sp_rtn = -1 RETURN END

	UPDATE QUEST_STATE
	   SET state = 3, update_time = GETDATE()
	 WHERE user_no = @i_user_no AND quest_id = @i_quest_id
END
GO

PRINT '009: achievement counters and quest state are in place'
GO
