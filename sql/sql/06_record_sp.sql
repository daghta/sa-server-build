-- =====================================================================
-- نظام 공적 — طبقة التحديث (SQL Server / T-SQL)
-- 06_record_sp.mssql.sql
--
-- كل الأرقام في الجداول (ach_level / ach_item / medal_tier / rank_title /
-- ach_setting). الملف ده مفيهوش رقم واحد ثابت.
--
-- السيرفر بينده SP واحد بس: SP_GS_GM_ACH_PROGRESS_U
--   (user_no, weapon_id, delta, player_count, server_id, room_no)
-- وده بيحوّل السلاح لبند من ach_weapon_model، وبعدين بينده
-- SP_GS_GM_ACH_ITEM_U اللي بيعمل الزيادة والحساب.
--
-- SP_GS_GM_ACH_ITEM_U عام: أي حدث تاني (참전/무공/작전/الأوامر/الكلانات)
-- يقدر ينادي عليه بالكود بتاع البند من غير ما نلمس السيرفر تاني.
-- =====================================================================

SET NOCOUNT ON;
GO

-- ---------------------------------------------------------------------
-- 1) جدول تحويل السلاح -> بند
--    weapon_id = اللي بيوصل في NN_Kill::m_nModelID
--    (الكلاينت بيحطه من nWeaponID — Network.cpp: m_nModelID = nWeaponID)
--    الجدول ده فاضي بالتصميم: أرقام السلاح بتيجي من WEAPONS.TXT بتاع اللعبة،
--    ومفيش أرقام موثقة في أي مصدر عندنا. عمره ما يتحط فيه رقم من الخيال.
-- ---------------------------------------------------------------------
IF OBJECT_ID(N'dbo.ach_weapon_model', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ach_weapon_model (
        weapon_id   SMALLINT    NOT NULL,
        item_id     INT         NOT NULL,
        note        NVARCHAR(200) NULL,
        CONSTRAINT PK_ach_weapon_model PRIMARY KEY (weapon_id),
        CONSTRAINT FK_ach_weapon_model_item FOREIGN KEY (item_id) REFERENCES dbo.ach_item(id)
    );
END
GO

-- ---------------------------------------------------------------------
-- 2) إعداد مساعد: قراءة إعداد رقمي من ach_setting
-- ---------------------------------------------------------------------
IF OBJECT_ID(N'dbo.fn_ach_setting_int', N'FN') IS NOT NULL
    DROP FUNCTION dbo.fn_ach_setting_int;
GO
CREATE FUNCTION dbo.fn_ach_setting_int ( @key NVARCHAR(80), @fallback INT )
RETURNS INT
AS
BEGIN
    DECLARE @value INT = @fallback;
    SELECT @value = TRY_CAST( s.setting_value AS INT )
      FROM dbo.ach_setting s
     WHERE s.setting_key = @key;
    RETURN COALESCE( @value, @fallback );
END
GO

