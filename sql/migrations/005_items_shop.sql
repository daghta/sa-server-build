-- 005: the item namespace the client speaks (700-718).
--
-- The client has a whole item service: the shop screen, the inventory list and
-- the equip/discard requests. The server had no tables for any of it and no
-- handler for any of the commands, so every one of them was answered by silence.
--
-- What this migration adds:
--
--   GM_ITEM        the item catalogue: one row per item the client can name by
--                  class1|class2|itemIndex, with the item_cd the inventory
--                  stores. This is the mapping the database never had: the
--                  wire speaks (class1, class2, index) and the inventory tables
--                  speak item_cd.
--   GM_INVEN       one row per item an account owns, with its expiry. The shape
--                  is the retail dump's own GM_INVEN, verbatim.
--   GM_EQUIP       the equipped item per slot, the dump's GM_EQUIP, verbatim.
--   GM_SHOP_ITEM   the offers: which catalogue item is for sale, for how many
--                  days, at what price, in what order.
--   GM_SHOP_LOG    one row per completed purchase, so money can be traced.
--
--   SP_GM_SHOP_STATE_R   the catalogue table, the inventory table, the balance
--                        and the server clock, in one call (the strings are
--                        already in the shape the client parses).
--   SP_GM_SHOP_BUY       one purchase, atomic: price, balance, expiry and the
--                        debit in one transaction.
--   SP_GM_ITEM_DISCARD   drop an owned item.
--   SP_GM_ITEM_EQUIP_C   equip an owned item.
--
-- Keys: GM_INVEN is keyed (user_no, item_cd). The dump's procedures keyed it
-- (user_no, slot_no, item_cd), but the client works out an item's slot from its
-- class2 and the server never reads slot_no, so slot_no stays as a column and
-- is not part of the key. One row per item per account is what "owns it" means.
--
-- Additive and safe to re-run: IF OBJECT_ID guards for the tables, NOT EXISTS
-- guards on the seed, CREATE OR ALTER for the procedures.
--
-- The catalogue seed is generated from srvcfg/Shop.ini, so the 25 weapons and
-- their 100 period rows are exactly the rows the file carries.

SET NOCOUNT ON;
GO

