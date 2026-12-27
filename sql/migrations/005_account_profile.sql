-- 005: the account fields the SAREVO client reads out of SN_MyProperty that the
-- database never had: cash, five emblem slots, and clan membership.
--
-- 106 already carries the fields (harness/patch-106-sarevo.patch lays them out at
-- the client's own offsets: clan char[26] at 0x46, five int32 emblems at 0x60,
-- cash int64 at 0x88, the dword the client calls Type at 0xBC). They were zero
-- because nothing behind them existed. This migration gives them a source:
--
--   GM_RESULT.user_cash     BIGINT, default 0, the cash counter
--   GM_RESULT.emblem_01..05 INT,    default 0, the five emblem slots
--   dbo.CLAN / dbo.CLAN_MEMBER      the clan an account belongs to
--   SP_GS_MB_LOGIN          answers @o_user_clan (and keeps @o_user_type, which
--                           it already read from MB_USR but never handed back
--                           to the server)
--   SP_GS_GM_RESULT_R       answers @o_user_cash and the five emblems
--
-- Additive and safe to run twice: guarded column adds, guarded table creates,
-- CREATE OR ALTER for the two procedures. Nothing is dropped, nothing existing
-- is rewritten, and a column that is added here is added with a default so
-- every row already in the table stays valid.
--
-- A field with no source stays zero on purpose: the skill string, the dwords at
-- 0xC0/0xF8 and the rest of the frame are still not filled by anything, and
-- they are not invented here.

/* ------------------------------------------------------------------ columns */
IF COL_LENGTH(N'dbo.GM_RESULT', N'user_cash') IS NULL
BEGIN
    ALTER TABLE dbo.GM_RESULT
        ADD user_cash BIGINT NOT NULL
            CONSTRAINT DF_GM_RESULT_user_cash DEFAULT (0);
    PRINT '005: added GM_RESULT.user_cash';
END
ELSE
    PRINT '005: GM_RESULT.user_cash already present';
GO

IF COL_LENGTH(N'dbo.GM_RESULT', N'emblem_01') IS NULL
BEGIN
    ALTER TABLE dbo.GM_RESULT
        ADD emblem_01 INT NOT NULL CONSTRAINT DF_GM_RESULT_emblem_01 DEFAULT (0),
            emblem_02 INT NOT NULL CONSTRAINT DF_GM_RESULT_emblem_02 DEFAULT (0),
            emblem_03 INT NOT NULL CONSTRAINT DF_GM_RESULT_emblem_03 DEFAULT (0),
            emblem_04 INT NOT NULL CONSTRAINT DF_GM_RESULT_emblem_04 DEFAULT (0),
            emblem_05 INT NOT NULL CONSTRAINT DF_GM_RESULT_emblem_05 DEFAULT (0);
    PRINT '005: added GM_RESULT.emblem_01..05';
END
ELSE
    PRINT '005: GM_RESULT.emblem_01..05 already present';
GO

