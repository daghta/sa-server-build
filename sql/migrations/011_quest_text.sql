-- 011_quest_text.sql
--
-- Body 8 of 722 is the mission's name, and it is not text: it is an id into the
-- client's own string table, game\SA_LOCALIZATION\GameText.xml, which the
-- client loads itself (0x100da390 pushes that path). The 722 handler passes
-- body 8 to 0x100b99a0, which range-checks it against 0x3d0f4..0x3d2e7 - decimal
-- 250100 to 250343 - and 0x100ba080 then looks up id+1, id+2 and id+3.
--
-- That block of GameText.xml holds the mission text in groups of four:
--
--   250100 Headshots          | 250101 Headshot         | 250102 %d Headshots   | 250103 Take out enemy combatants with headshots.
--   250104 Combo Kills        | 250105 Combo Kill       | 250106 %d Combo Kills | 250107 Take out enemies fast to get Combo Kills...
--   250108 Target Kills       | 250109 Target Kill      | 250110 %d Target Kills| 250111 Take out enemies until you reach your target kills.
--   250112 Max Kills          | 250113 Most Kills       | 250114 %d Maximum Kills | 250115 Take out more soldiers than anyone else in a battle.
--   250120 Melee ... 250140 Sniper Rifle, 250150 BLUE Wins, 250154 RED Wins,
--   250200 Detonate C4 ... 250236 Bomb Ops, 250304 Demolition ... 250320 Sub Mission
--
-- Twenty-three groups in all; the client's range check spans exactly them. The
-- server cannot invent one of these ids - the text lives in the client - so the
-- id has to be chosen from that list and stored against the quest. That is what
-- this column is for. A quest with no text_code sends zero, which the client
-- range-check fails on the same way the stock server's zero did.
--
-- 009 and 010 are already applied where they are applied, so this is a new file.

IF COL_LENGTH('dbo.QUEST_DEF', 'text_code') IS NULL
    ALTER TABLE dbo.QUEST_DEF ADD text_code int NULL;
GO

-- the two harness quests get real ids from that list, so the row can be read
UPDATE dbo.QUEST_DEF SET text_code = 250100 WHERE quest_id = 1 AND text_code IS NULL;
UPDATE dbo.QUEST_DEF SET text_code = 250104 WHERE quest_id = 2 AND text_code IS NULL;
GO

IF OBJECT_ID('dbo.SP_GS_QUEST_ASSIGN', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_QUEST_ASSIGN]
GO
-- assign: 0 ok, -1 already assigned, -2 already completed, -3 no such quest
CREATE PROCEDURE [dbo].[SP_GS_QUEST_ASSIGN]
	@i_user_no    varchar(14),
	@i_quest_id   int,
	@o_text_code  int OUTPUT,
	@o_target     int OUTPUT,
	@o_progress   int OUTPUT,
	@o_sp_rtn     int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn     = 0
	SET @o_text_code  = 0
	SET @o_target     = 0
	SET @o_progress   = 0

	IF NOT EXISTS ( SELECT 1 FROM QUEST_DEF WHERE quest_id = @i_quest_id )
	BEGIN SET @o_sp_rtn = -3 RETURN END

	-- the definition is answered on every path, so the client can draw the row
	-- even when the assignment itself is refused
	SELECT @o_text_code = ISNULL(text_code, 0), @o_target = target
	  FROM QUEST_DEF WHERE quest_id = @i_quest_id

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
		 WHERE user_no = @i_user_no AND @i_quest_id = @i_quest_id
END
GO
