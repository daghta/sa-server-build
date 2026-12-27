-- 002: the stored procedures the server calls that sql/ never created.
--
-- Every parameter name, type and direction here comes from the server's own
-- IQUERY::IBUILDER()->Build(...) call for that procedure, and every return code
-- from the switch the caller runs on it. Nothing is invented:
--
--   SP_GS_GM_RESULT_R        Logining.cpp requestResult / Logined.cpp setUserResult
--                            0 ok, -1/-2 are the caller's FAIL_DB1/FAIL_DB2
--   SP_GS_MB_LOGOUT          Player/Provider.cpp LogoutProcess
--   SP_GS_MB_USER_NICK_U     NoneNick.cpp requestNick, Nick.cpp switch:
--                            0 ok, -11 FAIL_DB1, -12 EXIST, -13 FAIL_DB2, -14 BAD_NAME
--   SP_GS_GM_CHARACTER_U     NoneCharacter.cpp requestCharacter, Character.cpp switch:
--                            0 ok, -21/-22/-23 FAIL_DB1/2/3
--   SP_GS_GM_RANK_R          NoneSignal/Provider.cpp onRanking, @o_result_str is a
--                            delimited string the client parses for 109
--   SP_GS_GM_ROOM_LOG_C      BuffRoomProcess/OnStart.cpp, a room creation log row
--   SP_GS_MB_LOGIN_NETMARBLE Init.cpp requestLoginNetmarble
--
-- Additive and safe to re-run: CREATE OR ALTER for the procedures, IF NOT EXISTS
-- for the one new table.