/* -------------------------------------------------------------------- clans */
-- The clan tables the game's own clan code expects (clan-src/clan.sql), created
-- here so the login read has something to read. Same names, same columns, same
-- defaults; nothing is dropped and an existing table is left alone.
IF OBJECT_ID(N'dbo.CLAN', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.CLAN (
        clan_no      INT IDENTITY(1,1) NOT NULL,
        clan_name    NVARCHAR(20)      COLLATE Korean_Wansung_CI_AS NOT NULL,
        leader_no    VARCHAR(14)       COLLATE Korean_Wansung_CI_AS NOT NULL,
        clan_notice  NVARCHAR(200)     NULL,
        mark_index   INT               NOT NULL CONSTRAINT DF_CLAN_mark DEFAULT (0),
        max_member   INT               NOT NULL CONSTRAINT DF_CLAN_max  DEFAULT (50),
        create_time  DATETIME          NOT NULL CONSTRAINT DF_CLAN_time DEFAULT (GETDATE()),
        CONSTRAINT PK_CLAN PRIMARY KEY CLUSTERED (clan_no ASC)
    );
    PRINT '005: created dbo.CLAN';
END
ELSE
    PRINT '005: dbo.CLAN already present';
GO

IF OBJECT_ID(N'dbo.CLAN_MEMBER', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.CLAN_MEMBER (
        user_no    VARCHAR(14) COLLATE Korean_Wansung_CI_AS NOT NULL,
        clan_no    INT         NOT NULL,
        clan_rank  INT         NOT NULL CONSTRAINT DF_CM_rank DEFAULT (4),
        join_time  DATETIME    NOT NULL CONSTRAINT DF_CM_time DEFAULT (GETDATE()),
        CONSTRAINT PK_CLAN_MEMBER PRIMARY KEY CLUSTERED (user_no ASC)
    );
    PRINT '005: created dbo.CLAN_MEMBER';
END
ELSE
    PRINT '005: dbo.CLAN_MEMBER already present';
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_CLAN_MEMBER_clan'
                                          AND object_id = OBJECT_ID(N'dbo.CLAN_MEMBER'))
    CREATE NONCLUSTERED INDEX IX_CLAN_MEMBER_clan ON dbo.CLAN_MEMBER (clan_no ASC);
GO

/* ------------------------------------------------------------ the login proc */
-- SP_GS_MB_LOGIN, verbatim from sql/09_accounts_schema.sql apart from the last
-- output parameter and the clan read: it already SELECTs user_type into
-- @o_user_type, but the server never asked for it, so the packet had nothing to
-- carry. The parameter list is extended at the end, with defaults, so a caller
-- that names only the parameters it knows (the SAP login path does exactly
-- that) keeps working.
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

CREATE OR ALTER         PROC [SP_GS_MB_LOGIN](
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
	@o_user_type		int				= NULL OUTPUT,	-- the server never passes it: a default is required or ADO rejects the call
	@o_user_clan		varchar(26)		= '' OUTPUT		-- the clan name the client draws at 0x46, '' when the account is in no clan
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
	SELECT @o_user_clan		= ''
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

	/*
	   The clan the account belongs to, read from the clan tables this database
	   keeps (CLAN_MEMBER -> CLAN). An account in no clan answers '', which is
	   what the property packet carries when there is nothing to draw.
	*/
	SELECT	@o_user_clan = IsNull( C.clan_name, '' )
	FROM	dbo.CLAN_MEMBER M WITH(NOLOCK)
	JOIN	dbo.CLAN C WITH(NOLOCK) ON C.clan_no = M.clan_no
	WHERE	M.user_no = @i_user_no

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


/* --------------------------------------------------------- the result proc */
-- SP_GS_GM_RESULT_R as migration 004 leaves it, plus cash and the five emblem
-- slots. Same rule as above: new parameters go at the end, with defaults, so the
-- call the server already builds keeps working.
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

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
    @o_sp_rtn           INT OUTPUT,
    @o_user_cash        BIGINT = 0 OUTPUT,
    @o_emblem_1         INT = 0 OUTPUT,
    @o_emblem_2         INT = 0 OUTPUT,
    @o_emblem_3         INT = 0 OUTPUT,
    @o_emblem_4         INT = 0 OUTPUT,
    @o_emblem_5         INT = 0 OUTPUT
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
    SET @o_user_cash      = 0;
    SET @o_emblem_1       = 0;
    SET @o_emblem_2       = 0;
    SET @o_emblem_3       = 0;
    SET @o_emblem_4       = 0;
    SET @o_emblem_5       = 0;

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
            @o_user_cash      = ISNULL(user_cash, 0),
            @o_emblem_1       = ISNULL(emblem_01, 0),
            @o_emblem_2       = ISNULL(emblem_02, 0),
            @o_emblem_3       = ISNULL(emblem_03, 0),
            @o_emblem_4       = ISNULL(emblem_04, 0),
            @o_emblem_5       = ISNULL(emblem_05, 0),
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
