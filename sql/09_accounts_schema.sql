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
	@o_user_type		int				OUTPUT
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
   SP_GS_MB_LOGIN calls SALOGDB.dbo.SP_GM_CONN_LOG_C, the login log in the
   separate log database. That procedure is NOT in the dump we have (the dump
   carries GM_CONN_LOG's table but not the log database's procedure).

   STUB, and it says so: this only satisfies the call so the login path can be
   exercised. It writes nothing. Replace it with the real procedure the moment
   the log database script is available.
   --------------------------------------------------------------------------- */
IF DB_ID(N'SALOGDB') IS NULL
    CREATE DATABASE SALOGDB
GO
IF OBJECT_ID(N'SALOGDB.dbo.GM_CONN_LOG', N'U') IS NULL
BEGIN
    SELECT TOP 0 * INTO SALOGDB.dbo.GM_CONN_LOG FROM dbo.GM_CONN_LOG
END
GO
IF OBJECT_ID(N'SALOGDB.dbo.SP_GM_CONN_LOG_C', N'P') IS NOT NULL
    EXEC SALOGDB.sys.sp_executesql N'DROP PROCEDURE dbo.SP_GM_CONN_LOG_C'
GO
CREATE PROCEDURE SALOGDB.dbo.SP_GM_CONN_LOG_C
    @i_linked       VARCHAR(40)  = NULL,
    @i_user_no      VARCHAR(20)  = NULL,
    @i_ServerID     CHAR(4)      = NULL,
    @i_flag         CHAR(1)      = NULL,
    @i_login_flag   INT          = 0,
    @i_ip_addr      VARCHAR(15)  = NULL,
    @i_time         DATETIME     = NULL,
    @i_comm         VARCHAR(600) = NULL,
    @o_conn_no      CHAR(16)     = NULL OUTPUT,
    @o_sp_rtn       INT          = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON
    SET @o_conn_no = ''
    SET @o_sp_rtn  = 0
END
GO
