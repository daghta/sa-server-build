-- harness/register-peer.sql
-- Registers two more accounts for the clan run, because the two things that
-- have to be proven need two different players:
--
--   ci_player2 (1003) has money and no clan, so it can prove a create: a clan
--   costs 30000 and the first account is already in the seeded CI-CLAN.
--
--   ci_player3 (1004) has money and no clan either, and it is the one that
--   applies to CI-CLAN. The leader approves it and the member list then holds
--   two rows, which is the case the clan branch exists for: one row cannot show
--   whether the table parser renders every row or only the first.
--
-- Both are registered the same way harness/register-account.sql registers the
-- first account, then given a nickname, a character and a balance. Neither is
-- put in a clan here: the run does that over the wire.
SET NOCOUNT ON;

DECLARE @r      INT,
        @u      VARCHAR(20),
        @hash   VARCHAR(200),
        @salt   VARCHAR(64);

SET @hash = REPLICATE('a', 64);
SET @salt = '0123456789abcdef';

-- ---- 1003: the account that creates a clan of its own ----
EXEC dbo.SA_SP_REGISTER
     @account    = N'ci_player2',
     @hash       = @hash,
     @iterations = 1000,
     @salt       = @salt,
     @o_result   = @r OUTPUT,
     @o_user_no  = @u OUTPUT;

UPDATE dbo.MB_USR SET user_nick = N'ci_player2' WHERE user_no = CONVERT(INT, @u);

UPDATE dbo.GM_CHARACTER
   SET a_model_id = 1, a_headskin_id = 0, a_bodyskin_id = 0,
       b_model_id = 1, b_headskin_id = 0, b_bodyskin_id = 0
 WHERE user_no = CONVERT(VARCHAR(14), @u)
   AND (a_model_id = -1 OR b_model_id = -1);

UPDATE dbo.GM_RESULT SET user_money = 50000, user_cash = 0, upt_time = GETDATE()
 WHERE user_no = CONVERT(VARCHAR(14), @u);

DELETE FROM dbo.CLAN_MEMBER WHERE user_no = CONVERT(VARCHAR(14), @u);
DELETE FROM dbo.CLAN_APPLY  WHERE user_no = CONVERT(VARCHAR(14), @u);

-- ---- 1004: the account that applies to CI-CLAN ----
EXEC dbo.SA_SP_REGISTER
     @account    = N'ci_player3',
     @hash       = @hash,
     @iterations = 1000,
     @salt       = @salt,
     @o_result   = @r OUTPUT,
     @o_user_no  = @u OUTPUT;

UPDATE dbo.MB_USR SET user_nick = N'ci_player3' WHERE user_no = CONVERT(INT, @u);

UPDATE dbo.GM_CHARACTER
   SET a_model_id = 1, a_headskin_id = 0, a_bodyskin_id = 0,
       b_model_id = 1, b_headskin_id = 0, b_bodyskin_id = 0
 WHERE user_no = CONVERT(VARCHAR(14), @u)
   AND (a_model_id = -1 OR b_model_id = -1);

UPDATE dbo.GM_RESULT SET user_money = 50000, user_cash = 0, upt_time = GETDATE()
 WHERE user_no = CONVERT(VARCHAR(14), @u);

DELETE FROM dbo.CLAN_MEMBER WHERE user_no = CONVERT(VARCHAR(14), @u);
DELETE FROM dbo.CLAN_APPLY  WHERE user_no = CONVERT(VARCHAR(14), @u);

-- what the database now says about both, so the packets can be checked
SELECT M.user_no, M.user_nick, R.user_money,
       (SELECT COUNT(*) FROM dbo.CLAN_MEMBER C WHERE C.user_no = M.user_no) AS clan_rows
  FROM dbo.MB_USR M
  LEFT JOIN dbo.GM_RESULT R ON R.user_no = M.user_no
 WHERE M.user_no IN (1003, 1004);
