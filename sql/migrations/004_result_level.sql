-- 004: SP_GS_GM_RESULT_R resolves the account's level instead of echoing a zero.
--
-- SA_SP_REGISTER (sql/09_accounts_schema.sql) writes the GM_RESULT row for a new
-- account with level_no = 0 and no level_name, so the procedure was answering 0
-- and the 106 carried grade 0 even though it worked. The level is not stored by
-- the registration; it comes from GM_LEVEL, which is seeded with the game's own
-- 65-rank experience table (sql/10_level_seed.sql) as from_exp / to_exp rows.
--
-- So: if the stored level is missing, find the GM_LEVEL row whose range holds the
-- account's experience (the highest seq_no that matches, falling back to the
-- first rank), write it back to GM_RESULT so it is stable, and answer with it.
-- Nothing is invented: the number and the name both come from GM_LEVEL.

CREATE OR ALTER PROCEDURE dbo.SP_GS_GM_RESULT_R
    @i_user_no          VARCHAR(12),
    @o_level_no         INT OUTPUT,
    @o_level_name       VARCHAR(20) OUTPUT,
    @o_user_exp         BIGINT OUTPUT,
    @o_user_money       BIGINT OUTPUT,
    @o_kill_cnt         INT OUTPUT,
    @o_death_cnt        INT OUTPUT,
    @o_h_kill_cnt       INT OUTPUT,
    @o_h_death_cnt      INT OUTPUT,
    @o_win_cnt          INT OUTPUT,
    @o_lose_cnt         INT OUTPUT,
    @o_draw_cnt         INT OUTPUT,
    @o_max_kill_cnt     INT OUTPUT,
    @o_max_h_kill_cnt   INT OUTPUT,
    @o_user_rank        INT OUTPUT,
    @o_sp_rtn           INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @o_level_no       = 0;
    SET @o_level_name     = '';
    SET @o_user_exp       = 0;
    SET @o_user_money     = 0;
    SET @o_kill_cnt       = 0;
    SET @o_death_cnt      = 0;
    SET @o_h_kill_cnt     = 0;
    SET @o_h_death_cnt    = 0;
    SET @o_win_cnt        = 0;
    SET @o_lose_cnt       = 0;
    SET @o_draw_cnt       = 0;
    SET @o_max_kill_cnt   = 0;
    SET @o_max_h_kill_cnt = 0;
    SET @o_user_rank      = 0;

    IF NOT EXISTS (SELECT 1 FROM dbo.MB_USR WHERE user_no = @i_user_no)
    BEGIN
        SET @o_sp_rtn = -1;
        RETURN 1;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.GM_RESULT WHERE user_no = @i_user_no)
    BEGIN
        INSERT INTO dbo.GM_RESULT
            (user_no, user_exp, user_money, kill_cnt, death_cnt, h_kill_cnt, h_death_cnt,
             win_cnt, lose_cnt, draw_cnt, ipt_time, upt_time, level_no, level_name,
             max_kill_cnt, max_h_kill_cnt, user_rank)
        VALUES
            (@i_user_no, 0, 0, 0, 0, 0, 0, 0, 0, 0, GETDATE(), GETDATE(), 0, NULL, 0, 0, 0);
    END

    SELECT  @o_user_exp       = ISNULL(user_exp, 0),
            @o_user_money     = ISNULL(user_money, 0),
            @o_kill_cnt       = ISNULL(kill_cnt, 0),
            @o_death_cnt      = ISNULL(death_cnt, 0),
            @o_h_kill_cnt     = ISNULL(h_kill_cnt, 0),
            @o_h_death_cnt    = ISNULL(h_death_cnt, 0),
            @o_win_cnt        = ISNULL(win_cnt, 0),
            @o_lose_cnt       = ISNULL(lose_cnt, 0),
            @o_draw_cnt       = ISNULL(draw_cnt, 0),
            @o_max_kill_cnt   = ISNULL(max_kill_cnt, 0),
            @o_max_h_kill_cnt = ISNULL(max_h_kill_cnt, 0),
            @o_user_rank      = ISNULL(user_rank, 0),
            @o_level_no       = ISNULL(level_no, 0),
            @o_level_name     = ISNULL(level_name, '')
      FROM dbo.GM_RESULT
     WHERE user_no = @i_user_no;

    IF @o_level_no IS NULL OR @o_level_no <= 0
    BEGIN
        SELECT TOP 1 @o_level_no   = seq_no,
                     @o_level_name = ISNULL(level_name, '')
          FROM dbo.GM_LEVEL
         WHERE @o_user_exp >= ISNULL(from_exp, 0)
           AND @o_user_exp <= ISNULL(to_exp, 2147483647)
         ORDER BY seq_no DESC;

        IF @o_level_no IS NULL OR @o_level_no <= 0
            SELECT TOP 1 @o_level_no   = seq_no,
                         @o_level_name = ISNULL(level_name, '')
              FROM dbo.GM_LEVEL
             ORDER BY seq_no ASC;

        IF @o_level_no IS NOT NULL AND @o_level_no > 0
            UPDATE dbo.GM_RESULT
               SET level_no   = @o_level_no,
                   level_name = @o_level_name,
                   upt_time   = GETDATE()
             WHERE user_no = @i_user_no;
    END

    SET @o_sp_rtn = 0;
END
GO
