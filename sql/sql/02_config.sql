-- =====================================================================
-- AUTO-CONVERTED for SQL Server 2022 (T-SQL) from 02_config-c79c8157.sql
-- Converter: convert.py  (see file header for the rule list)
-- =====================================================================
SET NOCOUNT ON;
GO

-- =====================================================================
-- الإعدادات: القواعد العامة + الأوسمة + الألقاب والألوان
-- كل ده داتا في جداول — مفيش رقم واحد في الكود.
-- =====================================================================

-- ---------------------------------------------------------------------
-- القواعد العامة
-- ---------------------------------------------------------------------
INSERT INTO dbo.ach_setting (setting_key, setting_value, value_type, scope, description_ar, source_url, is_documented) VALUES
(N'record.dataset', N'2012', N'string', N'general',
 N'مجموعة الأرقام المستخدمة. 2012 = جدول ما بعد تعديل 2012-02-09.',
 N'https://cboard.net/q/서든어택-칭호-질문-내공100-채택100-MjAzMDVfMTQ1NzQ2MTMx', 1),

(N'record.new_player_start_value', N'0', N'int', N'general',
 N'اللاعب الجديد يبدأ من صفر. مفيش صفوف = صفر، والصف بيتعمل أول ما يتحرك العداد.',
 N'https://guide.sa.nexon.com/guide/51', 1),

(N'record.promotion_category_count', N'4', N'int', N'general',
 N'عدد الأقسام الترقية اللي لازم تكتمل كلها عشان لقب الرتبة.',
 N'https://guide.sa.nexon.com/guide/51', 1),

(N'record.weapon_types_count', N'6', N'int', N'general',
 N'عدد أنواع السلاح في 전공공적: بندقية، قناصة، سلاح خاص، ثانوي، قريب، رشق.',
 N'https://guide.sa.nexon.com/guide/51', 1),

(N'record.levels_per_item', N'7', N'int', N'general',
 N'كل بند 7 مستويات: 1 الى 6 + M (ماستر).',
 N'https://cboard.net/q/서든어택-공적표-Ml8y', 1),

(N'record.master_level_code', N'M', N'string', N'general',
 N'رمز مستوى الماستر.',
 NULL, 1),

(N'record.medal_rule', N'all_items_same_level', N'string', N'rules',
 N'ميدالية القسم = كل بنود القسم عند نفس المستوى على الأقل (مش متوسط).',
 N'https://guide.sa.nexon.com/guide/51', 1),

(N'record.title_rule', N'all_promotion_categories_same_tier', N'string', N'rules',
 N'لقب الرتبة = الأربعة أقسام الترقية عند نفس درجة الوسام (أقل درجة بينهم).',
 N'https://guide.sa.nexon.com/guide/51', 1),

(N'record.min_players_for_credit', N'8', N'int', N'rules',
 N'공적 ما بيتحسبش في غرفة أقل من 8 لاعبين.',
 N'https://www.4gamer.net/games/025/G002511/20110209032/', 1),

(N'record.require_basic_options', N'1', N'bool', N'rules',
 N'لازم خيارات الغرفة الأساسية مفعّلة (8ضد8، المدة والهدف الأساسيان، انضمام عشوائي، موازنة فرق).',
 N'https://www.4gamer.net/games/025/G002511/20110209032/', 1),

(N'record.allow_threshold_null', N'1', N'bool', N'rules',
 N'1 = يسمح بمستويات بدون رقم موثّق (threshold_value = NULL). النظام يوقف الترقية عندها بدل ما يخمّن.',
 NULL, 1),

(N'record.title_color_mode', N'catalog_table', N'string', N'color',
 N'الألوان في جدول rank_title (color_frame_hex / color_bg_hex / color_text_hex) — جدول اعدادات مش كود.',
 N'https://cboard.net/q/서든어택-칭호-질문-내공100-채택100-MjAzMDVfMTQ1NzQ2MTMx', 1),

(N'record.color_hex_documented', N'0', N'bool', N'color',
 N'المصدر الكوري بيذكر اسم اللون بس. مفيش قيم hex في اي مصدر — الاعمدة فاضية عن قصد.',
 N'https://cboard.net/q/서든어택-칭호-질문-내공100-채택100-MjAzMDVfMTQ1NzQ2MTMx', 1);
