-- harness/register-account2.sql
-- Registers the test account the client logs in as, and prints its user_no.
-- Run with: sqlcmd -S .\SQLEXPRESS -E -d SA2009 -i harness\register-account.sql -h -1 -W
-- The stored procedure comes from sql/09_accounts_schema.sql.
--
-- T-SQL does not allow a function call as an EXEC parameter value, which is why
-- "@hash = REPLICATE('a', 64)" fails to parse with "Incorrect syntax near 'a'".
-- The values go into variables first.
SET NOCOUNT ON;

DECLARE @r      INT,
        @u      VARCHAR(20),
        @hash   VARCHAR(200),
        @salt   VARCHAR(64);

SET @hash = REPLICATE('a', 64);
SET @salt = '0123456789abcdef';

EXEC dbo.SA_SP_REGISTER
     @account    = N'ci_player2',
     @hash       = @hash,
     @iterations = 1000,
     @salt       = @salt,
     @o_result   = @r OUTPUT,
     @o_user_no  = @u OUTPUT;

-- The login procedure refuses the account unless MB_USR.user_nick is set and
-- GM_CHARACTER carries a real character: it writes -1 into the model ids and
-- then rejects its own row, answering 2. Both are fixed here so a 100 reaches
-- the success path instead of the "pick a nickname" prompt.
UPDATE dbo.MB_USR SET user_nick = N'ci_player2' WHERE user_no = CONVERT(INT, @u);

UPDATE dbo.GM_CHARACTER
   SET a_model_id = 1, a_headskin_id = 0, a_bodyskin_id = 0,
       b_model_id = 1, b_headskin_id = 0, b_bodyskin_id = 0
 WHERE user_no = CONVERT(VARCHAR(14), @u)
   AND (a_model_id = -1 OR b_model_id = -1);

SELECT @r AS result_code, @u AS user_no;

SELECT TOP 5 user_no, account FROM dbo.SA_USERS ORDER BY user_no;
SELECT TOP 5 user_no, user_id, user_nick, login_flag FROM dbo.MB_USR ORDER BY user_no;
SELECT TOP 5 user_no, a_model_id, b_model_id FROM dbo.GM_CHARACTER ORDER BY user_no;
SELECT COUNT(*) AS mb_usr_rows FROM dbo.MB_USR;
