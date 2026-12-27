-- Call SP_GS_GM_RESULT_R exactly the way the server does and print what comes back,
-- so a zero in the 106 can be told apart from a zero in the database.
-- $(USER_NO) is substituted by the workflow.

DECLARE @lvl_no     INT,
        @lvl_name   VARCHAR(20),
        @exp        BIGINT,
        @money      BIGINT,
        @kill       INT,
        @death      INT,
        @h_kill     INT,
        @h_death    INT,
        @win        INT,
        @lose       INT,
        @draw       INT,
        @max_kill   INT,
        @max_h_kill INT,
        @rank       INT,
        @rtn        INT;

EXEC dbo.SP_GS_GM_RESULT_R
     @i_user_no          = '$(USER_NO)',
     @o_level_no         = @lvl_no     OUTPUT,
     @o_level_name       = @lvl_name   OUTPUT,
     @o_user_exp         = @exp        OUTPUT,
     @o_user_money       = @money      OUTPUT,
     @o_kill_cnt         = @kill       OUTPUT,
     @o_death_cnt        = @death      OUTPUT,
     @o_h_kill_cnt       = @h_kill     OUTPUT,
     @o_h_death_cnt      = @h_death    OUTPUT,
     @o_win_cnt          = @win        OUTPUT,
     @o_lose_cnt         = @lose       OUTPUT,
     @o_draw_cnt         = @draw       OUTPUT,
     @o_max_kill_cnt     = @max_kill   OUTPUT,
     @o_max_h_kill_cnt   = @max_h_kill OUTPUT,
     @o_user_rank        = @rank       OUTPUT,
     @o_sp_rtn           = @rtn        OUTPUT;

SELECT  @rtn        AS sp_rtn,
        @lvl_no     AS level_no,
        @lvl_name   AS level_name,
        @exp        AS exp,
        @money      AS money,
        @kill       AS kill_cnt,
        @death      AS death_cnt,
        @win        AS win_cnt,
        @lose       AS lose_cnt,
        @draw       AS draw_cnt,
        @rank       AS user_rank;

SELECT COUNT(*) AS gm_result_rows FROM dbo.GM_RESULT WHERE user_no = '$(USER_NO)';
SELECT user_no, level_no, level_name, user_exp FROM dbo.GM_RESULT WHERE user_no = '$(USER_NO)';
