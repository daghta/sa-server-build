-- harness/seed-achieve-counters.sql
-- Gives the test account one row in every record-page slot, so the four counter
-- packets carry real numbers instead of the zeros a fresh account legitimately
-- has. $(USER_NO) is replaced by the runner with the user_no that
-- harness/register-account.sql printed.
--
-- The values are chosen so the grouping is visible in the frames: 11-16 for
-- 661 (rows 0-5), 21-24 for 662 (rows 6-9), 31-36 for 663 (rows 10-15) and
-- 41-45 for 664 (rows 16-20). If a packet is built from the wrong slice of the
-- procedure's answer, the numbers say so.
--
-- These are ordinary rows in the table migration 009 creates. The server reads
-- them the same way it reads any account's; it does not know this file exists.
SET NOCOUNT ON;

DECLARE @u VARCHAR(14) = '$(USER_NO)';

IF @u IS NULL OR LEN(@u) = 0
BEGIN
    RAISERROR('seed-achieve-counters: no user_no', 16, 1);
    RETURN;
END

DELETE FROM dbo.ACHIEVE_COUNTER WHERE user_no = @u;

INSERT INTO dbo.ACHIEVE_COUNTER (user_no, slot, value)
SELECT @u, S.slot, S.value
FROM ( SELECT  0 AS slot, 11 AS value UNION ALL SELECT  1, 12 UNION ALL SELECT  2, 13
       UNION ALL SELECT  3, 14 UNION ALL SELECT  4, 15 UNION ALL SELECT  5, 16
       UNION ALL SELECT  6, 21 UNION ALL SELECT  7, 22 UNION ALL SELECT  8, 23
       UNION ALL SELECT  9, 24
       UNION ALL SELECT 10, 31 UNION ALL SELECT 11, 32 UNION ALL SELECT 12, 33
       UNION ALL SELECT 13, 34 UNION ALL SELECT 14, 35 UNION ALL SELECT 15, 36
       UNION ALL SELECT 16, 41 UNION ALL SELECT 17, 42 UNION ALL SELECT 18, 43
       UNION ALL SELECT 19, 44 UNION ALL SELECT 20, 45 ) S;

SELECT 'seeded ' + CAST(COUNT(*) AS varchar(4)) + ' counter rows for ' + @u
FROM dbo.ACHIEVE_COUNTER WHERE user_no = @u;
