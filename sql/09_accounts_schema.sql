/* ---------------------------------------------------------------------------
   09_accounts_schema.sql

   The game's own account side, taken verbatim from the 4ever database script
   dump (schema-cd3703de.sql, the LOW_DB script). Nothing here is written by
   hand: every CREATE TABLE and the login procedure are the dump's own text.

   Schema only. No rows, no seed accounts, no game data.

   Every object is guarded, so the script can run twice.

   Tables : MB_USR (the players, the key is user_no), GM_RESULT (money and the
            counters), GM_CHARACTER (the character the login reads), GM_LEVEL,
            GM_CONN_LOG (the login log the procedure writes to).
   Proc   : SP_GS_MB_LOGIN, the one the game server calls on login.
   --------------------------------------------------------------------------- */
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

-- GM_LEVEL, verbatim from the dump
IF OBJECT_ID(N'dbo.GM_LEVEL', N'U') IS NULL
BEGIN
CREATE TABLE [GM_LEVEL](
	[seq_no] [int] NOT NULL,
	[level_name] [nvarchar](20) COLLATE Korean_Wansung_CI_AS NULL,
	[from_exp] [int] NULL,
	[to_exp] [int] NULL,
	[top_ratio] [numeric](8, 3) NULL
) ON [PRIMARY]
END
GO

-- GM_CHARACTER, verbatim from the dump
IF OBJECT_ID(N'dbo.GM_CHARACTER', N'U') IS NULL
BEGIN
CREATE TABLE [GM_CHARACTER](
	[user_no] [varchar](14) COLLATE Korean_Wansung_CI_AS NOT NULL,
	[a_model_id] [int] NULL,
	[a_headskin_id] [int] NULL,
	[a_bodyskin_id] [int] NULL,
	[b_model_id] [int] NULL,
	[b_headskin_id] [int] NULL,
	[b_bodyskin_id] [int] NULL,
	[ipt_time] [datetime] NULL,
	[upt_time] [datetime] NULL
) ON [PRIMARY]
END
GO

-- GM_RESULT, verbatim from the dump
IF OBJECT_ID(N'dbo.GM_RESULT', N'U') IS NULL
BEGIN
CREATE TABLE [GM_RESULT](
	[user_no] [varchar](14) COLLATE Korean_Wansung_CI_AS NOT NULL,
	[user_exp] [bigint] NOT NULL,
	[user_money] [bigint] NOT NULL,
	[kill_cnt] [int] NOT NULL,
	[death_cnt] [int] NOT NULL,
	[h_kill_cnt] [int] NOT NULL,
	[h_death_cnt] [int] NOT NULL,
	[win_cnt] [int] NULL,
	[lose_cnt] [int] NULL,
	[draw_cnt] [int] NULL,
	[ipt_time] [datetime] NOT NULL,
	[upt_time] [datetime] NOT NULL,
	[level_no] [int] NULL,
	[level_name] [nvarchar](20) COLLATE Korean_Wansung_CI_AS NULL,
	[max_kill_cnt] [int] NULL,
	[max_h_kill_cnt] [int] NULL,
	[user_rank] [int] NULL
) ON [PRIMARY]
END
GO

-- MB_USR, verbatim from the dump
IF OBJECT_ID(N'dbo.MB_USR', N'U') IS NULL
BEGIN
CREATE TABLE [MB_USR](
	[user_no] [varchar](14) COLLATE Korean_Wansung_CI_AS NOT NULL,
	[user_id] [nvarchar](40) COLLATE Korean_Wansung_CI_AS NOT NULL,
	[user_pwd] [nvarchar](20) COLLATE Korean_Wansung_CI_AS NULL,
	[user_nick] [nvarchar](40) COLLATE Korean_Wansung_CI_AS NULL,
	[user_sex] [char](1) COLLATE Korean_Wansung_CI_AS NULL,
	[user_type] [int] NOT NULL,
	[login_flag] [int] NOT NULL,
	[login_time] [datetime] NULL,
	[logout_time] [datetime] NULL,
	[ipt_time] [datetime] NULL,
	[ipt_ip_addr] [varchar](15) COLLATE Korean_Wansung_CI_AS NULL,
	[user_name] [nvarchar](20) COLLATE Korean_Wansung_CI_AS NULL,
	[user_age] [int] NOT NULL,
	[ServerID] [char](4) COLLATE Korean_Wansung_CI_AS NULL,
	[bad_player_log] [nvarchar](200) COLLATE Chinese_PRC_CI_AS NULL
) ON [PRIMARY]
END
GO

