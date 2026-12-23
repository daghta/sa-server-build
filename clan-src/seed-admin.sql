/* ============================================================
   Admin test account for the 2009 Sudden Attack server.

   Run this against the game database (the one that holds MB_USR,
   GM_RESULT and GM_LEVEL) - not against the web/admin database.

   What it does:
     - creates the account if it is missing, or fixes it if it is there
     - marks it as an admin (MB_USR.user_type = 1)
     - gives it a large balance and experience
     - puts it on the highest rank (67, 대원수)

   Why user_type = 1 matters: SP_GS_GM_RESULT_U hard-codes
   level_no = 67 and level_name = N'대원수' for user_type = 1, so the
   admin keeps the top rank with a real name even when GM_LEVEL has
   no rows. A normal account with an empty GM_LEVEL gets level_no = 0
   and a NULL level_name.

   This build creates the MB_USR row on first login with
   user_no = user_id (SP_MB_USR_R2), so user_no here is the same
   string as user_id.

   Safe to run more than once: it updates instead of duplicating.
   ============================================================ */

SET NOCOUNT ON

DECLARE @user_id    nvarchar(40)  = N'admin'
DECLARE @user_pwd   nvarchar(20)  = N'admin123'
DECLARE @user_nick  nvarchar(40)  = N'Admin'
DECLARE @user_no    varchar(14)   = 'admin'
DECLARE @money      bigint        = 1000000000
DECLARE @exp        bigint        = 100000000
DECLARE @level_no   int           = 67
DECLARE @level_name nvarchar(20)  = N'대원수'

/* ---- the account -------------------------------------------------- */

IF NOT EXISTS (SELECT 1 FROM MB_USR WHERE user_id = @user_id)
BEGIN
	INSERT INTO MB_USR
		( user_no, user_id, user_pwd, user_nick, user_sex, user_type,
		  login_flag, ipt_time, user_age, user_name )
	VALUES
		( @user_no, @user_id, @user_pwd, @user_nick, 'M', 1,
		  0, GETDATE(), 20, N'' )
	PRINT 'MB_USR: account created'
END
ELSE
BEGIN
	UPDATE MB_USR
	   SET user_type = 1,
	       user_pwd  = @user_pwd,
	       user_nick = ISNULL( NULLIF( user_nick, N'' ), @user_nick ),
	       login_flag = 0
	 WHERE user_id = @user_id
	PRINT 'MB_USR: existing account switched to admin'
END

/* ---- its result row: money, exp, top rank ------------------------- */

IF NOT EXISTS (SELECT 1 FROM GM_RESULT WHERE user_no = @user_no)
BEGIN
	INSERT INTO GM_RESULT
		( user_no, user_exp, user_money, kill_cnt, death_cnt,
		  h_kill_cnt, h_death_cnt, win_cnt, lose_cnt, draw_cnt,
		  ipt_time, upt_time, level_no, level_name,
		  max_kill_cnt, max_h_kill_cnt, user_rank )
	VALUES
		( @user_no, @exp, @money, 0, 0,
		  0, 0, 0, 0, 0,
		  GETDATE(), GETDATE(), @level_no, @level_name,
		  0, 0, 0 )
	PRINT 'GM_RESULT: row created'
END
ELSE
BEGIN
	UPDATE GM_RESULT
	   SET user_money = @money,
	       user_exp   = @exp,
	       level_no   = @level_no,
	       level_name = @level_name,
	       upt_time   = GETDATE()
	 WHERE user_no = @user_no
	PRINT 'GM_RESULT: money, exp and rank set'
END

/* ---- show what is there now -------------------------------------- */

SELECT	U.user_no,
		U.user_id,
		U.user_nick,
		U.user_type,
		R.user_money,
		R.user_exp,
		R.level_no,
		R.level_name
FROM	MB_USR U
LEFT OUTER JOIN GM_RESULT R ON R.user_no = U.user_no
WHERE	U.user_id = @user_id
