-- =====================================================================
-- AUTO-CONVERTED for SQL Server 2022 (T-SQL) from 01_schema-f73be497.sql
-- Converter: convert.py  (see file header for the rule list)
-- =====================================================================
SET NOCOUNT ON;
GO

-- =====================================================================
-- نظام 공적 (الريكورد) — المخطط الأساسي
-- الهدف: MySQL 8 / MariaDB 10.4+ (utf8mb4)
-- ملاحظة: لا يوجد أي رقم ثابت في الكود — كل العتبات في جداول.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) الكتالوج (تعريفات)
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- ach_category
-- ---------------------------------------------------------------------
CREATE TABLE dbo.ach_category (
    id             SMALLINT IDENTITY(1,1) NOT NULL,
    code           NVARCHAR(40)  NOT NULL,
    name_kr        NVARCHAR(80)  NOT NULL,
    name_en        NVARCHAR(80)  NULL,
    -- 1 = واحد من الأقسام الأربعة الترقية (전공/무공/참전/작전)
    is_promotion   TINYINT      NOT NULL DEFAULT 0,
    -- 1 = القسم يُحتسب في حساب لقب الرتبة
    is_enabled     TINYINT      NOT NULL DEFAULT 1,
    -- 1 = قسم يعطي 약장/훈장 (الأربعة فقط)
    gives_medal    TINYINT      NOT NULL DEFAULT 0,
    sort_order     SMALLINT     NOT NULL DEFAULT 0,
    note           NVARCHAR(300) NULL,
    CONSTRAINT PK_ach_category PRIMARY KEY (id),
    CONSTRAINT uq_ach_category_code UNIQUE (code)
);
GO

-- ---------------------------------------------------------------------
-- ach_item
-- ---------------------------------------------------------------------
CREATE TABLE dbo.ach_item (
    id                INT IDENTITY(1,1) NOT NULL,
    category_id       SMALLINT NOT NULL,
    code              NVARCHAR(60)  NOT NULL,
    name_kr           NVARCHAR(120) NOT NULL,
    name_en           NVARCHAR(120) NULL,
    -- نوع الحدث اللي السيرفر بيرصده
    condition_type    NVARCHAR(40)  NOT NULL,
    -- الشرط بالظبط بالعربي (نص للعرض والمراجعة)
    condition_ar      NVARCHAR(MAX)         NULL,
    -- باراميترات للكود (JSON نصي، اختياري)
    condition_json    NVARCHAR(500) NULL,
    unit              NVARCHAR(20)  NULL,  -- kills / wins / matches / days / times
    -- 1 = البند يُحتسب في شرط «كل بنود القسم» للميدالية
    counts_toward_medal TINYINT    NOT NULL DEFAULT 0,
    -- active = موجود في 2012 والحالي | removed_live = في 2012 ومش قابل للتحقيق حاليًا
    -- added_live = اتضاف بعد 2012 (مالوش أرقام 2012)
    status            NVARCHAR(20)  NOT NULL DEFAULT N'active',
    sort_order        SMALLINT     NOT NULL DEFAULT 0,
    note              NVARCHAR(300) NULL,
    CONSTRAINT PK_ach_item PRIMARY KEY (id),
    CONSTRAINT uq_ach_item_code UNIQUE (code),
    CONSTRAINT fk_ach_item_cat FOREIGN KEY (category_id) REFERENCES ach_category(id)
);
GO
CREATE INDEX ix_ach_item_cat ON dbo.ach_item (category_id);
GO

-- العتبات: صف لكل مستوى. level_ordinal 1..6 ثم 7 = M (ماستر)
-- ---------------------------------------------------------------------
-- ach_level
-- ---------------------------------------------------------------------
CREATE TABLE dbo.ach_level (
    item_id        INT NOT NULL,
    level_code     NVARCHAR(2)   NOT NULL,  -- '1','2','3','4','5','6','M'
    level_ordinal  TINYINT      NOT NULL,  -- 1..7
    -- الرقم المطلوب داخل هذا المستوى. NULL = غير مذكور في المصادر
    threshold_value BIGINT NULL,
    note           NVARCHAR(200) NULL,
    CONSTRAINT PK_ach_level PRIMARY KEY (item_id, level_code),
    CONSTRAINT uq_ach_level_ord UNIQUE (item_id, level_ordinal),
    CONSTRAINT fk_ach_level_item FOREIGN KEY (item_id) REFERENCES ach_item(id)
);
GO

