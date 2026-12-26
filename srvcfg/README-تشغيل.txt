full-v6 - تشغيل السيرفر والكلاينت من أول مرة
==========================================

الملفات اللي في الزيب
---------------------
Game\                    الكلاينت: SuddenAttack.exe و CShell.dll و Object.lto والمابات
Server\GameServer.exe    السيرفر
Server\Config.ini        اتصال الداتابيز والآيبي والبورت
Server\Table.ini         أرقام الأوضاع (bighead / vampire) وأرقام المعادلات
Server\Shop.ini          كتالوج الشوب
SQL\                     سكربتات الداتابيز
Event.txt                السيرفر بيعمله لوحده أول ما يشتغل - مش محتاج تعمله

الترتيب
-------
1) الداتابيز: شغّل سكربتات مجلد SQL على نفس الداتابيز وبالترتيب ده:
   01_schema.sql
   02_config.sql
   04_seed_2012.sql
   06_record_sp.sql
   07_weapon_map.sql
   05_verify.sql
   SP_GS_RESPAWN_PAY_U.sql   (بتاعنا، بعدهم كلهم)

2) Server\Config.ini: عدّل DB_Conn وحط اسم السيرفر والانستنس واسم الداتابيز
   واليوزر والباسورد بتاعك مكان الـplaceholders. عدّل IP لو اللاعبين هيجوا من
   بره الجهاز (0.0.0.0 بدل 127.0.0.1). البورت 12000 ومكتوب كمان في
   run-client.bat، فلو غيّرته غيّره في الاتنين.

3) شغّل Server\GameServer.exe من جوه فولدر Server (لازم Config.ini وTable.ini
   وShop.ini يبقوا جنبه). المفروض يطبع:
   Starting Sudden Attack Servers , please wait...
   وبعده Server Start

4) بعد كده شغّل الكلاينت من جذر الزيب: run-client.bat
   (بيشغّل SuddenAttack.exe بـ +windowed 1 +ServerIP 127.0.0.1 +ServerPort 12000)

ملاحظات
-------
- أرقام المعادلات في Table.ini منقولة من سيرفر 4ever شغال. [PENALTY] MONEY = -200
  معناها خصم 200 من الفلوس عند الخروج من الروم في نص الجولة أو قطع الاتصال.
- لو السيرفر قال Create Fail!! يبقى الاتصال بالداتابيز فشل - راجع DB_Conn.
- فيه انهيار معروف 0xC0000374 بيحصل تقريبًا مرة كل ١٠ تشغيلات وهو واقف من غير
  اتصال، وده موجود في كود ٢٠٠٩ الأصلي (اتأكدنا إن السيرفر القديم بيقع بنفس المعدل).
