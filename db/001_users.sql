-- SA_USERS: the account table for the game login (email or phone + password).
-- Additive only: nothing here drops or alters an existing table.
IF OBJECT_ID('dbo.SA_USERS', 'U') IS NULL
BEGIN
    EXEC('
    CREATE TABLE dbo.SA_USERS
    (
        id              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_SA_USERS PRIMARY KEY,
        account         NVARCHAR(120)   NOT NULL,
        account_type    TINYINT         NOT NULL CONSTRAINT DF_SA_USERS_type DEFAULT (1),
        email           NVARCHAR(120)   NULL,
        phone           VARCHAR(20)     NULL,
        pw_algo         VARCHAR(24)     NOT NULL CONSTRAINT DF_SA_USERS_algo DEFAULT (''pbkdf2-sha256''),
        pw_iter         INT             NOT NULL CONSTRAINT DF_SA_USERS_iter DEFAULT (210000),
        pw_salt         VARBINARY(16)   NOT NULL,
        pw_hash         VARBINARY(32)   NOT NULL,
        email_verified  BIT             NOT NULL CONSTRAINT DF_SA_USERS_verified DEFAULT (0),
        money_granted   BIT             NOT NULL CONSTRAINT DF_SA_USERS_mgranted DEFAULT (0),
        verify_token    CHAR(64)        NULL,
        verify_expires  DATETIME        NULL,
        is_manager      BIT             NOT NULL CONSTRAINT DF_SA_USERS_manager DEFAULT (0),
        banned          BIT             NOT NULL CONSTRAINT DF_SA_USERS_banned DEFAULT (0),
        created_at      DATETIME        NOT NULL CONSTRAINT DF_SA_USERS_created DEFAULT (GETDATE()),
        last_login      DATETIME        NULL
    )');
END
GO

-- For a database that was created by the first version of this file.
IF COL_LENGTH('dbo.SA_USERS', 'money_granted') IS NULL
BEGIN
    ALTER TABLE dbo.SA_USERS ADD money_granted BIT NOT NULL CONSTRAINT DF_SA_USERS_mgranted DEFAULT (0);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_SA_USERS_account' AND object_id = OBJECT_ID('dbo.SA_USERS'))
BEGIN
    CREATE UNIQUE INDEX UX_SA_USERS_account ON dbo.SA_USERS (account);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_SA_USERS_token' AND object_id = OBJECT_ID('dbo.SA_USERS'))
BEGIN
    CREATE INDEX IX_SA_USERS_token ON dbo.SA_USERS (verify_token);
END
GO

-- The player row is what the game server reads at login: account, the password
-- material, and the flags. No plain password is ever stored.
IF OBJECT_ID('dbo.SA_GetLoginRow', 'P') IS NOT NULL
BEGIN
    DROP PROCEDURE dbo.SA_GetLoginRow;
END
GO
CREATE PROCEDURE dbo.SA_GetLoginRow
    @i_account NVARCHAR(120)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1
           id,
           account,
           pw_algo,
           pw_iter,
           pw_salt,
           pw_hash,
           email_verified,
           money_granted,
           banned,
           is_manager
      FROM dbo.SA_USERS
     WHERE account = @i_account;
END
GO

IF OBJECT_ID('dbo.SA_TouchLogin', 'P') IS NOT NULL
BEGIN
    DROP PROCEDURE dbo.SA_TouchLogin;
END
GO
CREATE PROCEDURE dbo.SA_TouchLogin
    @i_account NVARCHAR(120)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.SA_USERS SET last_login = GETDATE() WHERE account = @i_account;
END
GO