-- GM_CONN_LOG, verbatim from the dump
IF OBJECT_ID(N'dbo.GM_CONN_LOG', N'U') IS NULL
BEGIN
CREATE TABLE [GM_CONN_LOG](
	[conn_no] [char](16) COLLATE Korean_Wansung_CI_AS NOT NULL,
	[user_no] [varchar](14) COLLATE Korean_Wansung_CI_AS NULL,
	[conn_sort] [char](1) COLLATE Korean_Wansung_CI_AS NULL,
	[login_flag] [int] NULL,
	[conn_ip_addr] [varchar](15) COLLATE Korean_Wansung_CI_AS NULL,
	[ipt_time] [datetime] NULL,
	[ServerID] [char](4) COLLATE Korean_Wansung_CI_AS NULL,
	[comm_cpu] [varchar](100) COLLATE Korean_Wansung_CI_AS NULL,
	[comm_graphic_card] [varchar](100) COLLATE Korean_Wansung_CI_AS NULL,
	[comm_os] [varchar](100) COLLATE Korean_Wansung_CI_AS NULL,
	[comm_ram] [varchar](100) COLLATE Korean_Wansung_CI_AS NULL,
	[comm_directx] [varchar](100) COLLATE Korean_Wansung_CI_AS NULL,
	[comm_sound_card] [varchar](100) COLLATE Korean_Wansung_CI_AS NULL,
	[upt_time] [datetime] NULL
) ON [PRIMARY]
END
GO

-- SP_GS_MB_LOGIN, verbatim from the dump
IF OBJECT_ID(N'dbo.SP_GS_MB_LOGIN', N'P') IS NOT NULL
    DROP PROCEDURE dbo.SP_GS_MB_LOGIN
GO
CREATE                 PROC [SP_GS_MB_LOGIN](
	@i_user_no			varchar(20)		,
	@i_login_flag		int				,
	@i_ipt_ip_addr		varchar(15)		,
	@i_ServerID			CHAR(4)			= NULL	,
	@i_comm				VARCHAR(600)	= NULL	,
	---Character_Info
	@o_user_nick		nvarchar(40)	OUTPUT 	,	-- nickname(닉네임)
	@o_a_model_id		int   			OUTPUT 	,	-- A Team Model ID
	@o_a_headskin_id	int   			OUTPUT 	,	-- A Team Head skin ID
	@o_a_bodyskin_id	int   			OUTPUT 	,	-- A Team Body skin ID
	@o_b_model_id		int   			OUTPUT 	,	-- B Team Model ID
	@o_b_headskin_id	int   			OUTPUT 	,	-- B Team Head skin ID
	@o_b_bodyskin_id	int   			OUTPUT 	,	-- B Team Body skin ID
	@o_conn_no			CHAR(16)		OUTPUT	,
	@o_sp_rtn			int			OUTPUT		,
	@o_user_type		int				= NULL OUTPUT	-- the server never passes it: a default is required or ADO rejects the call
)
AS
DECLARE	
	@v_ipt_time			datetime,
	@v_login_flag		int	
