-- 009_login_flag_sweep.sql
--
-- The startup sweep the server runs before anyone can log in.
--
-- SP_GS_MB_LOGIN refuses an account whose MB_USR.login_flag is not 0, and only
-- SP_GS_MB_LOGOUT clears it. A server that dies while a player is connected
-- never runs that player's logout, so the flag stays set in the database and the
-- player is locked out of their own account until someone clears it by hand -
-- the login comes back with result 1 and the server drops the peer to CLOSING.
--
-- At process start no session can be live, so every set flag is stale and
-- clearing them all is safe. The server calls this once, in OnServerStart,
-- before the first level or rank query, and logs the result.
--
-- Additive and safe to re-run: CREATE OR ALTER, no table is touched.

IF OBJECT_ID(N'dbo.SP_GS_GM_LOGIN_CLEAR_U', N'P') IS NOT NULL
    DROP PROCEDURE dbo.SP_GS_GM_LOGIN_CLEAR_U
GO

CREATE PROCEDURE dbo.SP_GS_GM_LOGIN_CLEAR_U
    @o_sp_rtn       INT             OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        UPDATE dbo.MB_USR
           SET login_flag = 0
         WHERE login_flag <> 0;

        PRINT 'SP_GS_GM_LOGIN_CLEAR_U: cleared ' + CAST(@@ROWCOUNT AS VARCHAR(20)) + ' stale login flag(s)';

        SET @o_sp_rtn = 0;
    END TRY
    BEGIN CATCH
        PRINT 'SP_GS_GM_LOGIN_CLEAR_U: ' + ERROR_MESSAGE();
        SET @o_sp_rtn = -99;
    END CATCH
END
GO

PRINT '009: SP_GS_GM_LOGIN_CLEAR_U ready';
GO
