-- 003: SP_GS_GM_RANK_R now builds the string the client draws.
--
-- From the SAREVO binary: the client splits @o_result_str on a bare 0x0D, uses at
-- most four tokens, gives them no meaning of its own and draws the first in green
-- and the next three in light blue - so the first line is a header. There is no
-- \n anywhere in the string.
--
-- The output parameter is VARCHAR(256) and SN_Ranking's text field is char[257],
-- so the whole string has to stay under 256 bytes here. Growing that to the
-- binary's 1040-byte four-slot buffer is a separate change to Share/Packet and
-- the parameter, not part of this migration.
--
-- @o_sp_rtn must be 0 or the server never sends 109.

CREATE OR ALTER PROCEDURE dbo.SP_GS_GM_RANK_R
    @o_result_str   VARCHAR(256) OUTPUT,
    @o_sp_rtn       INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @s      VARCHAR(256);
    DECLARE @line   VARCHAR(80);
    DECLARE @nick   NVARCHAR(40);
    DECLARE @exp    BIGINT;
    DECLARE @n      INT;

    SET @s = 'Ranking';
    SET @n = 0;

    DECLARE rank_cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT TOP 3 ISNULL(u.user_nick, ''), ISNULL(r.user_exp, 0)
          FROM dbo.GM_RESULT r
          JOIN dbo.MB_USR u ON u.user_no = r.user_no
         WHERE ISNULL(u.user_nick, '') <> ''
         ORDER BY ISNULL(r.user_exp, 0) DESC, r.user_no;

    OPEN rank_cur;
    FETCH NEXT FROM rank_cur INTO @nick, @exp;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @n = @n + 1;
        SET @line = CONVERT(VARCHAR(10), @n) + '. ' + CONVERT(VARCHAR(40), @nick) + ' ' + CONVERT(VARCHAR(20), @exp);
        IF (DATALENGTH(@s) + 1 + DATALENGTH(@line)) < 256
            SET @s = @s + CHAR(13) + @line;
        ELSE
            BREAK;
        FETCH NEXT FROM rank_cur INTO @nick, @exp;
    END
    CLOSE rank_cur;
    DEALLOCATE rank_cur;

    SET @o_result_str = @s;
    SET @o_sp_rtn = 0;
END
GO
