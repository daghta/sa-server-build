-- harness/register-peer3.sql
-- The third account, for the clan run's approve step.
--
-- harness/register-account2.sql already registers ci_player2 (1003) for the room
-- transcript and exports its user_no. The clan transcript needs two peers on top
-- of the first account:
--
--   1003 creates a clan of its own, so it needs the 30000 the clan costs.
--   1004 applies to CI-CLAN, which 1002 leads, and the leader approves it. The
--        member list then holds two rows, which is the case the clan patch exists
--        for: one row cannot show whether the table parser renders every row.
--
-- This file therefore only registers 1004, and then puts both peers in a known
-- state (no clan, no application, 50000 to spend) whether they were just created
-- or already there from an earlier run. It is safe to run after
-- register-account2.sql: it never registers an account that already exists.
SET NOCOUNT ON;

DECLARE @r      INT,
        @u      VARCHAR(20),
        @hash   VARCHAR(200),
        @salt   VARCHAR(64);

SET @hash = REPLICATE('a', 64);
SET @salt = '0123456789abcdef';

-- ---- 1004: the account that applies to CI-CLAN ----
IF NOT EXISTS (SELECT 1 FROM dbo.SA_USERS WHERE account = N'ci_player3')
BEGIN
    EXEC dbo.SA_SP_REGISTER
         @account    = N'ci_player3',
         @hash       = @hash,
         @iterations = 1000,
         @salt       = @salt,
         @o_result   = @r OUTPUT,
         @o_user_no  = @u OUTPUT;
END
ELSE
BEGIN
    SELECT @u = CONVERT(VARCHAR(20), user_no) FROM dbo.SA_USERS WHERE account = N'ci_player3';
    SET @r = 3;   -- 3 = already there, the same code the first registration reports
END

IF @u IS NULL
BEGIN
    SELECT -1 AS result_code, NULL AS user_no;
    RAISERROR('ci_player3 could not be registered', 16, 1);
    RETURN;
END

-- The login procedure refuses an account without a nickname and a real
-- character, so both are set here, exactly as register-account2.sql does.
UPDATE dbo.MB_USR SET user_nick = N'ci_player3' WHERE user_no = CONVERT(INT, @u);

UPDATE dbo.GM_CHARACTER
   SET a_model_id = 1, a_headskin_id = 0, a_bodyskin_id = 0,
       b_model_id = 1, b_headskin_id = 0, b_bodyskin_id = 0
 WHERE user_no = CONVERT(VARCHAR(14), @u)
   AND (a_model_id = -1 OR b_model_id = -1);

-- Both peers: no clan, no pending application, and enough money for a clan.
DELETE FROM dbo.CLAN_MEMBER WHERE user_no IN (CONVERT(VARCHAR(14), @u), '1003');
DELETE FROM dbo.CLAN_APPLY  WHERE user_no IN (CONVERT(VARCHAR(14), @u), '1003');

UPDATE dbo.GM_RESULT
   SET user_money = 50000, user_cash = 0, upt_time = GETDATE()
 WHERE user_no IN (CONVERT(VARCHAR(14), @u), '1003');

-- what the database now says about both, so the packets can be checked
SELECT M.user_no, M.user_nick, R.user_money,
       (SELECT COUNT(*) FROM dbo.CLAN_MEMBER C WHERE C.user_no = M.user_no) AS clan_rows
  FROM dbo.MB_USR M
  LEFT JOIN dbo.GM_RESULT R ON R.user_no = M.user_no
 WHERE M.user_no IN ('1003', CONVERT(VARCHAR(14), @u));
