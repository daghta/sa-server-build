-- SA_LoginEx: the stored procedure the game server calls for the password login.
-- Additive only: it reads SA_USERS, it does not drop or alter any existing table.
-- The server sends the account, the digest the client computed, and its server id.
-- It gets back the password material and the three flags, and refuses anything it
-- must refuse here: an account that does not exist, a banned account, an account
-- that never verified its mail. There is no path that returns 0 for those.
IF OBJECT_ID('dbo.SA_LoginEx', 'P') IS NOT NULL
BEGIN
    DROP PROCEDURE dbo.SA_LoginEx;
END
GO
CREATE PROCEDURE dbo.SA_LoginEx
    @i_account      NVARCHAR(120),
    @i_comm         VARCHAR(600)  = '',
    @i_ServerID     CHAR(4)       = '0001',
    @o_user_nick    NVARCHAR(40)  = NULL OUTPUT,
    @o_conn_no      CHAR(16)      = NULL OUTPUT,
    @o_sp_rtn       INT           = -99 OUTPUT,
    @o_comm         VARCHAR(600)  = NULL OUTPUT,
    @o_pw_salt      VARCHAR(64)   = NULL OUTPUT,
    @o_pw_hash      VARCHAR(64)   = NULL OUTPUT,
    @o_pw_iter      INT           = 0 OUTPUT,
    @o_verified     INT           = 0 OUTPUT,
    @o_banned       INT           = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    -- every output starts closed: nothing is a success until the checks pass
    SET @o_sp_rtn   = -1;
    SET @o_user_nick = '';
    SET @o_conn_no  = '';
    SET @o_comm     = ISNULL(@i_comm, '');
    SET @o_pw_salt  = '';
    SET @o_pw_hash  = '';
    SET @o_pw_iter  = 0;
    SET @o_verified = 0;
    SET @o_banned   = 0;

    IF @i_account IS NULL OR LEN(LTRIM(RTRIM(@i_account))) = 0
    BEGIN
        SET @o_sp_rtn = -2;
        RETURN;
    END

    DECLARE @id     INT,
            @iter   INT,
            @salt   VARBINARY(16),
            @hash   VARBINARY(32),
            @ver    BIT,
            @ban    BIT;

    SELECT TOP 1
           @id   = id,
           @iter = pw_iter,
           @salt = pw_salt,
           @hash = pw_hash,
           @ver  = email_verified,
           @ban  = banned
      FROM dbo.SA_USERS
     WHERE account = LTRIM(RTRIM(@i_account));

    -- 1) no such account
    IF @id IS NULL
    BEGIN
        SET @o_sp_rtn = -2;
        RETURN;
    END

    -- 2) banned
    IF @ban = 1
    BEGIN
        SET @o_banned = 1;
        SET @o_sp_rtn = -3;
        RETURN;
    END

    -- 3) never verified
    IF ISNULL(@ver, 0) = 0
    BEGIN
        SET @o_verified = 0;
        SET @o_sp_rtn = -4;
        RETURN;
    END

    -- the account passed every check: hand back the material, the server compares
    SET @o_verified = 1;
    SET @o_pw_salt  = CONVERT(VARCHAR(64), @salt, 2);
    SET @o_pw_hash  = CONVERT(VARCHAR(64), @hash, 2);
    SET @o_pw_iter  = ISNULL(@iter, 210000);
    SET @o_user_nick = LEFT(ISNULL(@i_account, ''), 40);
    SET @o_conn_no  = LEFT(CONVERT(VARCHAR(16), ABS(CHECKSUM(NEWID()))), 16);
    SET @o_sp_rtn   = 0;

    UPDATE dbo.SA_USERS SET last_login = GETDATE() WHERE id = @id;

    -- the game row, when this database also has MB_USR
    IF OBJECT_ID('dbo.MB_USR', 'U') IS NOT NULL
    BEGIN
        UPDATE dbo.MB_USR
           SET login_flag   = 1,
               login_time   = GETDATE(),
               ipt_ip_addr  = '0.0.0.0',
               ServerID     = @i_ServerID
         WHERE user_no = @i_account;
    END
END
GO
