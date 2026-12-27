-- 001: the migration ledger.
--
-- Every migration that runs through harness/apply-migrations.ps1 is recorded here
-- with its sha256, so a second run skips it and a file that changed after it was
-- applied shows up as CHANGED instead of quietly running twice.
--
-- Additive only, and safe to run on a database that already has it.

IF OBJECT_ID(N'dbo.SA_MIGRATIONS', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.SA_MIGRATIONS (
        name       NVARCHAR(200) NOT NULL PRIMARY KEY,
        sha256     CHAR(64)      NOT NULL,
        applied_at DATETIME2(0)  NOT NULL CONSTRAINT DF_SA_MIGRATIONS_applied_at DEFAULT SYSUTCDATETIME()
    );
    PRINT '001: created dbo.SA_MIGRATIONS';
END
ELSE
BEGIN
    PRINT '001: dbo.SA_MIGRATIONS already present';
END
GO
