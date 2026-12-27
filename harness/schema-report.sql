-- What the database actually contains, in a form that reads well in a job summary.
-- Run with: sqlcmd -S .\SQLEXPRESS -E -d SA2009 -b -i harness/schema-report.sql
SET NOCOUNT ON;

PRINT '=== tables ===';
SELECT t.name AS table_name, COUNT(c.column_id) AS columns
FROM sys.tables t
JOIN sys.columns c ON c.object_id = t.object_id
GROUP BY t.name
ORDER BY t.name;

PRINT '=== columns ===';
SELECT t.name AS table_name, c.column_id, c.name AS column_name,
       ty.name AS type, c.max_length AS len, c.is_nullable AS nullable
FROM sys.tables t
JOIN sys.columns c ON c.object_id = t.object_id
JOIN sys.types ty ON ty.user_type_id = c.user_type_id
ORDER BY t.name, c.column_id;

PRINT '=== procedures ===';
SELECT name FROM sys.procedures ORDER BY name;

PRINT '=== migrations ledger ===';
IF OBJECT_ID(N'dbo.SA_MIGRATIONS', N'U') IS NOT NULL
  SELECT name, LEFT(sha256, 12) AS sha, applied_at FROM dbo.SA_MIGRATIONS ORDER BY name;
ELSE
  PRINT '  (no dbo.SA_MIGRATIONS yet: no migration has run)';

PRINT '=== totals ===';
SELECT (SELECT COUNT(*) FROM sys.tables) AS tables,
       (SELECT COUNT(*) FROM sys.columns) AS columns_all,
       (SELECT COUNT(*) FROM sys.procedures) AS procs;
