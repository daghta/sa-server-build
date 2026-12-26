-- =====================================================================
-- AUTO-CONVERTED for SQL Server 2022 (T-SQL) from 05_verify-2f39b899.sql
-- Converter: convert.py  (see file header for the rule list)
-- =====================================================================
SET NOCOUNT ON;
GO

-- =====================================================================
-- فحوصات سريعة بعد التحميل. كل استعلام لازم يرجع القيمة المكتوبة في التعليق.
-- =====================================================================

-- 1) عدد الأقسام والبنود (المتوقع: 20 قسم / 104 بند)
SELECT COUNT(*) AS categories FROM ach_category;
SELECT COUNT(*) AS items FROM ach_item;

-- 2) الأقسام الترقية لازم 4 (شرط لقب الرتبة)
SELECT COUNT(*) AS promotion_categories FROM ach_category
WHERE is_promotion = 1 AND is_enabled = 1;          -- المتوقع 4

-- 3) أنواع السلاح في 전공 لازم 6
SELECT COUNT(*) AS weapon_types FROM ach_item
WHERE category_id = (SELECT id FROM ach_category WHERE code = N'jeongong')
  AND counts_toward_medal = 1;                       -- المتوقع 6

-- 4) كل بند لازم 7 مستويات
SELECT i.code, COUNT(l.level_code) AS levels
FROM ach_item i JOIN ach_level l ON l.item_id = i.id
GROUP BY i.code HAVING COUNT(l.level_code) <> 7;     -- المتوقع: صفر صفوف

-- 5) إجماليات 2012 — لازم تطابق المصدر
SELECT i.code, SUM(l.threshold_value) AS total
FROM ach_item i JOIN ach_level l ON l.item_id = i.id
WHERE i.category_id = (SELECT id FROM ach_category WHERE code = N'jeongong')
GROUP BY i.code ORDER BY i.code;
-- المتوقع: assault 13600 · melee 7800 · secondary 6000 · sniper 12000 · special 8700 · thrown 5800

-- 6) البنود اللي مفيهاش أرقام (لازم تتسجل في README كـ«غير مذكور»)
SELECT COUNT(DISTINCT i.id) AS items_without_numbers
FROM ach_item i JOIN ach_level l ON l.item_id = i.id
WHERE l.threshold_value IS NULL;                     -- المتوقع 64

-- 7) تطابق الأوسمة مع المستويات
SELECT m.ordinal, m.code, m.required_level_ordinal FROM medal_tier m ORDER BY m.ordinal;
-- المتوقع 7 صفوف: 1..7 مقابل المستويات 1..7

-- 8) تطابق الألقاب مع الأوسمة
SELECT t.ordinal, t.name_kr, m.code AS medal
FROM rank_title t JOIN medal_tier m ON m.id = t.required_medal_tier_id
ORDER BY t.ordinal;                                  -- المتوقع 7 صفوف مرتبة

-- 9) الألوان: أسماء موثقة، hex فاضي (غير موثّق)
SELECT name_kr, color_name_kr, color_frame_hex, color_bg_hex, color_text_hex
FROM rank_title ORDER BY ordinal;                    -- hex كله NULL

-- 10) لاعب تجريبي: صفر ميداليات
SELECT * FROM v_player_category_medal_calc WHERE player_id = 999999;  -- صفر صفوف

-- 11) بند بيحتسب في الميدالية ومفيهوش رقم للمستوى 1 => الميدالية مستحيلة
SELECT i.code FROM ach_item i
JOIN ach_level l ON l.item_id = i.id AND l.level_code = N'1'
WHERE i.counts_toward_medal = 1 AND l.threshold_value IS NULL;   -- المتوقع: صفر صفوف

-- 12) عدد البنود المحتسبة في الميداليات (المتوقع 21 = 6+4+6+5)
SELECT COUNT(*) AS medal_counted_items FROM ach_item WHERE counts_toward_medal = 1;
