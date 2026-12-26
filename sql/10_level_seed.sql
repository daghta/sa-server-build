/* ---------------------------------------------------------------------------
  10_level_seed.sql

  GM_LEVEL is what SP_GS_GM_LEVEL_R reads, and OnLevel on the server builds a
  table straight out of its result. With GM_LEVEL empty the procedure returns
  an empty string, the server gets a NULL buffer and dies with an access
  violation inside Table::Provider::Capture. The crash is the symptom; the
  empty table is the cause.

  PROVISIONAL DATA. These rows are a placeholder ladder, not the game's own
  numbers: from_exp and to_exp are a plain arithmetic sequence and the names
  are neutral. Replace them with the real level table as soon as it is
  available - nothing else in this script depends on the values.

  Columns, from the dump: seq_no, level_name, from_exp, to_exp, top_ratio.
  --------------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM dbo.GM_LEVEL)
BEGIN
    INSERT INTO dbo.GM_LEVEL (seq_no, level_name, from_exp, to_exp, top_ratio)
    SELECT  n.seq_no,
            N'Level ' + CONVERT(NVARCHAR(10), n.seq_no),
            (n.seq_no - 1) * 1000,
            n.seq_no * 1000,
            0.000
      FROM  (SELECT TOP (30) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS seq_no
               FROM sys.all_objects) n
     ORDER BY n.seq_no

    PRINT 'GM_LEVEL: 30 provisional rows inserted (replace with the real level table)'
END
ELSE
    PRINT 'GM_LEVEL already has rows: left alone'
GO

DECLARE @n INT
SELECT @n = COUNT(*) FROM dbo.GM_LEVEL
IF @n = 0
    THROW 50010, 'GM_LEVEL is still empty: the server will crash on OnLevel', 1;

PRINT 'GM_LEVEL rows: ' + CONVERT(VARCHAR(10), @n);
GO