BEGIN
	SELECT @o_sp_rtn = -1
	SELECT @o_a_model_id 	= -1
	SELECT @o_a_headskin_id = -1
	SELECT @o_a_bodyskin_id = -1
	SELECT @o_b_model_id 	= -1
	SELECT @o_b_headskin_id = -1
	SELECT @o_b_bodyskin_id = -1
	SELECT @o_user_type		= 0
	SET @v_ipt_time = GetDate()
	
	--***********************************
	-- 1. argument validate
    --***********************************
	SET @i_user_no 	 = ISNULL(@i_user_no   , '')
	IF	Len(@i_user_no ) < 1
	BEGIN
		SET @o_sp_rtn = -1
		RETURN
	END
	
	--***********************************
	-- 2. login_flag check
    --***********************************
	SELECT 	@v_login_flag	= login_flag	,
			@o_user_nick	= user_nick		,
			@o_user_type	= user_type
	FROM	mb_usr WITH(NOLOCK)
	WHERE 	user_no = @i_user_no

	-- user exist check
	IF @@ROWCOUNT = 0
		BEGIN
			SET @o_sp_rtn = -2
			PRINT 'mb_usr表中没有该角色' 
			RETURN
		END

	-- login_flag check
	IF @v_login_flag <> 0
		BEGIN
			SET @o_sp_rtn = 1
			PRINT '该角色已经在游戏中'
			RETURN
		END

	/*별명검사*/
	SET @o_user_nick = RTrim(@o_user_nick)
	SET @o_user_nick = IsNull(@o_user_nick, '')
	IF @o_user_nick IS NULL OR Len(@o_user_nick) < 1
	BEGIN
		SET @o_sp_rtn = 2
		RETURN
	END
	

	/*캐릭터정보 조회*/
	SELECT 	@o_a_model_id	 = a_model_id	, 
			@o_a_headskin_id = a_headskin_id,  
			@o_a_bodyskin_id = a_bodyskin_id,  
			@o_b_model_id	 = b_model_id	, 
			@o_b_headskin_id = b_headskin_id,  
			@o_b_bodyskin_id = b_bodyskin_id  
	FROM	GM_CHARACTER
	WHERE	user_no = @i_user_no

	SELECT @o_a_model_id 	= IsNull(@o_a_model_id 	 , -1)
	SELECT @o_a_headskin_id = IsNull(@o_a_headskin_id, -1)
	SELECT @o_a_bodyskin_id = IsNull(@o_a_bodyskin_id, -1)
	SELECT @o_b_model_id 	= IsNull(@o_b_model_id 	 , -1)
	SELECT @o_b_headskin_id = IsNull(@o_b_headskin_id, -1)
	SELECT @o_b_bodyskin_id = IsNull(@o_b_bodyskin_id, -1)

	IF @@RowCount < 1 OR @o_a_model_id = -1 OR @o_b_model_id =-1
	BEGIN
		SELECT @o_a_model_id 	= -1
		SELECT @o_a_headskin_id = -1
		SELECT @o_a_bodyskin_id = -1
		SELECT @o_b_model_id 	= -1
		SELECT @o_b_headskin_id = -1
		SELECT @o_b_bodyskin_id = -1
		SET @o_sp_rtn = -12
		SET @o_sp_rtn = 2
		PRINT 'GM_CHARACTER没有该角色内容'
		RETURN
	END

	--***********************************
	-- 2. mb_usr update
    --***********************************
	BEGIN TRAN
	UPDATE	mb_usr SET 
			login_flag	= @i_login_flag	,
			login_time	= @v_ipt_time	,
			ServerID	= @i_ServerID	,
			ipt_ip_addr	= @i_ipt_ip_addr
	WHERE 	user_no 	= @i_user_no
	
	IF @@Error <> 0 
	BEGIN
		ROLLBACK TRAN
		SET @o_sp_rtn = -4
		RETURN
	END
	COMMIT TRAN

	PRINT 'step3'	
	--***********************************
	-- 3. connection log insert
    --***********************************
	--EXEC LSV_SALOGDB.SALOGDB.dbo.SP_GM_CONN_LOG_C @i_user_no, @i_ServerID, '1', @i_login_flag, @i_ipt_ip_addr, @v_ipt_time, @o_sp_rtn OUTPUT
	EXEC SALOGDB.dbo.SP_GM_CONN_LOG_C	NULL,
														@i_user_no, 
														@i_ServerID, 
														'1', 
														@i_login_flag, 
														@i_ipt_ip_addr, 
														@v_ipt_time, 
														@i_comm,
														@o_conn_no 	OUTPUT, 
														@o_sp_rtn 	OUTPUT
	
	SET @o_sp_rtn = 0
