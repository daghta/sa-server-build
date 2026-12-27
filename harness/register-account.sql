-- harness/register-account.sql
-- Registers the test account the client logs in as, and prints its user_no.
-- Run with: sqlcmd -S .\SQLEXPRESS -E -d SA2009 -i harness\register-account.sql -h -1 -W
-- The stored procedure comes from sql/09_accounts_schema.sql.
SET NOCOUNT ON;

DECLARE @r INT, @u VARCHAR(20);

EXEC dbo.SA_SP_REGISTER
     @account    = N'ci_player',
     @hash       = REPLICATE('a', 64),
     @iterations = 1000,
     @salt       = '0123456789abcdef',
     @o_result   = @r OUTPUT,
     @o_user_no  = @u OUTPUT;

SELECT @r AS result_code, @u AS user_no;
SELECT COUNT(*) AS sa_users_rows FROM dbo.SA_USERS;