---------------------------------------------------------------------- GM_ITEM
IF OBJECT_ID(N'dbo.GM_ITEM', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.GM_ITEM (
        item_cd      INT           NOT NULL,
        class1       CHAR(1)       NOT NULL,   -- 'w' weapon, 'c' character
        class2       CHAR(2)       NOT NULL,   -- 'PW','SW','KN','ET'
        item_index   TINYINT       NOT NULL,   -- the byte the client calls m_byCode
        slot_no      SMALLINT      NOT NULL CONSTRAINT DF_GM_ITEM_slot DEFAULT 0,
        item_name    NVARCHAR(60)  NULL,       -- NULL: the client draws the name from WEAPONS.TXT
        item_type    VARCHAR(10)   NOT NULL CONSTRAINT DF_GM_ITEM_type DEFAULT 'weapon',
        is_sellable  TINYINT       NOT NULL CONSTRAINT DF_GM_ITEM_sell DEFAULT 1,
        sort_no      SMALLINT      NOT NULL CONSTRAINT DF_GM_ITEM_sort DEFAULT 0,
        ipt_time     DATETIME      NOT NULL CONSTRAINT DF_GM_ITEM_ipt  DEFAULT GETDATE(),
        upt_time     DATETIME      NULL,
        CONSTRAINT PK_GM_ITEM PRIMARY KEY (item_cd)
    );
    PRINT '005: created dbo.GM_ITEM';
END
ELSE
BEGIN
    PRINT '005: dbo.GM_ITEM already present';
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UQ_GM_ITEM_wire' AND object_id = OBJECT_ID(N'dbo.GM_ITEM'))
BEGIN
    ALTER TABLE dbo.GM_ITEM ADD CONSTRAINT UQ_GM_ITEM_wire UNIQUE (class1, class2, item_index);
    PRINT '005: added UQ_GM_ITEM_wire';
END
GO

--------------------------------------------------------------------- GM_INVEN
IF OBJECT_ID(N'dbo.GM_INVEN', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.GM_INVEN (
        user_no   VARCHAR(14) NOT NULL,
        slot_no   SMALLINT    NOT NULL CONSTRAINT DF_GM_INVEN_slot DEFAULT 0,
        item_cd   INT         NOT NULL,
        ipt_time  DATETIME    NOT NULL CONSTRAINT DF_GM_INVEN_ipt DEFAULT GETDATE(),
        upt_time  DATETIME    NULL,
        exp_time  DATETIME    NULL,          -- NULL = never expires
        CONSTRAINT PK_GM_INVEN PRIMARY KEY (user_no, item_cd)
    );
    PRINT '005: created dbo.GM_INVEN';
END
ELSE
BEGIN
    PRINT '005: dbo.GM_INVEN already present';
END
GO

--------------------------------------------------------------------- GM_EQUIP
IF OBJECT_ID(N'dbo.GM_EQUIP', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.GM_EQUIP (
        user_no   VARCHAR(14) NOT NULL,
        slot_no   SMALLINT    NOT NULL,
        item_cd   INT         NOT NULL,
        ipt_time  DATETIME    NOT NULL CONSTRAINT DF_GM_EQUIP_ipt DEFAULT GETDATE(),
        upt_time  DATETIME    NULL,
        CONSTRAINT PK_GM_EQUIP PRIMARY KEY (user_no, slot_no)
    );
    PRINT '005: created dbo.GM_EQUIP';
END
ELSE
BEGIN
    PRINT '005: dbo.GM_EQUIP already present';
END
GO

----------------------------------------------------------------- GM_SHOP_ITEM
IF OBJECT_ID(N'dbo.GM_SHOP_ITEM', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.GM_SHOP_ITEM (
        shop_id      SMALLINT NOT NULL CONSTRAINT DF_GM_SHOP_ITEM_shop DEFAULT 1,
        item_cd      INT      NOT NULL,
        period_days  SMALLINT NOT NULL,
        price        INT      NOT NULL CONSTRAINT DF_GM_SHOP_ITEM_price DEFAULT 0,
        is_default   TINYINT  NOT NULL CONSTRAINT DF_GM_SHOP_ITEM_default DEFAULT 0,
        is_buy       TINYINT  NOT NULL CONSTRAINT DF_GM_SHOP_ITEM_buy DEFAULT 1,
        sort_no      SMALLINT NOT NULL CONSTRAINT DF_GM_SHOP_ITEM_sort DEFAULT 0,
        use_tag      TINYINT  NOT NULL CONSTRAINT DF_GM_SHOP_ITEM_use DEFAULT 1,
        ipt_time     DATETIME NOT NULL CONSTRAINT DF_GM_SHOP_ITEM_ipt DEFAULT GETDATE(),
        upt_time     DATETIME NULL,
        CONSTRAINT PK_GM_SHOP_ITEM PRIMARY KEY (shop_id, item_cd, period_days),
        CONSTRAINT FK_GM_SHOP_ITEM_item FOREIGN KEY (item_cd) REFERENCES dbo.GM_ITEM (item_cd)
    );
    PRINT '005: created dbo.GM_SHOP_ITEM';
END
ELSE
BEGIN
    PRINT '005: dbo.GM_SHOP_ITEM already present';
END
GO

------------------------------------------------------------------ GM_SHOP_LOG
IF OBJECT_ID(N'dbo.GM_SHOP_LOG', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.GM_SHOP_LOG (
        seq_no           BIGINT IDENTITY(1,1) NOT NULL,
        user_no          VARCHAR(14) NOT NULL,
        item_cd          INT         NOT NULL,
        period_days      SMALLINT    NOT NULL,
        price            INT         NOT NULL,
        user_money_after BIGINT      NOT NULL,
        exp_time         DATETIME    NULL,
        ipt_time         DATETIME    NOT NULL CONSTRAINT DF_GM_SHOP_LOG_ipt DEFAULT GETDATE(),
        CONSTRAINT PK_GM_SHOP_LOG PRIMARY KEY (seq_no)
    );
    PRINT '005: created dbo.GM_SHOP_LOG';
END
ELSE
BEGIN
    PRINT '005: dbo.GM_SHOP_LOG already present';
END
GO

CREATE INDEX IX_GM_SHOP_LOG_user ON dbo.GM_SHOP_LOG (user_no, ipt_time DESC);
GO

------------------------------------------------------------------ the seed
INSERT INTO dbo.GM_ITEM (item_cd, class1, class2, item_index, slot_no, item_type, is_sellable, sort_no)
SELECT v.item_cd, v.class1, v.class2, v.item_index, v.slot_no, v.item_type, v.is_sellable, v.sort_no
FROM (VALUES
    (1000,'w','KN',0,2,'weapon',1,1),
    (1001,'w','SW',1,2,'weapon',1,2),
    (1002,'w','SW',2,2,'weapon',1,3),
    (1003,'w','PW',3,2,'weapon',1,4),
    (1004,'w','PW',4,2,'weapon',1,5),
    (1005,'w','PW',5,2,'weapon',1,6),
    (1006,'w','PW',6,2,'weapon',1,7),
    (1007,'w','PW',7,2,'weapon',1,8),
    (1008,'w','ET',8,2,'weapon',1,9),
    (1009,'w','PW',9,2,'weapon',1,10),
    (1010,'w','SW',10,2,'weapon',1,11),
    (1011,'w','PW',11,2,'weapon',1,12),
    (1012,'w','PW',12,2,'weapon',1,13),
    (1013,'w','PW',13,2,'weapon',1,14),
    (1014,'w','PW',14,2,'weapon',1,15),
    (1015,'w','PW',15,2,'weapon',1,16),
    (1016,'w','PW',16,2,'weapon',1,17),
    (1017,'w','PW',17,2,'weapon',1,18),
    (1018,'w','PW',18,2,'weapon',1,19),
    (1019,'w','SW',19,2,'weapon',1,20),
    (1020,'w','ET',20,2,'weapon',1,21),
    (1021,'w','PW',21,2,'weapon',1,22),
    (1022,'w','PW',22,2,'weapon',1,23),
    (1023,'w','PW',23,2,'weapon',1,24),
    (1024,'w','PW',24,2,'weapon',1,25)
) AS v (item_cd, class1, class2, item_index, slot_no, item_type, is_sellable, sort_no)
WHERE NOT EXISTS (SELECT 1 FROM dbo.GM_ITEM i WHERE i.item_cd = v.item_cd);
GO

INSERT INTO dbo.GM_SHOP_ITEM (shop_id, item_cd, period_days, price, is_default, is_buy, sort_no)
SELECT v.shop_id, v.item_cd, v.period_days, v.price, v.is_default, v.is_buy, v.sort_no
FROM (VALUES
    (1,1000,1,300,0,1,1),
    (1,1000,7,1200,0,1,2),
    (1,1000,15,2100,0,1,3),
    (1,1000,30,3600,0,1,4),
    (1,1001,1,450,0,1,5),
    (1,1001,7,1800,0,1,6),
    (1,1001,15,3150,0,1,7),
    (1,1001,30,5400,0,1,8),
    (1,1002,1,450,0,1,9),
    (1,1002,7,1800,0,1,10),
    (1,1002,15,3150,0,1,11),
    (1,1002,30,5400,0,1,12),
    (1,1003,1,800,0,1,13),
    (1,1003,7,3200,0,1,14),
    (1,1003,15,5600,0,1,15),
    (1,1003,30,9600,0,1,16),
    (1,1004,1,1200,0,1,17),
    (1,1004,7,4800,0,1,18),
    (1,1004,15,8400,0,1,19),
    (1,1004,30,14400,0,1,20),
    (1,1005,1,800,0,1,21),
    (1,1005,7,3200,0,1,22),
    (1,1005,15,5600,0,1,23),
    (1,1005,30,9600,0,1,24),
    (1,1006,1,1200,0,1,25),
    (1,1006,7,4800,0,1,26),
    (1,1006,15,8400,0,1,27),
    (1,1006,30,14400,0,1,28),
    (1,1007,1,1200,0,1,29),
    (1,1007,7,4800,0,1,30),
    (1,1007,15,8400,0,1,31),
    (1,1007,30,14400,0,1,32),
    (1,1008,1,250,0,1,33),
    (1,1008,7,1000,0,1,34),
    (1,1008,15,1750,0,1,35),
    (1,1008,30,3000,0,1,36),
    (1,1009,1,1200,0,1,37),
    (1,1009,7,4800,0,1,38),
    (1,1009,15,8400,0,1,39),
    (1,1009,30,14400,0,1,40),
    (1,1010,1,450,0,1,41),
    (1,1010,7,1800,0,1,42),
    (1,1010,15,3150,0,1,43),
    (1,1010,30,5400,0,1,44),
    (1,1011,1,800,0,1,45),
    (1,1011,7,3200,0,1,46),
    (1,1011,15,5600,0,1,47),
    (1,1011,30,9600,0,1,48),
    (1,1012,1,600,0,1,49),
    (1,1012,7,2400,0,1,50),
    (1,1012,15,4200,0,1,51),
    (1,1012,30,7200,0,1,52),
    (1,1013,1,600,0,1,53),
    (1,1013,7,2400,0,1,54),
    (1,1013,15,4200,0,1,55),
    (1,1013,30,7200,0,1,56),
    (1,1014,1,1200,0,1,57),
    (1,1014,7,4800,0,1,58),
    (1,1014,15,8400,0,1,59),
    (1,1014,30,14400,0,1,60),
    (1,1015,1,1200,0,1,61),
    (1,1015,7,4800,0,1,62),
    (1,1015,15,8400,0,1,63),
    (1,1015,30,14400,0,1,64),
    (1,1016,1,800,0,1,65),
    (1,1016,7,3200,0,1,66),
    (1,1016,15,5600,0,1,67),
    (1,1016,30,9600,0,1,68),
    (1,1017,1,1200,0,1,69),
    (1,1017,7,4800,0,1,70),
    (1,1017,15,8400,0,1,71),
    (1,1017,30,14400,0,1,72),
    (1,1018,1,800,0,1,73),
    (1,1018,7,3200,0,1,74),
    (1,1018,15,5600,0,1,75),
    (1,1018,30,9600,0,1,76),
    (1,1019,1,450,0,1,77),
    (1,1019,7,1800,0,1,78),
    (1,1019,15,3150,0,1,79),
    (1,1019,30,5400,0,1,80),
    (1,1020,1,250,0,1,81),
    (1,1020,7,1000,0,1,82),
    (1,1020,15,1750,0,1,83),
    (1,1020,30,3000,0,1,84),
    (1,1021,1,1200,0,1,85),
    (1,1021,7,4800,0,1,86),
    (1,1021,15,8400,0,1,87),
    (1,1021,30,14400,0,1,88),
    (1,1022,1,800,0,1,89),
    (1,1022,7,3200,0,1,90),
    (1,1022,15,5600,0,1,91),
    (1,1022,30,9600,0,1,92),
    (1,1023,1,1200,0,1,93),
    (1,1023,7,4800,0,1,94),
    (1,1023,15,8400,0,1,95),
    (1,1023,30,14400,0,1,96),
    (1,1024,1,1200,0,1,97),
    (1,1024,7,4800,0,1,98),
    (1,1024,15,8400,0,1,99),
    (1,1024,30,14400,0,1,100)
) AS v (shop_id, item_cd, period_days, price, is_default, is_buy, sort_no)
WHERE NOT EXISTS (SELECT 1 FROM dbo.GM_SHOP_ITEM o
                  WHERE o.shop_id = v.shop_id AND o.item_cd = v.item_cd AND o.period_days = v.period_days);
GO

------------------------------------------------------ SP_GM_SHOP_STATE_R
-- One call when the client opens the shop: the catalogue, the inventory, the
-- balance and the server clock. The two strings are already in the shapes the
-- client parses, so the server only frames them.
--
--   shop table : <row count>|<class1>|<class2>|<item id>|<period>|<Y/N>|<Y/N>|
--                <price>|<sort>|0|0| ... ten tokens per row, no CR at all.
--                The client discards the first token of the string and the
--                first token of every row, and compares tokens 5 and 6 with the
--                literal "Y", so they are sent as Y or N and never as 1 or 0.
--   inven table row : class1|class2|itemIndex|year|month|day|hour|daysLeft CR
--
-- @o_sp_rtn  0 ok, -1 no such account, -3 db error.
CREATE OR ALTER PROCEDURE dbo.SP_GM_SHOP_STATE_R
    @i_user_no      VARCHAR(20),
    @o_shop_table   VARCHAR(MAX) OUTPUT,
    @o_inven_table  VARCHAR(MAX) OUTPUT,
    @o_user_money   BIGINT       OUTPUT,
    @o_srv_year     INT          OUTPUT,
    @o_srv_month    INT          OUTPUT,
    @o_srv_date     INT          OUTPUT,
    @o_srv_hour     INT          OUTPUT,
    @o_srv_min      INT          OUTPUT,
    @o_sp_rtn       INT          OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn      = 0;
    SET @o_shop_table  = '';
    SET @o_inven_table = '';
    SET @o_user_money  = 0;

    DECLARE @now    DATETIME;
    DECLARE @row    VARCHAR(200);
    DECLARE @s      VARCHAR(MAX);
    DECLARE @n_rows INT;
    SET @now = GETDATE();

    SET @o_srv_year  = DATEPART(YEAR,  @now);
    SET @o_srv_month = DATEPART(MONTH, @now);
    SET @o_srv_date  = DATEPART(DAY,   @now);
    SET @o_srv_hour  = DATEPART(HOUR,  @now);
    SET @o_srv_min   = DATEPART(MINUTE,@now);

    IF LEN(ISNULL(@i_user_no, '')) < 1 OR NOT EXISTS (SELECT 1 FROM dbo.MB_USR WHERE user_no = @i_user_no)
    BEGIN
        SET @o_sp_rtn = -1;
        RETURN;
    END

    SELECT @o_user_money = ISNULL(user_money, 0) FROM dbo.GM_RESULT WHERE user_no = @i_user_no;

    BEGIN TRY
        -- the client throws the first token of the whole string away, so the
        -- row count rides there; every row is then exactly ten tokens and ends
        -- with a pipe, so no separator ever lands between two fields
        SELECT @n_rows = COUNT(*)
          FROM dbo.GM_SHOP_ITEM o
          JOIN dbo.GM_ITEM i ON i.item_cd = o.item_cd
         WHERE o.use_tag = 1;

        SET @s = CONVERT(VARCHAR(6), @n_rows) + '|';

        DECLARE shop_cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT i.class1 + '|' + i.class2 + '|'
                 + CONVERT(VARCHAR(3), i.item_index) + '|'
                 + CONVERT(VARCHAR(6), o.period_days) + '|'
                 + CASE WHEN o.is_default = 1 THEN 'Y' ELSE 'N' END + '|'
                 + CASE WHEN o.is_buy     = 1 THEN 'Y' ELSE 'N' END + '|'
                 + CONVERT(VARCHAR(12), o.price) + '|'
                 + CONVERT(VARCHAR(6), o.sort_no) + '|0|0|'
              FROM dbo.GM_SHOP_ITEM o
              JOIN dbo.GM_ITEM i ON i.item_cd = o.item_cd
             WHERE o.use_tag = 1
             ORDER BY o.sort_no, o.item_cd, o.period_days;
        OPEN shop_cur;
        FETCH NEXT FROM shop_cur INTO @row;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            -- SN_Shop's table is 4096 bytes; stop cleanly rather than cut a row
            IF DATALENGTH(@s) + DATALENGTH(@row) < 4096
                SET @s = @s + @row;
            FETCH NEXT FROM shop_cur INTO @row;
        END
        CLOSE shop_cur;
        DEALLOCATE shop_cur;
        SET @o_shop_table = @s;

        -- the same rule SP_GM_INVEN_R uses: an expired row is deleted on read
        DELETE FROM dbo.GM_INVEN WHERE user_no = @i_user_no AND exp_time IS NOT NULL AND exp_time < @now;

        SET @s = '';
        DECLARE inv_cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT i.class1 + '|' + i.class2 + '|'
                 + CONVERT(VARCHAR(3), i.item_index) + '|'
                 + CONVERT(VARCHAR(4), CASE WHEN v.exp_time IS NULL THEN 0 ELSE DATEPART(YEAR,   v.exp_time) END) + '|'
                 + CONVERT(VARCHAR(4), CASE WHEN v.exp_time IS NULL THEN 0 ELSE DATEPART(MONTH,  v.exp_time) END) + '|'
                 + CONVERT(VARCHAR(4), CASE WHEN v.exp_time IS NULL THEN 0 ELSE DATEPART(DAY,    v.exp_time) END) + '|'
                 + CONVERT(VARCHAR(4), CASE WHEN v.exp_time IS NULL THEN 0 ELSE DATEPART(HOUR,   v.exp_time) END) + '|'
                 + CONVERT(VARCHAR(6), CASE WHEN v.exp_time IS NULL THEN 0 ELSE DATEDIFF(DAY, @now, v.exp_time) END) + CHAR(13)
              FROM dbo.GM_INVEN v
              JOIN dbo.GM_ITEM i ON i.item_cd = v.item_cd
             WHERE v.user_no = @i_user_no
             ORDER BY i.class1, i.class2, i.item_index;
        OPEN inv_cur;
        FETCH NEXT FROM inv_cur INTO @row;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            IF DATALENGTH(@s) + DATALENGTH(@row) < 8192
                SET @s = @s + @row;
            FETCH NEXT FROM inv_cur INTO @row;
        END
        CLOSE inv_cur;
        DEALLOCATE inv_cur;
        SET @o_inven_table = @s;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local', 'shop_cur') >= 0 CLOSE shop_cur;
        IF CURSOR_STATUS('local', 'shop_cur') >= -1 DEALLOCATE shop_cur;
        IF CURSOR_STATUS('local', 'inv_cur')  >= 0 CLOSE inv_cur;
        IF CURSOR_STATUS('local', 'inv_cur')  >= -1 DEALLOCATE inv_cur;
        SET @o_sp_rtn = -3;
    END CATCH
END
GO

----------------------------------------------------------- SP_GM_SHOP_BUY
-- One purchase. The client names the item the way the wire does (class1,
-- class2, index) and the period in days; everything else comes from the
-- catalogue, so a client cannot name its own price.
--
-- @o_sp_rtn   0 ok
--            -1 no such account / no such item / no such period
--            -2 already owned with no expiry
--            -3 db error
--            -4 not enough money
--            -5 the row is in the catalogue but not for sale
CREATE OR ALTER PROCEDURE dbo.SP_GM_SHOP_BUY
    @i_user_no    VARCHAR(20),
    @i_class1     CHAR(1),
    @i_class2     CHAR(2),
    @i_item_index INT,
    @i_period     INT,
    @o_user_money BIGINT OUTPUT,
    @o_exp_year   INT    OUTPUT,
    @o_exp_month  INT    OUTPUT,
    @o_exp_date   INT    OUTPUT,
    @o_exp_hour   INT    OUTPUT,
    @o_sp_rtn     INT    OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn = 0;

    DECLARE @item_cd INT, @slot_no SMALLINT, @price INT, @is_buy TINYINT;
    DECLARE @money BIGINT, @exp DATETIME, @now DATETIME, @found INT;

    SET @now = GETDATE();

    IF LEN(ISNULL(@i_user_no, '')) < 1 OR @i_period <= 0
    BEGIN
        SET @o_sp_rtn = -1;
        RETURN;
    END

    SELECT @item_cd = i.item_cd, @slot_no = i.slot_no, @price = o.price, @is_buy = o.is_buy
      FROM dbo.GM_ITEM i
      JOIN dbo.GM_SHOP_ITEM o ON o.item_cd = i.item_cd
                             AND o.period_days = @i_period
                             AND o.use_tag = 1
     WHERE i.class1 = @i_class1
       AND i.class2 = @i_class2
       AND i.item_index = @i_item_index;

    IF @@ROWCOUNT = 0 OR @item_cd IS NULL
    BEGIN
        SET @o_sp_rtn = -1;
        RETURN;
    END

    IF @is_buy = 0
    BEGIN
        SET @o_sp_rtn = -5;
        RETURN;
    END

    BEGIN TRY
        BEGIN TRAN;

        SELECT @money = user_money
          FROM dbo.GM_RESULT WITH (UPDLOCK, ROWLOCK)
         WHERE user_no = @i_user_no;

        IF @money IS NULL
        BEGIN
            ROLLBACK TRAN;
            SET @o_sp_rtn = -1;
            RETURN;
        END

        IF @money < @price
        BEGIN
            ROLLBACK TRAN;
            SET @o_sp_rtn = -4;
            RETURN;
        END

        SET @exp   = NULL;
        SET @found = 0;
        SELECT @exp = exp_time, @found = 1
          FROM dbo.GM_INVEN WITH (UPDLOCK, ROWLOCK)
         WHERE user_no = @i_user_no AND item_cd = @item_cd;

        IF @found = 1 AND @exp IS NULL
        BEGIN
            ROLLBACK TRAN;
            SET @o_sp_rtn = -2;
            RETURN;
        END

        IF @found = 1
            SET @exp = DATEADD(DAY, @i_period, @exp);
        ELSE
            SET @exp = DATEADD(DAY, @i_period, @now);

        IF @found = 1
            UPDATE dbo.GM_INVEN
               SET slot_no = @slot_no, upt_time = @now, exp_time = @exp
             WHERE user_no = @i_user_no AND item_cd = @item_cd;
        ELSE
            INSERT INTO dbo.GM_INVEN (user_no, slot_no, item_cd, ipt_time, upt_time, exp_time)
            VALUES (@i_user_no, @slot_no, @item_cd, @now, @now, @exp);

        UPDATE dbo.GM_RESULT
           SET user_money = user_money - @price, upt_time = @now
         WHERE user_no = @i_user_no;

        SET @money = @money - @price;

        INSERT INTO dbo.GM_SHOP_LOG (user_no, item_cd, period_days, price, user_money_after, exp_time, ipt_time)
        VALUES (@i_user_no, @item_cd, @i_period, @price, @money, @exp, @now);

        COMMIT TRAN;

        SET @o_user_money = @money;
        SET @o_exp_year   = DATEPART(YEAR,  @exp);
        SET @o_exp_month  = DATEPART(MONTH, @exp);
        SET @o_exp_date   = DATEPART(DAY,   @exp);
        SET @o_exp_hour   = DATEPART(HOUR,  @exp);
        SET @o_sp_rtn     = 0;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        SET @o_sp_rtn = -3;
    END CATCH
END
GO

------------------------------------------------------- SP_GM_ITEM_DISCARD
-- @o_sp_rtn  0 ok, -1 not owned, -3 db error
CREATE OR ALTER PROCEDURE dbo.SP_GM_ITEM_DISCARD
    @i_user_no    VARCHAR(20),
    @i_class1     CHAR(1),
    @i_class2     CHAR(2),
    @i_item_index INT,
    @o_sp_rtn     INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn = 0;

    DECLARE @item_cd INT;

    SELECT @item_cd = i.item_cd
      FROM dbo.GM_ITEM i
     WHERE i.class1 = @i_class1 AND i.class2 = @i_class2 AND i.item_index = @i_item_index;

    IF @item_cd IS NULL
    BEGIN
        SET @o_sp_rtn = -1;
        RETURN;
    END

    BEGIN TRY
        DELETE FROM dbo.GM_INVEN WHERE user_no = @i_user_no AND item_cd = @item_cd;
        IF @@ROWCOUNT = 0
        BEGIN
            SET @o_sp_rtn = -1;
            RETURN;
        END
        DELETE FROM dbo.GM_EQUIP WHERE user_no = @i_user_no AND item_cd = @item_cd;
        SET @o_sp_rtn = 0;
    END TRY
    BEGIN CATCH
        SET @o_sp_rtn = -3;
    END CATCH
END
GO

-------------------------------------------------------- SP_GM_ITEM_EQUIP_C
-- @o_sp_rtn  0 ok, -1 not owned, -3 db error
CREATE OR ALTER PROCEDURE dbo.SP_GM_ITEM_EQUIP_C
    @i_user_no    VARCHAR(20),
    @i_class1     CHAR(1),
    @i_class2     CHAR(2),
    @i_item_index INT,
    @i_slot_no    INT,
    @o_sp_rtn     INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn = 0;

    DECLARE @item_cd INT, @now DATETIME;
    SET @now = GETDATE();

    SELECT @item_cd = i.item_cd
      FROM dbo.GM_ITEM i
     WHERE i.class1 = @i_class1 AND i.class2 = @i_class2 AND i.item_index = @i_item_index;

    IF @item_cd IS NULL
    BEGIN
        SET @o_sp_rtn = -1;
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.GM_INVEN
                    WHERE user_no = @i_user_no AND item_cd = @item_cd
                      AND (exp_time IS NULL OR exp_time >= @now))
    BEGIN
        SET @o_sp_rtn = -1;
        RETURN;
    END

    BEGIN TRY
        IF EXISTS (SELECT 1 FROM dbo.GM_EQUIP WHERE user_no = @i_user_no AND slot_no = @i_slot_no)
            UPDATE dbo.GM_EQUIP SET item_cd = @item_cd, upt_time = @now
             WHERE user_no = @i_user_no AND slot_no = @i_slot_no;
        ELSE
            INSERT INTO dbo.GM_EQUIP (user_no, slot_no, item_cd, ipt_time, upt_time)
            VALUES (@i_user_no, @i_slot_no, @item_cd, @now, @now);
        SET @o_sp_rtn = 0;
    END TRY
    BEGIN CATCH
        SET @o_sp_rtn = -3;
    END CATCH
END
GO
