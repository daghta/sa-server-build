-- 010_quest_params.sql
--
-- 722 carries six numbers the mission row draws. Two of them are named by the
-- client itself: the handler at 0x10157216 in CShell.dll passes body 36, 40 and
-- 44 to 0x100b95f0, which stores them at manager+0x84c/0x850/0x854 and formats
-- the first two with "%d/%d" - that is progress over target. The assignment
-- procedure returned neither, so a freshly assigned quest could only show 0/0.
--
-- This adds the two values it can honestly fill: the target from QUEST_DEF and a
-- progress of zero, which is what a quest just assigned has.
--
-- The other four numbers are NOT filled. Body 8 goes to 0x100b99a0 as a code
-- range-checked against 0x3d0f4..0x3d2e7, and bodies 12, 16 and 44 are stored
-- without a name I can prove from the binary. They stay zero until they are
-- named, rather than being guessed into an order that looks right.
--
-- 009 is already applied in databases that have it, and the ledger refuses a
-- changed file, so this is a new migration rather than an edit of 009.

IF OBJECT_ID('dbo.SP_GS_QUEST_ASSIGN', 'P') IS NOT NULL DROP PROCEDURE [dbo].[SP_GS_QUEST_ASSIGN]
GO
-- assign: 0 ok, -1 already assigned, -2 already completed, -3 no such quest
CREATE PROCEDURE [dbo].[SP_GS_QUEST_ASSIGN]
	@i_user_no    varchar(14),
	@i_quest_id   int,
	@o_target     int OUTPUT,
	@o_progress   int OUTPUT,
	@o_sp_rtn     int OUTPUT
AS
BEGIN
	SET NOCOUNT ON
	SET @o_sp_rtn   = 0
	SET @o_target   = 0
	SET @o_progress = 0

	IF NOT EXISTS ( SELECT 1 FROM QUEST_DEF WHERE quest_id = @i_quest_id )
	BEGIN SET @o_sp_rtn = -3 RETURN END

	-- the definition is answered on every path, so the client can draw the row
	-- even when the assignment itself is refused
	SELECT @o_target = target FROM QUEST_DEF WHERE quest_id = @i_quest_id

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