-- ---------------------------------------------------------------------
-- الأوسمة (7 درجات لكل قسم ترقوي)
-- ---------------------------------------------------------------------
INSERT INTO dbo.medal_tier (id, code, name_kr, name_en, kind, ordinal, required_level_ordinal, note) VALUES
(1, N'ribbon3', N'3급 약장', N'3rd-class ribbon', N'ribbon', 1, 1, N'المستوى 1 في كل بنود القسم'),
(2, N'ribbon2', N'2급 약장', N'2nd-class ribbon', N'ribbon', 2, 2, N'المستوى 2'),
(3, N'ribbon1', N'1급 약장', N'1st-class ribbon', N'ribbon', 3, 3, N'المستوى 3'),
(4, N'medal3',  N'3급 훈장', N'3rd-class medal',  N'medal',  4, 4, N'المستوى 4'),
(5, N'medal2',  N'2급 훈장', N'2nd-class medal',  N'medal',  5, 5, N'المستوى 5'),
(6, N'medal1',  N'1급 훈장', N'1st-class medal',  N'medal',  6, 6, N'المستوى 6'),
(7, N'top',     N'최고 훈장', N'Highest medal',   N'medal',  7, 7, N'المستوى M (ماستر)');
-- ---------------------------------------------------------------------
-- الألقاب والألوان
-- المصدر: 게임보감 + الدليل الرسمي للشرط والمكافأة،
--         وcboard 2012 لأسماء الألوان (الاسم الكوري فقط، مفيش hex)
-- ---------------------------------------------------------------------
INSERT INTO dbo.rank_title (id, code, name_kr, name_en, ordinal, required_medal_tier_id,
 reward_points, reward_weapon, reward_other,
 color_name_kr, color_name_ar,
 color_frame_hex, color_bg_hex, color_text_hex, color_source, note) VALUES
(1, N'jungdaejang', N'중대장', N'Company Commander', 1, 1,
 NULL, NULL, NULL,
 N'진보라색', N'بنفسجي غامق', NULL, NULL, NULL,
 N'https://cboard.net/q/서든어택-칭호-질문-내공100-채택100-MjAzMDVfMTQ1NzQ2MTMx',
 N'لقب فقط. اللون من المصدر الكوري كاسم، الـhex غير موثّق'),

(2, N'daedaejang', N'대대장', N'Battalion Commander', 2, 2,
 NULL, NULL, NULL,
 N'연보라색', N'بنفسجي فاتح', NULL, NULL, NULL,
 N'https://cboard.net/q/서든어택-칭호-질문-내공100-채택100-MjAzMDVfMTQ1NzQ2MTMx',
 N'لقب فقط'),

(3, N'yeondaejang', N'연대장', N'Regiment Commander', 3, 3,
 NULL, NULL, NULL,
 N'하늘색', N'سماوي', NULL, NULL, NULL,
 N'https://cboard.net/q/서든어택-칭호-질문-내공100-채택100-MjAzMDVfMTQ1NzQ2MTMx',
 N'لقب فقط'),

(4, N'yeodanjang', N'여단장', N'Brigade Commander', 4, 4,
 50000, NULL, N'유니크 레드/블루 캐릭터 영구 지급',
 N'초록색', N'أخضر', NULL, NULL, NULL,
 N'https://cboard.net/q/서든어택-칭호-질문-내공100-채택100-MjAzMDVfMTQ1NzQ2MTMx',
 N'50,000 نقطة + شخصية يونيك حمراء/زرقاء دائمة'),

(5, N'sadanjang', N'사단장', N'Division Commander', 5, 5,
 60000, N'BH.Magnum', NULL,
 N'노란색', N'أصفر', NULL, NULL, NULL,
 N'https://cboard.net/q/서든어택-칭호-질문-내공100-채택100-MjAzMDVfMTQ1NzQ2MTMx',
 N'60,000 نقطة + حق شراء BH.Magnum'),

(6, N'gundanjang', N'군단장', N'Corps Commander', 6, 6,
 80000, N'AK47 Infinity(K); M4A1 Infinity(LS)', NULL,
 N'분홍색', N'وردي', NULL, NULL, NULL,
 N'https://cboard.net/q/서든어택-칭호-질문-내공100-채택100-MjAzMDVfMTQ1NzQ2MTMx',
 N'80,000 نقطة + سلاحين'),

(7, N'saryeonggwan', N'사령관', N'Commander', 7, 7,
 100000, N'TRG21 Infinity(S)', NULL,
 N'빨간색', N'أحمر', NULL, NULL, NULL,
 N'https://cboard.net/q/서든어택-칭호-질문-내공100-채택100-MjAzMDVfMTQ1NzQ2MTMx',
 N'100,000 نقطة + TRG21 Infinity(S). أعلى لقب ترقية');