---------------------------------------------------------------------- GM_ROOM_LOG
IF OBJECT_ID(N'dbo.GM_ROOM_LOG', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.GM_ROOM_LOG (
        seq_no              INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        ServerID            CHAR(4)      NULL,
        room_no             INT          NULL,
        room_secret_flag    TINYINT      NULL,
        join_user_count     TINYINT      NULL,
        map_code            TINYINT      NULL,
        time_limit          TINYINT      NULL,
        kill_limit          TINYINT      NULL,
        round_limit         TINYINT      NULL,
        join_in_battle      TINYINT      NULL,
        team_balance        TINYINT      NULL,
        host_user_no        VARCHAR(14)  NULL,
        host_ip_addr        VARCHAR(15)  NULL,
        ipt_time            DATETIME     NOT NULL CONSTRAINT DF_GM_ROOM_LOG_ipt DEFAULT GETDATE()
    );
    PRINT '002: created dbo.GM_ROOM_LOG';
END
GO

--------------------------------------------------------------- SP_GS_GM_RESULT_R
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
        SET @o_sp_rtn = -1;         -- the caller turns this into FAIL_DB1
        RETURN 1;
    END

    -- a fresh account has no result row yet: give it one of zeros rather than
    -- answering -1, so the client's 106 carries a real (empty) stats block
    IF NOT EXISTS (SELECT 1 FROM dbo.GM_RESULT WHERE user_no = @i_user_no)
    BEGIN
        INSERT INTO dbo.GM_RESULT
            (user_no, user_exp, user_money, kill_cnt, death_cnt, h_kill_cnt, h_death_cnt,
             win_cnt, lose_cnt, draw_cnt, ipt_time, upt_time, level_no, level_name,
             max_kill_cnt, max_h_kill_cnt, user_rank)
        VALUES
            (@i_user_no, 0, 0, 0, 0, 0, 0, 0, 0, 0, GETDATE(), GETDATE(), 1,
             ISNULL((SELECT TOP 1 level_name FROM dbo.GM_LEVEL WHERE seq_no = 1), ''),
             0, 0, 0);
    END

    SELECT  @o_level_no       = ISNULL(level_no, 1),
            @o_level_name     = ISNULL(level_name, ''),
            @o_user_exp       = ISNULL(user_exp, 0),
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
            @o_user_rank      = ISNULL(user_rank, 0)
      FROM dbo.GM_RESULT
     WHERE user_no = @i_user_no;

    SET @o_sp_rtn = 0;
END
GO

---------------------------------------------------------------- SP_GS_MB_LOGOUT
CREATE OR ALTER PROCEDURE dbo.SP_GS_MB_LOGOUT
    @i_conn_no      VARCHAR(16),
    @i_user_no      VARCHAR(12),
    @i_login_flag   INT,
    @i_ipt_ip_addr  VARCHAR(15),
    @i_ServerID     CHAR(4),
    @o_sp_rtn       INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn = -1;

    UPDATE dbo.MB_USR
       SET login_flag  = @i_login_flag,
           logout_time = GETDATE()
     WHERE user_no = @i_user_no;

    IF @@ROWCOUNT > 0 SET @o_sp_rtn = 0;
END
GO

----------------------------------------------------------- SP_GS_MB_USER_NICK_U
CREATE OR ALTER PROCEDURE dbo.SP_GS_MB_USER_NICK_U
    @i_user_no      VARCHAR(12),
    @i_user_nick    NVARCHAR(40),
    @o_sp_rtn       INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn = -11;                    -- FAIL_DB1 unless something better happens

    IF NOT EXISTS (SELECT 1 FROM dbo.MB_USR WHERE user_no = @i_user_no) RETURN 1;

    IF EXISTS (SELECT 1 FROM dbo.MB_USR WHERE user_nick = @i_user_nick AND user_no <> @i_user_no)
    BEGIN
        SET @o_sp_rtn = -12;                -- the caller answers SN_Nick::EXIST
        RETURN 2;
    END

    UPDATE dbo.MB_USR SET user_nick = @i_user_nick WHERE user_no = @i_user_no;
    SET @o_sp_rtn = 0;
END
GO

------------------------------------------------------------ SP_GS_GM_CHARACTER_U
CREATE OR ALTER PROCEDURE dbo.SP_GS_GM_CHARACTER_U
    @i_user_no          VARCHAR(12),
    @i_a_model_id       INT,
    @i_a_headskin_id    INT,
    @i_a_bodyskin_id    INT,
    @i_b_model_id       INT,
    @i_b_headskin_id    INT,
    @i_b_bodyskin_id    INT,
    @o_sp_rtn           INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn = -21;                    -- the caller answers FAIL_DB1

    IF NOT EXISTS (SELECT 1 FROM dbo.MB_USR WHERE user_no = @i_user_no) RETURN 1;

    IF EXISTS (SELECT 1 FROM dbo.GM_CHARACTER WHERE user_no = @i_user_no)
        UPDATE dbo.GM_CHARACTER
           SET a_model_id     = @i_a_model_id,
               a_headskin_id  = @i_a_headskin_id,
               a_bodyskin_id  = @i_a_bodyskin_id,
               b_model_id     = @i_b_model_id,
               b_headskin_id  = @i_b_headskin_id,
               b_bodyskin_id  = @i_b_bodyskin_id,
               upt_time       = GETDATE()
         WHERE user_no = @i_user_no;
    ELSE
        INSERT INTO dbo.GM_CHARACTER
            (user_no, a_model_id, a_headskin_id, a_bodyskin_id,
             b_model_id, b_headskin_id, b_bodyskin_id, ipt_time, upt_time)
        VALUES
            (@i_user_no, @i_a_model_id, @i_a_headskin_id, @i_a_bodyskin_id,
             @i_b_model_id, @i_b_headskin_id, @i_b_bodyskin_id, GETDATE(), GETDATE());

    SET @o_sp_rtn = 0;
END
GO

--------------------------------------------------------------- SP_GS_GM_RANK_R
CREATE OR ALTER PROCEDURE dbo.SP_GS_GM_RANK_R
    @o_result_str   VARCHAR(256) OUTPUT,
    @o_sp_rtn       INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    -- The client parses this string for the 109 ranking rows. Its format is not
    -- known yet, so this answers with an empty list and 0 instead of inventing
    -- a delimiter the client would misread.
    SET @o_result_str = '';
    SET @o_sp_rtn = 0;
END
GO

----------------------------------------------------------- SP_GS_GM_ROOM_LOG_C
CREATE OR ALTER PROCEDURE dbo.SP_GS_GM_ROOM_LOG_C
    @i_ServerID         CHAR(4),
    @i_room_no          INT,
    @i_room_secret_flag TINYINT,
    @i_join_user_count  TINYINT,
    @i_map_code         TINYINT,
    @i_time_limit       TINYINT,
    @i_kill_limit       TINYINT,
    @i_round_limit      TINYINT,
    @i_join_in_battle   TINYINT,
    @i_team_balance     TINYINT,
    @i_host_user_no     VARCHAR(14),
    @i_host_ip_addr     VARCHAR(15),
    @o_sp_rtn           INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn = -1;

    INSERT INTO dbo.GM_ROOM_LOG
        (ServerID, room_no, room_secret_flag, join_user_count, map_code, time_limit,
         kill_limit, round_limit, join_in_battle, team_balance, host_user_no, host_ip_addr)
    VALUES
        (@i_ServerID, @i_room_no, @i_room_secret_flag, @i_join_user_count, @i_map_code,
         @i_time_limit, @i_kill_limit, @i_round_limit, @i_join_in_battle, @i_team_balance,
         @i_host_user_no, @i_host_ip_addr);

    SET @o_sp_rtn = 0;
END
GO

------------------------------------------------------ SP_GS_MB_LOGIN_NETMARBLE
CREATE OR ALTER PROCEDURE dbo.SP_GS_MB_LOGIN_NETMARBLE
    @i_user_id          NVARCHAR(40),
    @i_user_no          VARCHAR(12),
    @i_user_age         INT,
    @i_user_name        NVARCHAR(20),
    @i_user_sex         INT,
    @i_login_flag       INT,
    @i_ipt_ip_addr      VARCHAR(15),
    @i_ServerID         CHAR(4),
    @i_comm             VARCHAR(600),
    @o_user_nick        NVARCHAR(40) OUTPUT,
    @o_a_model_id       INT OUTPUT,
    @o_a_headskin_id    INT OUTPUT,
    @o_a_bodyskin_id    INT OUTPUT,
    @o_b_model_id       INT OUTPUT,
    @o_b_headskin_id    INT OUTPUT,
    @o_b_bodyskin_id    INT OUTPUT,
    @o_conn_no          VARCHAR(16) OUTPUT,
    @o_sp_rtn           INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @o_user_nick      = '';
    SET @o_a_model_id     = 0;
    SET @o_a_headskin_id  = 0;
    SET @o_a_bodyskin_id  = 0;
    SET @o_b_model_id     = 0;
    SET @o_b_headskin_id  = 0;
    SET @o_b_bodyskin_id  = 0;
    SET @o_conn_no        = '';
    SET @o_sp_rtn         = -1;

    IF EXISTS (SELECT 1 FROM dbo.MB_USR WHERE user_no = @i_user_no)
        UPDATE dbo.MB_USR
           SET user_id       = @i_user_id,
               user_name     = @i_user_name,
               user_age      = @i_user_age,
               user_sex      = CONVERT(CHAR(1), @i_user_sex),
               login_flag    = @i_login_flag,
               login_time    = GETDATE(),
               ipt_ip_addr   = @i_ipt_ip_addr,
               ServerID      = @i_ServerID
         WHERE user_no = @i_user_no;
    ELSE
        INSERT INTO dbo.MB_USR
            (user_no, user_id, user_nick, user_sex, user_type, login_flag, login_time,
             ipt_time, ipt_ip_addr, user_name, user_age, ServerID)
        VALUES
            (@i_user_no, @i_user_id, '', CONVERT(CHAR(1), @i_user_sex), 0, @i_login_flag,
             GETDATE(), GETDATE(), @i_ipt_ip_addr, @i_user_name, @i_user_age, @i_ServerID);

    SELECT  @o_user_nick = ISNULL(u.user_nick, ''),
            @o_a_model_id    = ISNULL(c.a_model_id, 0),
            @o_a_headskin_id = ISNULL(c.a_headskin_id, 0),
            @o_a_bodyskin_id = ISNULL(c.a_bodyskin_id, 0),
            @o_b_model_id    = ISNULL(c.b_model_id, 0),
            @o_b_headskin_id = ISNULL(c.b_headskin_id, 0),
            @o_b_bodyskin_id = ISNULL(c.b_bodyskin_id, 0),
            @o_conn_no       = CONVERT(VARCHAR(16), u.user_no)
      FROM dbo.MB_USR u
      LEFT JOIN dbo.GM_CHARACTER c ON c.user_no = u.user_no
     WHERE u.user_no = @i_user_no;

    SET @o_sp_rtn = 0;
END
GO