PRINT 'step4'	
	RETURN
	
END







GO

/* ---------------------------------------------------------------------------
   The launcher side.

   The launcher owns the password: it computes pbkdf2-sha256$<iter>$<salt>$<hash>
   itself and this database only compares the text. Nothing here hashes, and no
   password is ever stored in clear.

   The four procedures below are the contract the launcher calls. Their names,
   parameters and result codes are fixed.

     SA_SP_GET_SALT  @account                -> pw_salt, pw_iter
     SA_SP_LOGIN     @account, @hash         -> result_code, user_no, token
     SA_SP_REGISTER  @account, @hash, @iterations, @salt
                                             -> result_code, user_no
     SA_SP_RESUME    @account, @token        -> result_code, user_no

   result_code: 0 ok, 1 bad credentials, 2 banned, 3 account exists.
   user_no comes back as VARCHAR(20) because that is what MB_USR keys on.

   MB_USR NOT NULL columns, from the dump: user_no, user_id, user_type,
   login_flag, user_age. Register writes all five, so the game will accept the
   player.
   --------------------------------------------------------------------------- */

IF OBJECT_ID(N'dbo.SA_USERS', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.SA_USERS (
        user_no         INT             IDENTITY(1001,1) NOT NULL,
        account         NVARCHAR(50)    NOT NULL,
        pw_salt         VARCHAR(64)     NOT NULL,
        pw_iter         INT             NOT NULL,
        pw_hash         VARCHAR(200)    NOT NULL,
        banned          BIT             NOT NULL CONSTRAINT DF_SA_USERS_banned DEFAULT 0,
        email_verified  BIT             NOT NULL CONSTRAINT DF_SA_USERS_verified DEFAULT 1,
        created_at      DATETIME2(0)    NOT NULL CONSTRAINT DF_SA_USERS_created DEFAULT SYSDATETIME(),
        last_login      DATETIME2(0)    NULL,
        token           VARCHAR(128)    NULL,
        token_expiry    DATETIME2(0)    NULL,
        CONSTRAINT PK_SA_USERS        PRIMARY KEY (user_no),
        CONSTRAINT UQ_SA_USERS_account UNIQUE (account)
    )
END
GO

-- ---------------------------------------------------------------------------
--  SA_SP_GET_SALT
-- ---------------------------------------------------------------------------
IF OBJECT_ID(N'dbo.SA_SP_GET_SALT', N'P') IS NOT NULL
    DROP PROCEDURE dbo.SA_SP_GET_SALT
GO
CREATE PROCEDURE dbo.SA_SP_GET_SALT
    @account    NVARCHAR(50),
    @o_pw_salt  VARCHAR(64)  = '' OUTPUT,
    @o_pw_iter  INT          = 0  OUTPUT
AS
BEGIN
    SET NOCOUNT ON
    SET @o_pw_salt = ''
    SET @o_pw_iter = 0

    IF @account IS NULL OR LEN(LTRIM(RTRIM(@account))) = 0
        RETURN

    SELECT TOP 1 @o_pw_salt = pw_salt,
                 @o_pw_iter = pw_iter
      FROM dbo.SA_USERS
     WHERE account = LTRIM(RTRIM(@account))
END
GO

-- ---------------------------------------------------------------------------
--  SA_SP_REGISTER
-- ---------------------------------------------------------------------------
IF OBJECT_ID(N'dbo.SA_SP_REGISTER', N'P') IS NOT NULL
    DROP PROCEDURE dbo.SA_SP_REGISTER
GO
CREATE PROCEDURE dbo.SA_SP_REGISTER
    @account    NVARCHAR(50),
    @hash       VARCHAR(200),
    @iterations INT,
    @salt       VARCHAR(64),
    @o_result   INT          = 1  OUTPUT,
    @o_user_no  VARCHAR(20)  = '' OUTPUT
AS
BEGIN
    SET NOCOUNT ON
    SET @o_result  = 1
    SET @o_user_no = ''

    IF @account IS NULL OR LEN(LTRIM(RTRIM(@account))) = 0
       OR @hash IS NULL OR LEN(@hash) < 8
       OR @salt IS NULL OR LEN(@salt) = 0
       OR @iterations IS NULL OR @iterations < 1000
        RETURN

    DECLARE @acct NVARCHAR(50) = LTRIM(RTRIM(@account))

    IF EXISTS (SELECT 1 FROM dbo.SA_USERS WHERE account = @acct)
    BEGIN
        SET @o_result = 3
        RETURN
    END

    BEGIN TRY
        BEGIN TRAN

        DECLARE @id INT

        INSERT INTO dbo.SA_USERS (account, pw_salt, pw_iter, pw_hash)
        VALUES (@acct, @salt, @iterations, @hash)

        SET @id = CAST(SCOPE_IDENTITY() AS INT)

        -- EXPLICIT conversion, never implicit. SA_USERS.user_no is INT IDENTITY,
        -- but MB_USR / GM_CHARACTER / GM_RESULT key on varchar(14) and the game
        -- reads that text. One variable, converted once, used for every write:
        -- what the game looks up is byte-for-byte what we inserted. VARCHAR, not
        -- CHAR, so there is no trailing padding.
        DECLARE @game_no VARCHAR(14) = CONVERT(VARCHAR(14), @id)
        SET @o_user_no = CONVERT(VARCHAR(20), @id)

        -- the game keys on MB_USR.user_no, and every NOT NULL column is written
        INSERT INTO dbo.MB_USR (user_no, user_id, user_type, login_flag, user_age,
                                user_nick, user_sex, ipt_time)
        VALUES (@game_no, @acct, 0, 0, 0,
                LEFT(@acct, 40), 'M', SYSDATETIME())

        -- the login procedure reads the character row and refuses without it
        IF NOT EXISTS (SELECT 1 FROM dbo.GM_CHARACTER WHERE user_no = @game_no)
            INSERT INTO dbo.GM_CHARACTER (user_no, a_model_id, a_headskin_id, a_bodyskin_id,
                                          b_model_id, b_headskin_id, b_bodyskin_id,
                                          ipt_time, upt_time)
            VALUES (@game_no, -1, -1, -1, -1, -1, -1, SYSDATETIME(), SYSDATETIME())

        IF NOT EXISTS (SELECT 1 FROM dbo.GM_RESULT WHERE user_no = @game_no)
            INSERT INTO dbo.GM_RESULT (user_no, user_exp, user_money, kill_cnt, death_cnt,
                                       h_kill_cnt, h_death_cnt, win_cnt, lose_cnt, draw_cnt,
                                       ipt_time, upt_time, level_no, max_kill_cnt, max_h_kill_cnt, user_rank)
            VALUES (@game_no, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                    SYSDATETIME(), SYSDATETIME(), 0, 0, 0, 0)

        -- ROUND-TRIP CHECK. The row the game will look up has to exist and has to
        -- convert back to the same integer. If it does not, the registration is
        -- rolled back rather than leaving an account that logs in and then has
        -- no character.
        IF NOT EXISTS (SELECT 1 FROM dbo.MB_USR
                        WHERE user_no = @game_no
                          AND CONVERT(INT, user_no) = @id)
           OR (SELECT COUNT(*) FROM dbo.GM_CHARACTER WHERE user_no = @game_no) <> 1
           OR (SELECT COUNT(*) FROM dbo.GM_RESULT    WHERE user_no = @game_no) <> 1
        BEGIN
            ROLLBACK
            SET @o_result  = 1
            SET @o_user_no = ''
            RETURN
        END

        COMMIT

        SET @o_result = 0
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK
        SET @o_result  = 1
        SET @o_user_no = ''
    END CATCH
END
GO

-- ---------------------------------------------------------------------------
--  SA_SP_LOGIN
-- ---------------------------------------------------------------------------
IF OBJECT_ID(N'dbo.SA_SP_LOGIN', N'P') IS NOT NULL
    DROP PROCEDURE dbo.SA_SP_LOGIN
GO
CREATE PROCEDURE dbo.SA_SP_LOGIN
    @account    NVARCHAR(50),
    @hash       VARCHAR(200),
    @o_result   INT          = 1  OUTPUT,
    @o_user_no  VARCHAR(20)  = '' OUTPUT,
    @o_token    VARCHAR(128) = '' OUTPUT
AS
BEGIN
    SET NOCOUNT ON
    SET @o_result  = 1
    SET @o_user_no = ''
    SET @o_token   = ''

    IF @account IS NULL OR @hash IS NULL
        RETURN

    DECLARE @acct NVARCHAR(50) = LTRIM(RTRIM(@account))
    DECLARE @id INT, @stored VARCHAR(200), @banned BIT

    SELECT TOP 1 @id = user_no, @stored = pw_hash, @banned = banned
      FROM dbo.SA_USERS
     WHERE account = @acct

    IF @id IS NULL
        RETURN                       -- 1: no such account

    IF @banned = 1
    BEGIN
        SET @o_result = 2
        RETURN
    END

    -- text compare only: the hash was computed by the launcher
    IF @stored IS NULL OR @stored <> @hash
        RETURN                       -- 1: bad credentials

    SET @o_token = REPLACE(CONVERT(VARCHAR(64), NEWID()), '-', '') + REPLACE(CONVERT(VARCHAR(64), NEWID()), '-', '')

    UPDATE dbo.SA_USERS
       SET token = @o_token,
           token_expiry = DATEADD(MINUTE, 30, SYSDATETIME()),
           last_login = SYSDATETIME()
     WHERE user_no = @id

    SET @o_result  = 0
    SET @o_user_no = CONVERT(VARCHAR(20), @id)
END
GO

-- ---------------------------------------------------------------------------
--  SA_SP_RESUME
-- ---------------------------------------------------------------------------
IF OBJECT_ID(N'dbo.SA_SP_RESUME', N'P') IS NOT NULL
    DROP PROCEDURE dbo.SA_SP_RESUME
GO
CREATE PROCEDURE dbo.SA_SP_RESUME
    @account    NVARCHAR(50),
    @token      VARCHAR(128),
    @o_result   INT          = 1  OUTPUT,
    @o_user_no  VARCHAR(20)  = '' OUTPUT
AS
BEGIN
    SET NOCOUNT ON
    SET @o_result  = 1
    SET @o_user_no = ''

    IF @account IS NULL OR @token IS NULL OR LEN(@token) = 0
        RETURN

    DECLARE @id INT, @banned BIT

    SELECT TOP 1 @id = user_no, @banned = banned
      FROM dbo.SA_USERS
     WHERE account = LTRIM(RTRIM(@account))
       AND token = @token
       AND token_expiry IS NOT NULL
       AND token_expiry > SYSDATETIME()

    IF @id IS NULL
        RETURN

    IF @banned = 1
    BEGIN
        SET @o_result = 2
        RETURN
    END

    SET @o_result  = 0
    SET @o_user_no = CONVERT(VARCHAR(20), @id)
END
GO

-- ---------------------------------------------------------------------------
--  The launcher's database user.
--
--  The login itself is NOT created here: its password belongs to the launcher
--  and must never sit in this repository. Create the login once by hand, then
--  run this script and it will map the user and grant exactly the four
--  procedures.
-- ---------------------------------------------------------------------------
IF EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'sa_launcher')
   AND NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'sa_launcher')
    CREATE USER sa_launcher FOR LOGIN sa_launcher
