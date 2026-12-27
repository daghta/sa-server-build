-- harness/register-account.sql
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
     @account    = N'ci_player',
     @hash       = @hash,
     @iterations = 1000,
     @salt       = @salt,
     @o_result   = @r OUTPUT,
     @o_user_no  = @u OUTPUT;

-- the login procedure refuses an account with an empty nickname (it answers 2,
-- and the server then asks the client for a nickname instead of logging in),
-- so give the test account one
UPDATE dbo.MB_USR SET user_nick = N'ci_player' WHERE user_no = CONVERT(INT, @u);

SELECT @r AS result_code, @u AS user_no;

SELECT TOP 5 user_no, account FROM dbo.SA_USERS ORDER BY user_no;
SELECT TOP 5 user_no, user_id, user_nick, login_flag FROM dbo.MB_USR ORDER BY user_no;
SELECT COUNT(*) AS mb_usr_rows FROM dbo.MB_USR;