-- ---------------------------------------------------------------------
-- 2.5) هوية اللاعب: user_no -> player_id
--      جداول التقدّم بتتكلم بـplayer_id (BIGINT)، والسيرفر بيبعت user_no.
--      الجدول ده هو المكان الوحيد اللي بيعمل التحويل. لو عندكم جدول
--      المستخدمين في داتابيز اللعبة وفيه id، غيّروا جسم الدالة دي بس
--      (usp_ach_player_id) عشان تقرا منه بدل ما تعمل صف جديد.
--      ملاحظة: الصف هنا هوية مش تقدّم — صف التقدّم لسه بيتفتح أول ما
--      العدّاد يتحرك بس.
-- ---------------------------------------------------------------------
IF OBJECT_ID(N'dbo.ach_player', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ach_player (
        player_id   BIGINT IDENTITY(1,1) NOT NULL,
        user_no     NVARCHAR(20)  NOT NULL,
        created_at  DATETIME2(0)  NOT NULL CONSTRAINT DF_ach_player_created DEFAULT SYSDATETIME(),
        CONSTRAINT PK_ach_player PRIMARY KEY (player_id),
        CONSTRAINT UQ_ach_player_user_no UNIQUE (user_no)
    );
END
GO

IF OBJECT_ID(N'dbo.usp_ach_player_id', N'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_ach_player_id;
GO
CREATE PROCEDURE dbo.usp_ach_player_id
    @i_user_no      NVARCHAR(20),
    @o_player_id    BIGINT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    SET @o_player_id = NULL;

    SELECT @o_player_id = p.player_id
      FROM dbo.ach_player p
     WHERE p.user_no = @i_user_no;

    IF ( @o_player_id IS NULL )
    BEGIN
        INSERT INTO dbo.ach_player ( user_no ) VALUES ( @i_user_no );
        SET @o_player_id = SCOPE_IDENTITY();
    END

    RETURN 0;
END
GO

-- ---------------------------------------------------------------------
-- 3) إعادة حساب الميداليات واللقب للاعب واحد
--    الميدالية = أقل مستوى في القسم مع احتساب البنود اللي لسه صفر (views)
--    اللقب     = الأربعة أقسام الترقية عند نفس الدرجة (views)
--    مفيش هبوط: الوسام المسجّل ما بيرجعش لورا.
-- ---------------------------------------------------------------------
IF OBJECT_ID(N'dbo.usp_ach_recalc_player', N'P') IS NOT NULL
    DROP PROCEDURE dbo.usp_ach_recalc_player;
GO
CREATE PROCEDURE dbo.usp_ach_recalc_player
    @i_player_id    BIGINT
AS
BEGIN
    SET NOCOUNT ON;

    -- الميداليات: سجّل الجديدة، وارفع القديمة لو الدرجة زادت
    MERGE dbo.player_category_medal WITH (HOLDLOCK) AS t
    USING ( SELECT v.player_id, v.category_id, v.medal_tier_id, v.medal_ordinal
              FROM dbo.v_player_category_medal_calc v
              JOIN dbo.medal_tier m ON m.id = v.medal_tier_id
             WHERE v.player_id = @i_player_id ) AS s
       ON t.player_id = s.player_id AND t.category_id = s.category_id
    WHEN MATCHED AND ( SELECT m2.ordinal FROM dbo.medal_tier m2
                        WHERE m2.id = t.medal_tier_id ) < s.medal_ordinal
        THEN UPDATE SET medal_tier_id = s.medal_tier_id, granted_at = SYSDATETIME()
    WHEN NOT MATCHED BY TARGET
        THEN INSERT ( player_id, category_id, medal_tier_id, granted_at )
             VALUES ( s.player_id, s.category_id, s.medal_tier_id, SYSDATETIME() );

    -- اللقب: أعلى لقب وصله اللاعب
    MERGE dbo.player_rank_title WITH (HOLDLOCK) AS t
    USING ( SELECT r.player_id, r.rank_title_id
              FROM dbo.v_player_rank_title r
             WHERE r.player_id = @i_player_id ) AS s
       ON t.player_id = s.player_id AND t.rank_title_id = s.rank_title_id
    WHEN NOT MATCHED BY TARGET
        THEN INSERT ( player_id, rank_title_id, granted_at )
             VALUES ( s.player_id, s.rank_title_id, SYSDATETIME() );

    RETURN 0;
END
GO

-- ---------------------------------------------------------------------
-- 4) زيادة عدّاد بند وحساب المستوى
--    @i_item_code = ach_item.code (مثال: jeongong.assault)
--    @i_delta     = الزيادة (بالتوقيع: سالب مسموح لو حدث بيسحب)
--    @i_player_count = عدد اللاعبين في الغرفة (لقاعدة الحد الأدنى)
--    NULL للعتبة = الترقية تقف عنده بدل ما تخمّن
-- ---------------------------------------------------------------------
IF OBJECT_ID(N'dbo.SP_GS_GM_ACH_ITEM_U', N'P') IS NOT NULL
    DROP PROCEDURE dbo.SP_GS_GM_ACH_ITEM_U;