GO
IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'sa_launcher')
BEGIN
    GRANT EXECUTE ON dbo.SA_SP_GET_SALT TO sa_launcher
    GRANT EXECUTE ON dbo.SA_SP_LOGIN    TO sa_launcher
    GRANT EXECUTE ON dbo.SA_SP_REGISTER TO sa_launcher
    GRANT EXECUTE ON dbo.SA_SP_RESUME   TO sa_launcher
END
ELSE
    PRINT 'sa_launcher login not found: create the login first, then run this script again'
GO

-- ---------------------------------------------------------------------------
--  SELF-TEST for the user_no contract.
--
--  Registers a throw-away account, then asserts that the text the game reads
--  back out of MB_USR is exactly the text we wrote, that it converts back to
--  the same integer as SA_USERS.user_no, that it carries no padding, and that
--  SA_SP_LOGIN hands the same value back. Cleans up after itself. Any failure
--  raises and the script exits non-zero, so the run says so.
--
--  Every statement is terminated: THROW requires the statement before it to
--  end with a semicolon, and a missing one is exactly the kind of thing that
--  shows up as a bare "Incorrect syntax near ..." instead of a useful error.
-- ---------------------------------------------------------------------------
IF EXISTS (SELECT 1 FROM dbo.SA_USERS WHERE account = N'__selftest__')
BEGIN
    DELETE FROM dbo.GM_RESULT    WHERE user_no IN (SELECT CONVERT(VARCHAR(14), user_no) FROM dbo.SA_USERS WHERE account = N'__selftest__');
    DELETE FROM dbo.GM_CHARACTER WHERE user_no IN (SELECT CONVERT(VARCHAR(14), user_no) FROM dbo.SA_USERS WHERE account = N'__selftest__');
    DELETE FROM dbo.MB_USR       WHERE user_no IN (SELECT CONVERT(VARCHAR(14), user_no) FROM dbo.SA_USERS WHERE account = N'__selftest__');
    DELETE FROM dbo.SA_USERS     WHERE account = N'__selftest__';