-- ---------------------------------------------------------------------
-- ach_reward
-- ---------------------------------------------------------------------
CREATE TABLE dbo.ach_reward (
    id           INT IDENTITY(1,1) NOT NULL,
    item_id      INT NOT NULL,
    level_code   NVARCHAR(2)   NOT NULL,  -- المستوى اللي بياخد عنده المكافأة (غالبًا 'M')
    reward_type  NVARCHAR(30)  NOT NULL,  -- title | weapon_purchase | item_permanent | points | none
    reward_ref   NVARCHAR(200) NULL,
    reward_qty   INT          NULL,
    note         NVARCHAR(200) NULL,
    CONSTRAINT PK_ach_reward PRIMARY KEY (id),
    CONSTRAINT fk_ach_reward_item FOREIGN KEY (item_id) REFERENCES ach_item(id)
);
GO
CREATE INDEX ix_ach_reward_item ON dbo.ach_reward (item_id, level_code);
GO

-- ---------------------------------------------------------------------
-- 2) الأوسمة والألقاب
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- medal_tier
-- ---------------------------------------------------------------------
CREATE TABLE dbo.medal_tier (
    id                    TINYINT      NOT NULL,
    code                  NVARCHAR(20)  NOT NULL,  -- ribbon3 ... top
    name_kr               NVARCHAR(40)  NOT NULL,
    name_en               NVARCHAR(40)  NULL,
    kind                  NVARCHAR(10)  NOT NULL,  -- ribbon | medal
    ordinal               TINYINT      NOT NULL,  -- 1..7 درجة الصعوبة
    required_level_ordinal TINYINT     NOT NULL,  -- 1..7 (7 = M)
    note                  NVARCHAR(200) NULL,
    CONSTRAINT PK_medal_tier PRIMARY KEY (id),
    CONSTRAINT uq_medal_code UNIQUE (code),
    CONSTRAINT uq_medal_ord UNIQUE (ordinal)
);
GO

-- ---------------------------------------------------------------------
-- rank_title
-- ---------------------------------------------------------------------
CREATE TABLE dbo.rank_title (
    id                     TINYINT      NOT NULL,
    code                   NVARCHAR(30)  NOT NULL,
    name_kr                NVARCHAR(40)  NOT NULL,
    name_en                NVARCHAR(40)  NULL,
    ordinal                TINYINT      NOT NULL,  -- 1 = 중대장 ... 7 = 사령관
    required_medal_tier_id TINYINT      NOT NULL,
    reward_points          INT          NULL,
    reward_weapon          NVARCHAR(200) NULL,
    reward_other           NVARCHAR(200) NULL,
    -- الألوان: مفصولة. المصدر الكوري يذكر اسم اللون فقط، لا يوجد hex.
    color_name_kr          NVARCHAR(20)  NULL,
    color_name_ar          NVARCHAR(30)  NULL,
    color_frame_hex        NVARCHAR(9)   NULL,
    color_bg_hex           NVARCHAR(9)   NULL,
    color_text_hex         NVARCHAR(9)   NULL,
    color_source           NVARCHAR(200) NULL,
    note                   NVARCHAR(200) NULL,
    CONSTRAINT PK_rank_title PRIMARY KEY (id),
    CONSTRAINT uq_rank_code UNIQUE (code),
    CONSTRAINT uq_rank_ord UNIQUE (ordinal),
    CONSTRAINT fk_rank_medal FOREIGN KEY (required_medal_tier_id) REFERENCES medal_tier(id)
);
GO

-- ---------------------------------------------------------------------
-- 3) الإعدادات العامة (كل رقم/قاعدة قابلة للتغيير)
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- ach_setting
-- ---------------------------------------------------------------------
CREATE TABLE dbo.ach_setting (
    setting_key     NVARCHAR(80)  NOT NULL,
    setting_value   NVARCHAR(200) NULL,
    value_type      NVARCHAR(20)  NOT NULL DEFAULT N'string',  -- int|bool|string|json|color
    scope           NVARCHAR(40)  NOT NULL DEFAULT N'general',
    description_ar  NVARCHAR(400) NULL,
    source_url      NVARCHAR(300) NULL,
    is_documented   TINYINT      NOT NULL DEFAULT 0,  -- 1 = الرقم من مصدر، 0 = غير موثّق
    CONSTRAINT PK_ach_setting PRIMARY KEY (setting_key)
);
GO

-- ---------------------------------------------------------------------
-- 4) تقدّم اللاعب
-- ---------------------------------------------------------------------

-- اللاعب الجديد = صفر صفوف. الغياب معناه صفر (مفيش صف بيفتح على قيمة).
-- ---------------------------------------------------------------------
-- player_ach_progress
-- ---------------------------------------------------------------------
CREATE TABLE dbo.player_ach_progress (
    player_id       BIGINT NOT NULL,
    item_id         INT    NOT NULL,
    current_value   BIGINT NOT NULL DEFAULT 0,
    level_code      NVARCHAR(2)      NOT NULL DEFAULT N'0',  -- '0' = لا شيء
    level_ordinal   TINYINT         NOT NULL DEFAULT 0,
    updated_at      DATETIME2(0)        NOT NULL,
    CONSTRAINT PK_player_ach_progress PRIMARY KEY (player_id, item_id),
    CONSTRAINT fk_pap_item FOREIGN KEY (item_id) REFERENCES ach_item(id)
);
GO
CREATE INDEX ix_pap_item ON dbo.player_ach_progress (item_id);
GO

