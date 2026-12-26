/* ---------------------------------------------------------------------------
   SAP login: the reVo client logs in with a hardware id, packet 17802.
   Run this once on the game database, after 01_schema.sql.

   What it does
     - keeps the mapping hardware id -> user_no in dbo.player_hwid
     - a known hardware id gets its old user_no back
     - a new hardware id gets a new user_no (SAP + six digits)
     - the login itself is then handed to the game's own SP_GS_MB_LOGIN, so
       this path and the normal path 100 end in the same place and return the
       same output parameters. If SP_GS_MB_LOGIN refuses the user_no (an
       account that does not exist in the game tables), the client gets that
       failure code and the server log says so; nothing is invented here.
   --------------------------------------------------------------------------- */

IF OBJECT_ID(N'dbo.player_hwid', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.player_hwid (
        hwid        VARCHAR(17)  NOT NULL,
        user_no     VARCHAR(12)  NOT NULL,
        created_at  DATETIME2(0) NOT NULL CONSTRAINT DF_player_hwid_created DEFAULT SYSDATETIME(),
        last_login  DATETIME2(0) NULL,
        CONSTRAINT PK_player_hwid        PRIMARY KEY (hwid),
        CONSTRAINT UQ_player_hwid_user   UNIQUE (user_no)
    );
END
GO

IF OBJECT_ID(N'dbo.SP_GS_SAP_LOGIN', N'P') IS NOT NULL
    DROP PROCEDURE dbo.SP_GS_SAP_LOGIN;
GO

CREATE PROCEDURE dbo.SP_GS_SAP_LOGIN
    @i_hwid             VARCHAR(17),
    @i_login_flag       INT = 1,
    @i_ipt_ip_addr      VARCHAR(15) = '',
    @i_ServerID         INT = 0,
    @o_user_no          VARCHAR(12) = '' OUTPUT,
    @o_user_nick        VARCHAR(40) = '' OUTPUT,
    @o_a_model_id       INT = 0 OUTPUT,
    @o_a_headskin_id    INT = 0 OUTPUT,
    @o_a_bodyskin_id    INT = 0 OUTPUT,
    @o_b_model_id       INT = 0 OUTPUT,
    @o_b_headskin_id    INT = 0 OUTPUT,
    @o_b_bodyskin_id    INT = 0 OUTPUT,
    @o_conn_no          VARCHAR(16) = '' OUTPUT,
    @o_sp_rtn           INT = -99 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn = -99;

    IF @i_hwid IS NULL OR LEN( LTRIM( RTRIM( @i_hwid ) ) ) = 0
    BEGIN
        SET @o_sp_rtn = -2;
        RETURN;
    END

    SET @i_hwid = LTRIM( RTRIM( @i_hwid ) );

    SELECT @o_user_no = user_no
      FROM dbo.player_hwid
     WHERE hwid = @i_hwid;

    IF @o_user_no IS NULL OR LEN( @o_user_no ) = 0
    BEGIN
        DECLARE @n INT = 0;
        WHILE 1 = 1
        BEGIN
            SET @n = ABS( CHECKSUM( NEWID() ) ) % 900000 + 100000;
            SET @o_user_no = 'SAP' + CAST( @n AS VARCHAR(6) );
            IF NOT EXISTS ( SELECT 1 FROM dbo.player_hwid WHERE user_no = @o_user_no )
                BREAK;
        END

        INSERT INTO dbo.player_hwid ( hwid, user_no )
        VALUES ( @i_hwid, @o_user_no );
    END

    UPDATE dbo.player_hwid
       SET last_login = SYSDATETIME()
     WHERE hwid = @i_hwid;

    EXEC dbo.SP_GS_MB_LOGIN
         @i_user_no      = @o_user_no,
         @i_login_flag   = @i_login_flag,
         @i_ipt_ip_addr  = @i_ipt_ip_addr,
         @i_ServerID     = @i_ServerID,
         @i_comm         = '',
         @o_user_nick    = @o_user_nick     OUTPUT,
         @o_a_model_id   = @o_a_model_id    OUTPUT,
         @o_a_headskin_id= @o_a_headskin_id OUTPUT,
         @o_a_bodyskin_id= @o_a_bodyskin_id OUTPUT,
         @o_b_model_id   = @o_b_model_id    OUTPUT,
         @o_b_headskin_id= @o_b_headskin_id OUTPUT,
         @o_b_bodyskin_id= @o_b_bodyskin_id OUTPUT,
         @o_conn_no      = @o_conn_no       OUTPUT,
         @o_sp_rtn       = @o_sp_rtn        OUTPUT;

    IF @o_sp_rtn IS NULL
        SET @o_sp_rtn = -99;
END
GO