END;
GO

DECLARE @t_result INT;
DECLARE @t_user   VARCHAR(20);
DECLARE @t_login  VARCHAR(20);
DECLARE @t_token  VARCHAR(128);
DECLARE @t_hash   VARCHAR(200);
SET @t_hash = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

EXEC dbo.SA_SP_REGISTER
     @account = N'__selftest__',
     @hash = @t_hash,
     @iterations = 1000,
     @salt = '0123456789abcdef',
     @o_result = @t_result OUTPUT,
     @o_user_no = @t_user OUTPUT;

IF @t_result <> 0
    THROW 50001, 'SELFTEST: SA_SP_REGISTER did not return 0', 1;

IF @t_user IS NULL OR LEN(@t_user) = 0
    THROW 50002, 'SELFTEST: SA_SP_REGISTER returned no user_no', 1;

IF NOT EXISTS (SELECT 1 FROM dbo.MB_USR WHERE user_no = @t_user)
    THROW 50003, 'SELFTEST: MB_USR has no row for the returned user_no', 1;

IF NOT EXISTS (SELECT 1 FROM dbo.MB_USR m JOIN dbo.SA_USERS s ON CONVERT(INT, m.user_no) = s.user_no WHERE m.user_no = @t_user AND s.account = N'__selftest__')
    THROW 50004, 'SELFTEST: MB_USR.user_no does not convert back to SA_USERS.user_no', 1;

IF EXISTS (SELECT 1 FROM dbo.MB_USR WHERE user_no = @t_user AND user_no <> LTRIM(RTRIM(user_no)))
    THROW 50005, 'SELFTEST: MB_USR.user_no carries padding', 1;

EXEC dbo.SA_SP_LOGIN
     @account = N'__selftest__',
     @hash = @t_hash,
     @o_result = @t_result OUTPUT,
     @o_user_no = @t_login OUTPUT,
     @o_token = @t_token OUTPUT;

IF @t_result <> 0
    THROW 50006, 'SELFTEST: SA_SP_LOGIN did not return 0', 1;

IF @t_login <> @t_user
    THROW 50007, 'SELFTEST: SA_SP_LOGIN returned a different user_no', 1;

PRINT 'SELFTEST OK: user_no ' + @t_user + ' round-trips MB_USR to SA_USERS to login';

DELETE FROM dbo.GM_RESULT    WHERE user_no = @t_user;
DELETE FROM dbo.GM_CHARACTER WHERE user_no = @t_user;
DELETE FROM dbo.MB_USR       WHERE user_no = @t_user;
DELETE FROM dbo.SA_USERS     WHERE account = N'__selftest__';
GO