GO
CREATE PROCEDURE dbo.SP_GS_GM_ACH_ITEM_U
    @i_user_no      NVARCHAR(20),
    @i_item_code    NVARCHAR(60),
    @i_delta        INT,
    @i_player_count INT = NULL,
    @i_server_id    NVARCHAR(10) = NULL,
    @i_room_no      INT = NULL,
    @o_sp_rtn       INT = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @item_id        INT,
            @category_id    SMALLINT,
            @value          BIGINT,
            @ordinal        TINYINT,
            @level_code     NVARCHAR(2),
            @min_players    INT,
            @player_id      BIGINT;

    SET @o_sp_rtn = 0;

    -- قاعدة الحد الأدنى للاعبين: رقم في الداتابيز، مش في الكود
    SET @min_players = dbo.fn_ach_setting_int( N'record.min_players_for_credit', 0 );
    IF ( @i_player_count IS NOT NULL AND @i_player_count < @min_players )
    BEGIN
        SET @o_sp_rtn = 10;     -- no credit: the room was too small
        RETURN 10;
    END

    -- ملاحظة: مش بنفلتر على status هنا. البند اللي مش قابل للتحقيق حاليًا
    -- (removed_live) بيتسجل زي أي بند لو الحدث وصله فعلاً؛ والمفتاح اللي
    -- بيمنع الميدالية المستحيلة هو counts_toward_medal، وده قرار داتا
    -- (تحذير README الأصلي)، مش قرار كود.
    SELECT @item_id     = i.id,
           @category_id = i.category_id
      FROM dbo.ach_item i
     WHERE i.code = @i_item_code;

    IF ( @item_id IS NULL )
    BEGIN
        SET @o_sp_rtn = 11;     -- unknown item code
        RETURN 11;
    END

    -- اللاعب: user_no -> player_id.  اللاعب الجديد = صفر صفوف:
    -- مفيش صف بيتفتح هنا، الصف بيتعمل أول ما العدّاد يتحرك فعلاً.
    EXEC dbo.usp_ach_player_id @i_user_no, @player_id OUTPUT;

    -- الخيط لكل غرفة، وأكتر من غرفة ممكن تكتب لنفس اللاعب بعد إعادة اتصال.
    -- HOLDLOCK + ترانزاكشن واحدة بتخلي الزيادة وقراءة القيمة وحساب المستوى
    -- حاجة واحدة، بدل ما الخيطين يتداخلوا.
    SET XACT_ABORT ON;

    BEGIN TRANSACTION;

    BEGIN TRY

    MERGE dbo.player_ach_progress WITH (HOLDLOCK) AS t
    USING ( SELECT @player_id AS player_id, @item_id AS item_id ) AS s
       ON t.player_id = s.player_id AND t.item_id = s.item_id
    WHEN MATCHED
        THEN UPDATE SET current_value = CASE WHEN t.current_value + @i_delta < 0 THEN 0
                                             ELSE t.current_value + @i_delta END,
                        updated_at = SYSDATETIME()
    WHEN NOT MATCHED AND @i_delta > 0
        THEN INSERT ( player_id, item_id, current_value, level_code, level_ordinal, updated_at )
             VALUES ( s.player_id, s.item_id, @i_delta, N'0', 0, SYSDATETIME() );

    SELECT @value = p.current_value
      FROM dbo.player_ach_progress p WITH (UPDLOCK, HOLDLOCK)
     WHERE p.player_id = @player_id AND p.item_id = @item_id;

    -- أعلى مستوى وصل له: العتبة لازم تكون موثقة، وأي مستوى تحته لازم يكون
    -- موثق كمان — عشان الترقية تقف عند أول مستوى بلا رقم بدل ما تخمّن.
    SELECT @ordinal = MAX( l.level_ordinal )
      FROM dbo.ach_level l
     WHERE l.item_id = @item_id
       AND l.threshold_value IS NOT NULL
       AND @value >= l.threshold_value
       AND NOT EXISTS ( SELECT 1 FROM dbo.ach_level x
                         WHERE x.item_id = l.item_id
                           AND x.level_ordinal < l.level_ordinal
                           AND x.threshold_value IS NULL );

    SET @ordinal = COALESCE( @ordinal, 0 );

    SELECT @level_code = l.level_code
      FROM dbo.ach_level l
     WHERE l.item_id = @item_id AND l.level_ordinal = @ordinal;

    SET @level_code = COALESCE( @level_code, N'0' );

    UPDATE dbo.player_ach_progress
       SET level_code = @level_code,
           level_ordinal = @ordinal,
           updated_at = SYSDATETIME()
     WHERE player_id = @player_id AND item_id = @item_id;

    -- الميدالية واللقب بيتحسبوا من الـviews، مش من الكود
    EXEC dbo.usp_ach_recalc_player @player_id;

    COMMIT TRANSACTION;

    SET @o_sp_rtn = 0;
    RETURN 0;

    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        SET @o_sp_rtn = -1;
        THROW;
    END CATCH
END
GO

-- ---------------------------------------------------------------------
-- 5) المفتاح اللي السيرفر بينده: بالسلاح
--    السلاح -> بند عن طريق ach_weapon_model، والباقي زي فوق.
--    سلاح مش موجود في الجدول = صفر (يتسجل في اللوج، مفيش تخمين).
-- ---------------------------------------------------------------------
IF OBJECT_ID(N'dbo.SP_GS_GM_ACH_PROGRESS_U', N'P') IS NOT NULL
    DROP PROCEDURE dbo.SP_GS_GM_ACH_PROGRESS_U;
GO
CREATE PROCEDURE dbo.SP_GS_GM_ACH_PROGRESS_U
    @i_user_no      NVARCHAR(20),
    @i_weapon_id    INT,
    @i_delta        INT,
    @i_player_count INT = NULL,
    @i_server_id    NVARCHAR(10) = NULL,
    @i_room_no      INT = NULL,
    @o_sp_rtn       INT = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @item_code NVARCHAR(60);

    SET @o_sp_rtn = 0;

    SELECT @item_code = i.code
      FROM dbo.ach_weapon_model w
      JOIN dbo.ach_item i ON i.id = w.item_id
     WHERE w.weapon_id = @i_weapon_id;

    IF ( @item_code IS NULL )
    BEGIN
        SET @o_sp_rtn = 12;     -- weapon id not mapped: nothing counted
        RETURN 12;
    END

    EXEC dbo.SP_GS_GM_ACH_ITEM_U
         @i_user_no, @item_code, @i_delta, @i_player_count,
         @i_server_id, @i_room_no, @o_sp_rtn OUTPUT;

    RETURN @o_sp_rtn;
END
GO
