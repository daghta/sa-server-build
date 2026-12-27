-- harness/seed-106-fields.sql
-- Gives the test account a non-zero value in every field migration 005 added, so
-- the 106 dump after the login shows a real number arriving instead of the zero a
-- fresh account would legitimately carry. $(USER_NO) is replaced by the runner
-- with the user_no harness/register-account.sql printed.
--
-- Nothing here is invented for the packet: these are ordinary rows in the tables
-- the login path reads (GM_RESULT, MB_USR, CLAN, CLAN_MEMBER). The server reads
-- them; it does not know this file exists.
SET NOCOUNT ON;

DECLARE @u VARCHAR(14) = '$(USER_NO)';

IF @u IS NULL OR LEN(@u) = 0
BEGIN
    RAISERROR('seed-106-fields: no user_no', 16, 1);
    RETURN;
END

-- cash and the five emblem slots live on the account's result row
UPDATE dbo.GM_RESULT
   SET user_cash = 1234567,
       -- the shop spends user_money, and a fresh account has none: without a
       -- balance the shop transcript can only prove that a buy is refused
       user_money = 10000,
       emblem_01 = 11,
       emblem_02 = 22,
       emblem_03 = 33,
       emblem_04 = 44,
       emblem_05 = 55,
       upt_time  = GETDATE()
 WHERE user_no = @u;

-- the account type the client draws at 0xBC
UPDATE dbo.MB_USR
   SET user_type = 7
 WHERE user_no = @u;

-- a clan, and this account in it
IF NOT EXISTS (SELECT 1 FROM dbo.CLAN WHERE clan_name = N'CI-CLAN')
    INSERT INTO dbo.CLAN (clan_name, leader_no, max_member)
    VALUES (N'CI-CLAN', @u, 50);

IF NOT EXISTS (SELECT 1 FROM dbo.CLAN_MEMBER WHERE user_no = @u)
    INSERT INTO dbo.CLAN_MEMBER (user_no, clan_no, clan_rank)
    SELECT @u, clan_no, 0 FROM dbo.CLAN WHERE clan_name = N'CI-CLAN';

-- what the database now says, so the packet can be checked against it
SELECT R.user_no,
       R.user_cash,
       R.emblem_01, R.emblem_02, R.emblem_03, R.emblem_04, R.emblem_05,
       U.user_type,
       ISNULL(C.clan_name, '') AS clan_name
  FROM dbo.GM_RESULT R
  JOIN dbo.MB_USR    U ON U.user_no = R.user_no
  LEFT JOIN dbo.CLAN_MEMBER M ON M.user_no = R.user_no
  LEFT JOIN dbo.CLAN        C ON C.clan_no = M.clan_no
 WHERE R.user_no = @u;
