/* ---------------------------------------------------------------------------
  10_level_seed.sql

  GM_LEVEL is what SP_GS_GM_LEVEL_R reads and OnLevel builds a table straight
  from its result. An empty table there means a NULL buffer on the server.

  The rows below are the game's own old rank table, 65 experience levels from
  the lowest rank to the highest, taken verbatim from the table that was
  supplied. Nothing here is invented.

  The three leaderboard-position ranks are NOT inserted: the supplied table
  lists them only as comments with no exp range and no top_ratio. They need
  their ratios before they can be added.

  This script first removes the provisional placeholder rows (names of the
  form 'Level N' with an arithmetic exp range), and touches nothing else.
  --------------------------------------------------------------------------- */

DELETE FROM dbo.GM_LEVEL
 WHERE level_name LIKE N'Level %'
   AND from_exp = (seq_no - 1) * 1000
   AND to_exp   = seq_no * 1000;

INSERT INTO GM_LEVEL (seq_no, level_name, from_exp, to_exp, top_ratio) VALUES
(1, N'훈련병', 0, 1782, 0),
(2, N'이병', 1783, 5347, 0),
(3, N'일병', 5348, 10693, 0),
(4, N'상병', 10694, 17822, 0),
(5, N'병장', 17823, 26733, 0),
(6, N'하사 1호봉', 26734, 37425, 0),
(7, N'하사 2호봉', 37426, 49899, 0),
(8, N'하사 3호봉', 49900, 64155, 0),
(9, N'중사 1호봉', 64156, 80194, 0),
(10, N'중사 2호봉', 80195, 98014, 0),
(11, N'중사 3호봉', 98015, 117615, 0),
(12, N'중사 4호봉', 117616, 139356, 0),
(13, N'상사 1호봉', 139357, 163412, 0),
(14, N'상사 2호봉', 163413, 189785, 0),
(15, N'상사 3호봉', 189786, 218297, 0),
(16, N'상사 4호봉', 218298, 249481, 0),
(17, N'상사 5호봉', 249482, 283338, 0),
(18, N'소위 1호봉', 283339, 320759, 0),
(19, N'소위 2호봉', 320760, 364499, 0),
(20, N'소위 3호봉', 364500, 413909, 0),
(21, N'소위 4호봉', 413910, 470609, 0),
(22, N'소위 5호봉', 470610, 534599, 0),
(23, N'소위 6호봉', 534600, 607499, 0),
(24, N'중위 1호봉', 607500, 683639, 0),
(25, N'중위 2호봉', 683640, 763829, 0),
(26, N'중위 3호봉', 763830, 849689, 0),
(27, N'중위 4호봉', 849690, 942839, 0),
(28, N'중위 5호봉', 942840, 1042469, 0),
(29, N'중위 6호봉', 1042470, 1151819, 0),
(30, N'대위 1호봉', 1151820, 1265219, 0),
(31, N'대위 2호봉', 1265220, 1381859, 0),
(32, N'대위 3호봉', 1381860, 1504169, 0),
(33, N'대위 4호봉', 1504170, 1632959, 0),
(34, N'대위 5호봉', 1632960, 1769849, 0),
(35, N'대위 6호봉', 1769850, 1915649, 0),
(36, N'소령 1호봉', 1915650, 2068739, 0),
(37, N'소령 2호봉', 2068740, 2229119, 0),
(38, N'소령 3호봉', 2229120, 2400839, 0),
(39, N'소령 4호봉', 2400840, 2586329, 0),
(40, N'소령 5호봉', 2586330, 2787209, 0),
(41, N'소령 6호봉', 2787210, 3005909, 0),
(42, N'중령 1호봉', 3005910, 3231899, 0),
(43, N'중령 2호봉', 3231900, 3465179, 0),
(44, N'중령 3호봉', 3465180, 3708989, 0),
(45, N'중령 4호봉', 3708990, 3968189, 0),
(46, N'중령 5호봉', 3968190, 4241159, 0),
(47, N'중령 6호봉', 4241160, 4532759, 0),
(48, N'대령 1호봉', 4532760, 4831649, 0),
(49, N'대령 2호봉', 4831650, 5137829, 0),
(50, N'대령 3호봉', 5137830, 5455349, 0),
(51, N'대령 4호봉', 5455350, 5786639, 0),
(52, N'대령 5호봉', 5786640, 6133319, 0),
(53, N'대령 6호봉', 6133320, 8753399, 0),
(54, N'준장', 8753400, 10202399, 0),
(55, N'선임준장', 10202400, 11812399, 0),
(56, N'특무준장', 11812400, 13583399, 0),
(57, N'소장', 13583400, 15988379, 0),
(58, N'선임소장', 15988380, 18660579, 0),
(59, N'특무소장', 18660580, 21599999, 0),
(60, N'중장', 21600000, 25019999, 0),
(61, N'선임중장', 25020000, 28819999, 0),
(62, N'특무중장', 28820000, 32999999, 0),
(63, N'대장', 33000000, 40649999, 0),
(64, N'선임대장', 40650000, 49782449, 0),
(65, N'특무대장', 49782450, 2147483647, 0);
GO

DECLARE @n INT, @lo INT, @hi INT, @bad INT
SELECT @n = COUNT(*), @lo = MIN(seq_no), @hi = MAX(seq_no) FROM dbo.GM_LEVEL
SELECT @bad = COUNT(*) FROM dbo.GM_LEVEL WHERE from_exp > to_exp
PRINT 'GM_LEVEL rows: ' + CONVERT(VARCHAR(10), @n) + ', seq_no ' + CONVERT(VARCHAR(10), @lo) + '..' + CONVERT(VARCHAR(10), @hi)
IF @bad > 0
    THROW 50011, 'GM_LEVEL has a row whose from_exp is greater than to_exp', 1;
IF @n = 0
    THROW 50012, 'GM_LEVEL is empty: the server would crash on OnLevel', 1;
IF (@hi - @lo + 1) <> @n
    PRINT 'WARNING: GM_LEVEL seq_no is not contiguous'
ELSE
    PRINT 'GM_LEVEL seq_no is contiguous'

SELECT TOP 5 seq_no, level_name, from_exp, to_exp, top_ratio FROM dbo.GM_LEVEL ORDER BY seq_no;
GO