-- ---------------------------------------------------------------------
-- player_category_medal
-- ---------------------------------------------------------------------
CREATE TABLE dbo.player_category_medal (
    player_id     BIGINT   NOT NULL,
    category_id   SMALLINT NOT NULL,
    medal_tier_id TINYINT           NOT NULL,
    granted_at    DATETIME2(0)          NOT NULL,
    CONSTRAINT PK_player_category_medal PRIMARY KEY (player_id, category_id),
    CONSTRAINT fk_pcm_cat FOREIGN KEY (category_id) REFERENCES ach_category(id),
    CONSTRAINT fk_pcm_medal FOREIGN KEY (medal_tier_id) REFERENCES medal_tier(id)
);
GO

-- ---------------------------------------------------------------------
-- player_rank_title
-- ---------------------------------------------------------------------
CREATE TABLE dbo.player_rank_title (
    player_id     BIGINT NOT NULL,
    rank_title_id TINYINT         NOT NULL,
    granted_at    DATETIME2(0)        NOT NULL,
    CONSTRAINT PK_player_rank_title PRIMARY KEY (player_id, rank_title_id),
    CONSTRAINT fk_prt_title FOREIGN KEY (rank_title_id) REFERENCES rank_title(id)
);
GO

-- ---------------------------------------------------------------------
-- 5) حساب الترابط (الميدالية = كل بنود القسم / اللقب = الميداليات الأربعة)
-- ---------------------------------------------------------------------

-- أقل مستوى وصله اللاعب في كل قسم، مع احتساب البنود اللي لسه صفر
IF OBJECT_ID(N'dbo.v_player_category_level', N'V') IS NOT NULL
    DROP VIEW dbo.v_player_category_level;
GO
CREATE VIEW dbo.v_player_category_level AS
SELECT pl.player_id,
       it.category_id,
       MIN(COALESCE(p.level_ordinal, 0)) AS min_level_ordinal,
       COUNT(*)                          AS item_count
FROM (SELECT DISTINCT player_id FROM player_ach_progress) pl
JOIN ach_item it ON it.counts_toward_medal = 1
LEFT JOIN player_ach_progress p
       ON p.player_id = pl.player_id AND p.item_id = it.id
GROUP BY pl.player_id, it.category_id;
GO

-- الميدالية الناتجة لكل قسم
IF OBJECT_ID(N'dbo.v_player_category_medal_calc', N'V') IS NOT NULL
    DROP VIEW dbo.v_player_category_medal_calc;
GO
CREATE VIEW dbo.v_player_category_medal_calc AS
SELECT v.player_id,
       v.category_id,
       m.id         AS medal_tier_id,
       m.code       AS medal_code,
       m.ordinal    AS medal_ordinal,
       v.min_level_ordinal
FROM v_player_category_level v
JOIN medal_tier m ON m.required_level_ordinal = v.min_level_ordinal
WHERE v.min_level_ordinal > 0;
GO

-- لقب الرتبة: لازم الأربعة أقسام الترقية كلها عند نفس الدرجة على الأقل
IF OBJECT_ID(N'dbo.v_player_rank_title_calc', N'V') IS NOT NULL
    DROP VIEW dbo.v_player_rank_title_calc;
GO
CREATE VIEW dbo.v_player_rank_title_calc AS
SELECT x.player_id,
       MIN(x.medal_ordinal) AS title_ordinal,
       COUNT(*)             AS promotion_categories_done
FROM v_player_category_medal_calc x
JOIN ach_category c ON c.id = x.category_id
                   AND c.is_promotion = 1
                   AND c.is_enabled = 1
GROUP BY x.player_id
HAVING COUNT(*) = (SELECT COUNT(*) FROM ach_category
                   WHERE is_promotion = 1 AND is_enabled = 1);
GO

-- اللقب الفعلي
IF OBJECT_ID(N'dbo.v_player_rank_title', N'V') IS NOT NULL
    DROP VIEW dbo.v_player_rank_title;
GO
CREATE VIEW dbo.v_player_rank_title AS
SELECT r.player_id,
       t.id      AS rank_title_id,
       t.code    AS rank_code,
       t.name_kr AS rank_name_kr,
       t.name_en AS rank_name_en
FROM v_player_rank_title_calc r
JOIN rank_title t ON t.ordinal = r.title_ordinal;
GO
