#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
extract_assets.py — يبني شجرة أصول أسلحة ريفو من أرشيف الكلاينت.

الاستخدام:
    python3 extract_assets.py --rar /path/to/SAREVO-GameFull.rar --out ./client_tree

اختياري:
    --unrar PATH        مسار أداة فك الضغط (unrar أو 7z أو bsdtar)
    --prefix PREFIX     بادئة المسار داخل الأرشيف (افتراضي: يكتشفها تلقائيًا، عادة SAREVO/game/)
    --force             يعيد نسخ الملفات الموجودة (الافتراضي: يتخطاها — idempotent)
    --check-config      يفك تشفير WEAPONS.TXT ويطبع عدد الأقسام (اختبار للمفتاح)
    --keep-temp         يسيب مجلد الاستخراج المؤقت

المخرجات:
    <out>/<client paths...>     الملفات بمسارات الكلاينت
    <out>/MISSING.txt           الملفات المطلوبة اللي مش موجودة في الأرشيف
    <out>/EXTRACT_REPORT.txt    ملخص التشغيل

مفيش تدخل يدوي. لو ملف ناقص بيكمّل ويكتبه في MISSING.txt.
"""
import argparse, base64, os, re, shutil, subprocess, sys, tempfile

XOR_KEY = bytes([0x2D, 0xCC, 0x17])          # مفتاح تشفير ملفات SA_PS النصية
GAME_PREFIX_DEFAULT = "SAREVO/game/"

# كل الملفات المطلوبة (680) بمسارات الكلاينت
FILES = [
 "sa_interface/WEAPON/AK47.DTX",
 "sa_interface/WEAPON/AK47D.DTX",
 "sa_interface/WEAPON/AK47S.DTX",
 "sa_interface/WEAPON/AK47_IN.DTX",
 "sa_interface/WEAPON/AK47_IS.DTX",
 "sa_interface/WEAPON/AK47_KNIFE.DTX",
 "sa_interface/WEAPON/AK47_KNIFED.DTX",
 "sa_interface/WEAPON/AK47_KNIFES.DTX",
 "sa_interface/WEAPON/AK47_KNIFESD.DTX",
 "sa_interface/WEAPON/AK47_KNIFE_IN.DTX",
 "sa_interface/WEAPON/AK47_KNIFE_IS.DTX",
 "sa_interface/WEAPON/AK47_REDDRAGON.DTX",
 "sa_interface/WEAPON/AK47_REDDRAGOND.DTX",
 "sa_interface/WEAPON/AK47_REDDRAGONS.DTX",
 "sa_interface/WEAPON/AK47_REDDRAGON_IN.DTX",
 "sa_interface/WEAPON/AK47_REDDRAGON_IS.DTX",
 "sa_interface/WEAPON/AKS47_BLACK.DTX",
 "sa_interface/WEAPON/AKS47_BLACKD.DTX",
 "sa_interface/WEAPON/AKS47_BLACKS.DTX",
 "sa_interface/WEAPON/AKS47_BLACK_IN.DTX",
 "sa_interface/WEAPON/AKS47_BLACK_IS.DTX",
 "sa_interface/WEAPON/AKS74U.DTX",
 "sa_interface/WEAPON/AKS74UD.DTX",
 "sa_interface/WEAPON/AKS74US.DTX",
 "sa_interface/WEAPON/AKS74U_IN.DTX",
 "sa_interface/WEAPON/AKS74U_IS.DTX",
 "sa_interface/WEAPON/ASG12.DTX",
 "sa_interface/WEAPON/ASG12D.DTX",
 "sa_interface/WEAPON/ASG12S.DTX",
 "sa_interface/WEAPON/ASG12_IN.DTX",
 "sa_interface/WEAPON/ASG12_IS.DTX",
 "sa_interface/WEAPON/ASG12_V2.DTX",
 "sa_interface/WEAPON/ASG12_V2D.DTX",
 "sa_interface/WEAPON/ASG12_V2S.DTX",
 "sa_interface/WEAPON/ASG12_V2_IN.DTX",
 "sa_interface/WEAPON/ASG12_V2_IS.DTX",
 "sa_interface/WEAPON/B92FS.DTX",
 "sa_interface/WEAPON/B92FSD.DTX",
 "sa_interface/WEAPON/B92FSS.DTX",
 "sa_interface/WEAPON/B92FS_IN.DTX",
 "sa_interface/WEAPON/B92FS_IS.DTX",
 "sa_interface/WEAPON/C4.DTX",
 "sa_interface/WEAPON/C4K.DTX",
 "sa_interface/WEAPON/C4KS.DTX",
 "sa_interface/WEAPON/C4K_IN.DTX",
 "sa_interface/WEAPON/C4K_IS.DTX",
 "sa_interface/WEAPON/C4S.DTX",
 "sa_interface/WEAPON/C4_IN.DTX",
 "sa_interface/WEAPON/C4_IS.DTX",
 "sa_interface/WEAPON/CUSP.DTX",
 "sa_interface/WEAPON/CUSPD.DTX",
 "sa_interface/WEAPON/CUSPS.DTX",
 "sa_interface/WEAPON/CUSP_IN.DTX",
 "sa_interface/WEAPON/CUSP_IS.DTX",
 "sa_interface/WEAPON/C_ANACONDA.DTX",
 "sa_interface/WEAPON/C_ANACONDAD.DTX",
 "sa_interface/WEAPON/C_ANACONDAS.DTX",
 "sa_interface/WEAPON/C_ANACONDA_IN.DTX",
 "sa_interface/WEAPON/C_ANACONDA_IS.DTX",
 "sa_interface/WEAPON/ClassicAnaconda.dtx",
 "sa_interface/WEAPON/ClassicAnacondaD.DTX",
 "sa_interface/WEAPON/ClassicAnacondaS.DTX",
 "sa_interface/WEAPON/ClassicAnaconda_IN.DTX",
 "sa_interface/WEAPON/ClassicAnaconda_IS.DTX",
 "sa_interface/WEAPON/DRAGUNOV.DTX",
 "sa_interface/WEAPON/DRAGUNOVD.DTX",
 "sa_interface/WEAPON/DRAGUNOVS.DTX",
 "sa_interface/WEAPON/DRAGUNOV_IN.DTX",
 "sa_interface/WEAPON/DRAGUNOV_IS.DTX",
 "sa_interface/WEAPON/D_EAGLE.DTX",
 "sa_interface/WEAPON/D_EAGLED.DTX",
 "sa_interface/WEAPON/D_EAGLES.DTX",
 "sa_interface/WEAPON/D_EAGLE_BLACK.DTX",
 "sa_interface/WEAPON/D_EAGLE_BLACKD.DTX",
 "sa_interface/WEAPON/D_EAGLE_BLACKS.DTX",
 "sa_interface/WEAPON/D_EAGLE_BLACK_IN.DTX",
 "sa_interface/WEAPON/D_EAGLE_BLACK_IS.DTX",
 "sa_interface/WEAPON/D_EAGLE_IN.DTX",
 "sa_interface/WEAPON/D_EAGLE_IS.DTX",
 "sa_interface/WEAPON/D_EAGLE_S_BUTTERFLY.DTX",
 "sa_interface/WEAPON/D_EAGLE_S_BUTTERFLYD.DTX",
 "sa_interface/WEAPON/D_EAGLE_S_BUTTERFLYS.DTX",
 "sa_interface/WEAPON/D_EAGLE_S_BUTTERFLY_IN.DTX",
 "sa_interface/WEAPON/D_EAGLE_S_BUTTERFLY_IS.DTX",
 "sa_interface/WEAPON/D_EAGLE_S_HAWK.DTX",
 "sa_interface/WEAPON/D_EAGLE_S_HAWKD.DTX",
 "sa_interface/WEAPON/D_EAGLE_S_HAWKS.DTX",
 "sa_interface/WEAPON/D_EAGLE_S_HAWK_IN.DTX",
 "sa_interface/WEAPON/D_EAGLE_S_HAWK_IS.DTX",
 "sa_interface/WEAPON/FAMAS_F1.DTX",
 "sa_interface/WEAPON/FAMAS_F1D.DTX",
 "sa_interface/WEAPON/FAMAS_F1S.DTX",
 "sa_interface/WEAPON/FAMAS_F1_IN.DTX",
 "sa_interface/WEAPON/FAMAS_F1_IS.DTX",
 "sa_interface/WEAPON/FAMAS_F3.DTX",
 "sa_interface/WEAPON/FAMAS_F3D.DTX",
 "sa_interface/WEAPON/FAMAS_F3S.DTX",
 "sa_interface/WEAPON/FAMAS_F3_IN.DTX",
 "sa_interface/WEAPON/FAMAS_F3_IS.DTX",
 "sa_interface/WEAPON/FAMAS_old.DTX",
 "sa_interface/WEAPON/FAMAS_oldD.DTX",
 "sa_interface/WEAPON/FAMAS_oldS.DTX",
 "sa_interface/WEAPON/FAMAS_old_IN.DTX",
 "sa_interface/WEAPON/FAMAS_old_IS.DTX",
 "sa_interface/WEAPON/F_401.DTX",
 "sa_interface/WEAPON/F_401S.DTX",
 "sa_interface/WEAPON/F_401_IN.DTX",
 "sa_interface/WEAPON/F_401_IS.DTX",
 "sa_interface/WEAPON/G36.DTX",
 "sa_interface/WEAPON/G36D.DTX",
 "sa_interface/WEAPON/G36K.DTX",
 "sa_interface/WEAPON/G36KD.DTX",
 "sa_interface/WEAPON/G36KS.DTX",
 "sa_interface/WEAPON/G36K_IN.DTX",
 "sa_interface/WEAPON/G36K_IS.DTX",
 "sa_interface/WEAPON/G36S.DTX",
 "sa_interface/WEAPON/G36_IN.DTX",
 "sa_interface/WEAPON/G36_IS.DTX",
 "sa_interface/WEAPON/G_400.DTX",
 "sa_interface/WEAPON/G_400D.DTX",
 "sa_interface/WEAPON/G_400S.DTX",
 "sa_interface/WEAPON/G_400_IN.DTX",
 "sa_interface/WEAPON/G_400_IS.DTX",
 "sa_interface/WEAPON/G_400_old.DTX",
 "sa_interface/WEAPON/G_400_oldD.DTX",
 "sa_interface/WEAPON/G_400_oldS.DTX",
 "sa_interface/WEAPON/G_400_old_IN.DTX",
 "sa_interface/WEAPON/G_400_old_IS.DTX",
 "sa_interface/WEAPON/K2.DTX",
 "sa_interface/WEAPON/K2C.DTX",
 "sa_interface/WEAPON/K2CD.DTX",
 "sa_interface/WEAPON/K2CS.DTX",
 "sa_interface/WEAPON/K2C_IN.DTX",
 "sa_interface/WEAPON/K2C_IS.DTX",
 "sa_interface/WEAPON/K2D.DTX",
 "sa_interface/WEAPON/K2S.DTX",
 "sa_interface/WEAPON/K2_IN.DTX",
 "sa_interface/WEAPON/K2_IS.DTX",
 "sa_interface/WEAPON/KNIFE.DTX",
 "sa_interface/WEAPON/KNIFED.DTX",
 "sa_interface/WEAPON/KNIFES.DTX",
 "sa_interface/WEAPON/KNIFE_IN.DTX",
 "sa_interface/WEAPON/KNIFE_IS.DTX",
 "sa_interface/WEAPON/M16.DTX",
 "sa_interface/WEAPON/M16D.DTX",
 "sa_interface/WEAPON/M16S.DTX",
 "sa_interface/WEAPON/M16_IN.DTX",
 "sa_interface/WEAPON/M16_IS.DTX",
 "sa_interface/WEAPON/M4A1(S)_DEVIL.DTX",
 "sa_interface/WEAPON/M4A1(S)_DEVILD.DTX",
 "sa_interface/WEAPON/M4A1(S)_DEVILS.DTX",
 "sa_interface/WEAPON/M4A1(S)_DEVIL_IN.DTX",
 "sa_interface/WEAPON/M4A1(S)_DEVIL_IS.DTX",
 "sa_interface/WEAPON/M4A1.DTX",
 "sa_interface/WEAPON/M4A1D.DTX",
 "sa_interface/WEAPON/M4A1S.DTX",
 "sa_interface/WEAPON/M4A1_DEVGRU.DTX",
 "sa_interface/WEAPON/M4A1_DEVGRUD.DTX",
 "sa_interface/WEAPON/M4A1_DEVGRUS.DTX",
 "sa_interface/WEAPON/M4A1_DEVGRU_IN.DTX",
 "sa_interface/WEAPON/M4A1_DEVGRU_IS.DTX",
 "sa_interface/WEAPON/M4A1_IN.DTX",
 "sa_interface/WEAPON/M4A1_IS.DTX",
 "sa_interface/WEAPON/M4A1_SILVERHAWK.DTX",
 "sa_interface/WEAPON/M4A1_SILVERHAWKD.DTX",
 "sa_interface/WEAPON/M4A1_SILVERHAWKS.DTX",
 "sa_interface/WEAPON/M4A1_SILVERHAWK_IN.DTX",
 "sa_interface/WEAPON/M4A1_SILVERHAWK_IS.DTX",
 "sa_interface/WEAPON/M4A1_W_GHOST.DTX",
 "sa_interface/WEAPON/M4A1_W_GHOSTD.DTX",
 "sa_interface/WEAPON/M4A1_W_GHOSTS.DTX",
 "sa_interface/WEAPON/M4A1_W_GHOST_IN.DTX",
 "sa_interface/WEAPON/M4A1_W_GHOST_IS.DTX",
 "sa_interface/WEAPON/MG43.DTX",
 "sa_interface/WEAPON/MG43C.DTX",
 "sa_interface/WEAPON/MG43CD.DTX",
 "sa_interface/WEAPON/MG43CS.DTX",
 "sa_interface/WEAPON/MG43C_IN.DTX",
 "sa_interface/WEAPON/MG43C_IS.DTX",
 "sa_interface/WEAPON/MG43D.DTX",
 "sa_interface/WEAPON/MG43S.DTX",
 "sa_interface/WEAPON/MG43V2.DTX",
 "sa_interface/WEAPON/MG43V2D.DTX",
 "sa_interface/WEAPON/MG43V2S.DTX",
 "sa_interface/WEAPON/MG43V2_IN.DTX",
 "sa_interface/WEAPON/MG43V2_IS.DTX",
 "sa_interface/WEAPON/MG43_IN.DTX",
 "sa_interface/WEAPON/MG43_IS.DTX",
 "sa_interface/WEAPON/MP5.DTX",
 "sa_interface/WEAPON/MP5D.DTX",
 "sa_interface/WEAPON/MP5S.DTX",
 "sa_interface/WEAPON/MP5_IN.DTX",
 "sa_interface/WEAPON/MP5_IS.DTX",
 "sa_interface/WEAPON/MSG90.DTX",
 "sa_interface/WEAPON/MSG90D.DTX",
 "sa_interface/WEAPON/MSG90S.DTX",
 "sa_interface/WEAPON/MSG90_IN.DTX",
 "sa_interface/WEAPON/MSG90_IS.DTX",
 "sa_interface/WEAPON/P90.DTX",
 "sa_interface/WEAPON/P90D.DTX",
 "sa_interface/WEAPON/P90S.DTX",
 "sa_interface/WEAPON/P90_IN.DTX",
 "sa_interface/WEAPON/P90_IS.DTX",
 "sa_interface/WEAPON/P90_v2.dtx",
 "sa_interface/WEAPON/P90_v2_in.dtx",
 "sa_interface/WEAPON/P90_v2_is.dtx",
 "sa_interface/WEAPON/P90_v2_mg_is_nordic.dtx",
 "sa_interface/WEAPON/P90_v2_mg_is_nordic_in.dtx",
 "sa_interface/WEAPON/P90_v2_mg_is_nordic_is.dtx",
 "sa_interface/WEAPON/P90_v2_mg_is_nordicd.dtx",
 "sa_interface/WEAPON/P90_v2_mg_is_nordics.dtx",
 "sa_interface/WEAPON/P90_v2d.dtx",
 "sa_interface/WEAPON/P90_v2s.dtx",
 "sa_interface/WEAPON/SCAR.DTX",
 "sa_interface/WEAPON/SCARC.DTX",
 "sa_interface/WEAPON/SCARCD.DTX",
 "sa_interface/WEAPON/SCARCS.DTX",
 "sa_interface/WEAPON/SCARC_IN.DTX",
 "sa_interface/WEAPON/SCARC_IS.DTX",
 "sa_interface/WEAPON/SCARD.DTX",
 "sa_interface/WEAPON/SCARS.DTX",
 "sa_interface/WEAPON/SCAR_IN.DTX",
 "sa_interface/WEAPON/SCAR_IS.DTX",
 "sa_interface/WEAPON/SCAR_SANDSTORM.DTX",
 "sa_interface/WEAPON/SCAR_SANDSTORMD.DTX",
 "sa_interface/WEAPON/SCAR_SANDSTORMS.DTX",
 "sa_interface/WEAPON/SCAR_SANDSTORM_IN.DTX",
 "sa_interface/WEAPON/SCAR_SANDSTORM_IS.DTX",
 "sa_interface/WEAPON/SCOUTSR69.DTX",
 "sa_interface/WEAPON/SCOUTSR69D.DTX",
 "sa_interface/WEAPON/SCOUTSR69S.DTX",
 "sa_interface/WEAPON/SCOUTSR69_IN.DTX",
 "sa_interface/WEAPON/SCOUTSR69_IS.DTX",
 "sa_interface/WEAPON/SG_870.DTX",
 "sa_interface/WEAPON/SG_870D.DTX",
 "sa_interface/WEAPON/SG_870S.DTX",
 "sa_interface/WEAPON/SG_870_IN.DTX",
 "sa_interface/WEAPON/SG_870_IS.DTX",
 "sa_interface/WEAPON/SG_870_V2.DTX",
 "sa_interface/WEAPON/SG_870_V2D.DTX",
 "sa_interface/WEAPON/SG_870_V2S.DTX",
 "sa_interface/WEAPON/SG_870_V2_IN.DTX",
 "sa_interface/WEAPON/SG_870_V2_IS.DTX",
 "sa_interface/WEAPON/SMGU101.DTX",
 "sa_interface/WEAPON/SMGU101D.DTX",
 "sa_interface/WEAPON/SMGU101S.DTX",
 "sa_interface/WEAPON/SMGU101_IN.DTX",
 "sa_interface/WEAPON/SMGU101_IS.DTX",
 "sa_interface/WEAPON/S_402.DTX",
 "sa_interface/WEAPON/S_402D.DTX",
 "sa_interface/WEAPON/S_402S.DTX",
 "sa_interface/WEAPON/S_402_IN.DTX",
 "sa_interface/WEAPON/S_402_IS.DTX",
 "sa_interface/WEAPON/TRG21.DTX",
 "sa_interface/WEAPON/TRG21D.DTX",
 "sa_interface/WEAPON/TRG21S.DTX",
 "sa_interface/WEAPON/TRG21_DEVIL.DTX",
 "sa_interface/WEAPON/TRG21_DEVILD.DTX",
 "sa_interface/WEAPON/TRG21_DEVILS.DTX",
 "sa_interface/WEAPON/TRG21_DEVIL_IN.DTX",
 "sa_interface/WEAPON/TRG21_DEVIL_IS.DTX",
 "sa_interface/WEAPON/TRG21_IN.DTX",
 "sa_interface/WEAPON/TRG21_IS.DTX",
 "sa_interface/WEAPON/ak47_chaos.dtx",
 "sa_interface/WEAPON/ak47_chaos_in.dtx",
 "sa_interface/WEAPON/ak47_chaos_is.dtx",
 "sa_interface/WEAPON/ak47_chaosd.dtx",
 "sa_interface/WEAPON/ak47_chaoss.dtx",
 "sa_interface/WEAPON/ak47_isk_goldcarbon.dtx",
 "sa_interface/WEAPON/ak47_isk_goldcarbon_in.dtx",
 "sa_interface/WEAPON/ak47_isk_goldcarbon_is.dtx",
 "sa_interface/WEAPON/ak47_isk_goldcarbond.dtx",
 "sa_interface/WEAPON/ak47_isk_goldcarbons.dtx",
 "sa_interface/WEAPON/ak47_isk_goldcarbonsd.dtx",
 "sa_interface/WEAPON/classicd_eagle.dtx",
 "sa_interface/WEAPON/classicd_eagle_in.dtx",
 "sa_interface/WEAPON/classicd_eagled.dtx",
 "sa_interface/WEAPON/classicd_eagles.dtx",
 "sa_interface/WEAPON/d_dragongrenade.dtx",
 "sa_interface/WEAPON/d_dragongrenade_in.dtx",
 "sa_interface/WEAPON/d_dragongrenade_is.dtx",
 "sa_interface/WEAPON/d_dragongrenaded.dtx",
 "sa_interface/WEAPON/d_dragongrenades.dtx",
 "sa_interface/WEAPON/ddragonknife_anna.dtx",
 "sa_interface/WEAPON/ddragonknife_anna_in.dtx",
 "sa_interface/WEAPON/ddragonknife_anna_is.dtx",
 "sa_interface/WEAPON/ddragonknife_annad.dtx",
 "sa_interface/WEAPON/ddragonknife_annas.dtx",
 "sa_interface/WEAPON/deagle_s_goldcarbon.dtx",
 "sa_interface/WEAPON/deagle_s_goldcarbon_in.dtx",
 "sa_interface/WEAPON/deagle_s_goldcarbon_is.dtx",
 "sa_interface/WEAPON/deagle_s_goldcarbond.dtx",
 "sa_interface/WEAPON/deagle_s_goldcarbons.dtx",
 "sa_interface/WEAPON/famas(s)_devil.dtx",
 "sa_interface/WEAPON/famas(s)_devil_in.dtx",
 "sa_interface/WEAPON/famas(s)_devil_is.dtx",
 "sa_interface/WEAPON/famas(s)_devild.dtx",
 "sa_interface/WEAPON/famas(s)_devils.dtx",
 "sa_interface/WEAPON/knife(mg)_rainbow.dtx",
 "sa_interface/WEAPON/knife(mg)_rainbow_in.dtx",
 "sa_interface/WEAPON/knife(mg)_rainbow_is.dtx",
 "sa_interface/WEAPON/knife(mg)_rainbowd.dtx",
 "sa_interface/WEAPON/knife(mg)_rainbows.dtx",
 "sa_interface/WEAPON/m4a1_aim.dtx",
 "sa_interface/WEAPON/m4a1_aim_in.dtx",
 "sa_interface/WEAPON/m4a1_aim_is.dtx",
 "sa_interface/WEAPON/m4a1_aimd.dtx",
 "sa_interface/WEAPON/m4a1_aims.dtx",
 "sa_interface/WEAPON/mp5_ex.dtx",
 "sa_interface/WEAPON/mp5_ex_in.dtx",
 "sa_interface/WEAPON/mp5_ex_is.dtx",
 "sa_interface/WEAPON/mp5_exd.dtx",
 "sa_interface/WEAPON/mp5_exs.dtx",
 "sa_interface/WEAPON/p90_i_phoenix.dtx",
 "sa_interface/WEAPON/p90_i_phoenix_in.dtx",
 "sa_interface/WEAPON/p90_i_phoenix_is.dtx",
 "sa_interface/WEAPON/p90_i_phoenixd.dtx",
 "sa_interface/WEAPON/p90_i_phoenixs.dtx",
 "sa_interface/WEAPON/petitknife(s)_blue.dtx",
 "sa_interface/WEAPON/petitknife(s)_blue_in.dtx",
 "sa_interface/WEAPON/petitknife(s)_blue_is.dtx",
 "sa_interface/WEAPON/petitknife(s)_blued.dtx",
 "sa_interface/WEAPON/petitknife(s)_blues.dtx",
 "sa_interface/WEAPON/redd_knife.dtx",
 "sa_interface/WEAPON/redd_knife_in.dtx",
 "sa_interface/WEAPON/redd_knife_is.dtx",
 "sa_interface/WEAPON/redd_knifed.dtx",
 "sa_interface/WEAPON/redd_knifes.dtx",
 "sa_interface/WEAPON/scar_v2.dtx",
 "sa_interface/WEAPON/scar_v2_in.dtx",
 "sa_interface/WEAPON/scar_v2_is.dtx",
 "sa_interface/WEAPON/scar_v2d.dtx",
 "sa_interface/WEAPON/scar_v2s.dtx",
 "sa_interface/WEAPON/trg21(is)_b_rose.dtx",
 "sa_interface/WEAPON/trg21(is)_b_rose_in.dtx",
 "sa_interface/WEAPON/trg21(is)_b_rose_is.dtx",
 "sa_interface/WEAPON/trg21(is)_b_rosed.dtx",
 "sa_interface/WEAPON/trg21(is)_b_roses.dtx",
 "sa_interface/WEAPON/trg21_icegolem.dtx",
 "sa_interface/WEAPON/trg21_icegolem_in.dtx",
 "sa_interface/WEAPON/trg21_icegolem_is.dtx",
 "sa_interface/WEAPON/trg21_icegolemd.dtx",
 "sa_interface/WEAPON/trg21_icegolems.dtx",
 "sa_interface/WEAPON/trg21_infinity(s)_e.dtx",
 "sa_interface/WEAPON/trg21_infinity(s)_e_in.dtx",
 "sa_interface/WEAPON/trg21_infinity(s)_e_is.dtx",
 "sa_interface/WEAPON/trg21_infinity(s)_ed.dtx",
 "sa_interface/WEAPON/trg21_infinity(s)_es.dtx",
 "sa_interface/WEAPON/trg21_mg_goldcarbon.dtx",
 "sa_interface/WEAPON/trg21_mg_goldcarbon_in.dtx",
 "sa_interface/WEAPON/trg21_mg_goldcarbon_is.dtx",
 "sa_interface/WEAPON/trg21_mg_goldcarbond.dtx",
 "sa_interface/WEAPON/trg21_mg_goldcarbons.dtx",
 "sa_weapons/MODELS/20_m/m4a1.ltb",
 "sa_weapons/MODELS/PV/CMN/000.LTB",
 "sa_weapons/MODELS/PV/ET/000.ltb",
 "sa_weapons/MODELS/PV/ET/001.ltb",
 "sa_weapons/MODELS/PV/ET/002.ltb",
 "sa_weapons/MODELS/PV/ET/432.LTB",
 "sa_weapons/MODELS/PV/ET/classicgrenade_m.ltb",
 "sa_weapons/MODELS/PV/KN/000.ltb",
 "sa_weapons/MODELS/PV/KN/521.LTB",
 "sa_weapons/MODELS/PV/KN/fruit_knife_s_m.ltb",
 "sa_weapons/MODELS/PV/KN/knife_m.ltb",
 "sa_weapons/MODELS/PV/KT/000.LTB",
 "sa_weapons/MODELS/PV/PW/000.LTB",
 "sa_weapons/MODELS/PV/PW/002.LTB",
 "sa_weapons/MODELS/PV/PW/003.LTB",
 "sa_weapons/MODELS/PV/PW/004.LTB",
 "sa_weapons/MODELS/PV/PW/005.ltb",
 "sa_weapons/MODELS/PV/PW/006.LTB",
 "sa_weapons/MODELS/PV/PW/007.LTB",
 "sa_weapons/MODELS/PV/PW/008.LTB",
 "sa_weapons/MODELS/PV/PW/009.ltb",
 "sa_weapons/MODELS/PV/PW/010.LTB",
 "sa_weapons/MODELS/PV/PW/011.LTB",
 "sa_weapons/MODELS/PV/PW/012.LTB",
 "sa_weapons/MODELS/PV/PW/013.LTB",
 "sa_weapons/MODELS/PV/PW/014.LTB",
 "sa_weapons/MODELS/PV/PW/015.LTB",
 "sa_weapons/MODELS/PV/PW/016.ltb",
 "sa_weapons/MODELS/PV/PW/017.LTB",
 "sa_weapons/MODELS/PV/PW/022.LTB",
 "sa_weapons/MODELS/PV/PW/023.LTB",
 "sa_weapons/MODELS/PV/PW/024.LTB",
 "sa_weapons/MODELS/PV/PW/025.LTB",
 "sa_weapons/MODELS/PV/PW/030.ltb",
 "sa_weapons/MODELS/PV/PW/032.LTB",
 "sa_weapons/MODELS/PV/PW/034.ltb",
 "sa_weapons/MODELS/PV/PW/035.ltb",
 "sa_weapons/MODELS/PV/PW/287.ltb",
 "sa_weapons/MODELS/PV/PW/FAMAS_old.LTB",
 "sa_weapons/MODELS/PV/PW/FN_SCAR.LTB",
 "sa_weapons/MODELS/PV/PW/G36.LTB",
 "sa_weapons/MODELS/PV/PW/K2.LTB",
 "sa_weapons/MODELS/PV/PW/MG43.LTB",
 "sa_weapons/MODELS/PV/PW/P90_v2_m.ltb",
 "sa_weapons/MODELS/PV/PW/P90_v2_s_m.ltb",
 "sa_weapons/MODELS/PV/PW/ak47_SApass2_m.ltb",
 "sa_weapons/MODELS/PV/PW/ak47_isk_goldcarbon_m.ltb",
 "sa_weapons/MODELS/PV/PW/famas_s_m.ltb",
 "sa_weapons/MODELS/PV/PW/m4a1_aim_m.ltb",
 "sa_weapons/MODELS/PV/PW/mp5ex.ltb",
 "sa_weapons/MODELS/PV/PW/scar_v2_m.ltb",
 "sa_weapons/MODELS/PV/PW/trg21_icegolem_m.ltb",
 "sa_weapons/MODELS/PV/PW/trg21_is_goldcarbon_m.ltb",
 "sa_weapons/MODELS/PV/PW/trg21_is_rose_m.ltb",
 "sa_weapons/MODELS/PV/SW/000.LTB",
 "sa_weapons/MODELS/PV/SW/001.LTB",
 "sa_weapons/MODELS/PV/SW/002.LTB",
 "sa_weapons/MODELS/PV/SW/003.LTB",
 "sa_weapons/MODELS/PV/SW/005.LTB",
 "sa_weapons/MODELS/PV/SW/009.ltb",
 "sa_weapons/MODELS/PV/SW/321.ltb",
 "sa_weapons/MODELS/PV/SW/Anaconda_old.LTB",
 "sa_weapons/MODELS/PV/SW/DesertEgle_old.ltb",
 "sa_weapons/MODELS/PV/SW/deagle_s_goldcarbon_m.ltb",
 "sa_weapons/MODELS/TV/AK47_KNIFE.LTB",
 "sa_weapons/MODELS/TV/AKS47_BLACK.LTB",
 "sa_weapons/MODELS/TV/AKS74U.LTB",
 "sa_weapons/MODELS/TV/ANACONDA.LTB",
 "sa_weapons/MODELS/TV/Anaconda_old.ltb",
 "sa_weapons/MODELS/TV/BERETTA92FS.LTB",
 "sa_weapons/MODELS/TV/DE_silencer.ltb",
 "sa_weapons/MODELS/TV/DKNIFE.LTB",
 "sa_weapons/MODELS/TV/DRAGUNOV.LTB",
 "sa_weapons/MODELS/TV/D_DRAGONGRENADE.LTB",
 "sa_weapons/MODELS/TV/D_EAGLE_BLACK.LTB",
 "sa_weapons/MODELS/TV/Desert_old.ltb",
 "sa_weapons/MODELS/TV/EAGLE_SIL_DRAGON.LTB",
 "sa_weapons/MODELS/TV/FAMASF1.LTB",
 "sa_weapons/MODELS/TV/FAMAS_F3.LTB",
 "sa_weapons/MODELS/TV/FAMAS_old.LTB",
 "sa_weapons/MODELS/TV/FLASHBANG.LTB",
 "sa_weapons/MODELS/TV/G36.LTB",
 "sa_weapons/MODELS/TV/G36C.LTB",
 "sa_weapons/MODELS/TV/GRENADE.LTB",
 "sa_weapons/MODELS/TV/K2.LTB",
 "sa_weapons/MODELS/TV/K2C.LTB",
 "sa_weapons/MODELS/TV/KNIFE.LTB",
 "sa_weapons/MODELS/TV/M16A1.LTB",
 "sa_weapons/MODELS/TV/M4A1.LTB",
 "sa_weapons/MODELS/TV/M4A1_DEVGRU.LTB",
 "sa_weapons/MODELS/TV/M4A1_SUPER.LTB",
 "sa_weapons/MODELS/TV/MG43.LTB",
 "sa_weapons/MODELS/TV/MG43C.LTB",
 "sa_weapons/MODELS/TV/MP5.LTB",
 "sa_weapons/MODELS/TV/MP5EX.LTB",
 "sa_weapons/MODELS/TV/MSG90A.LTB",
 "sa_weapons/MODELS/TV/P90.LTB",
 "sa_weapons/MODELS/TV/P90_v2_3p.ltb",
 "sa_weapons/MODELS/TV/P90_v2_s_3p.ltb",
 "sa_weapons/MODELS/TV/REMINGTON870.LTB",
 "sa_weapons/MODELS/TV/SCARC.LTB",
 "sa_weapons/MODELS/TV/SCAR_SANDSTORM.LTB",
 "sa_weapons/MODELS/TV/SPAS12.LTB",
 "sa_weapons/MODELS/TV/SSG69.LTB",
 "sa_weapons/MODELS/TV/TIMEBOMB_KIT.LTB",
 "sa_weapons/MODELS/TV/TRG21.LTB",
 "sa_weapons/MODELS/TV/TRG21_super.ltb",
 "sa_weapons/MODELS/TV/TimeBomb.ltb",
 "sa_weapons/MODELS/TV/USP45.LTB",
 "sa_weapons/MODELS/TV/UZI.LTB",
 "sa_weapons/MODELS/TV/ak47.ltb",
 "sa_weapons/MODELS/TV/ak47_SApass2_3p.ltb",
 "sa_weapons/MODELS/TV/ak47_isk_goldcarbon_3p.ltb",
 "sa_weapons/MODELS/TV/deagle_s_goldcarbon_3p.ltb",
 "sa_weapons/MODELS/TV/desertegle.ltb",
 "sa_weapons/MODELS/TV/famas_s_3p.ltb",
 "sa_weapons/MODELS/TV/fn_scar.ltb",
 "sa_weapons/MODELS/TV/fruit_knife_s_3p.ltb",
 "sa_weapons/MODELS/TV/m4a1_aim_3p.ltb",
 "sa_weapons/MODELS/TV/m4a1_silencer.ltb",
 "sa_weapons/MODELS/TV/m4a1_wghost_infi.ltb",
 "sa_weapons/MODELS/TV/scar_v2_3p.ltb",
 "sa_weapons/MODELS/TV/smokegrenade.ltb",
 "sa_weapons/MODELS/TV/trg21_icegolem_3p.ltb",
 "sa_weapons/MODELS/TV/trg21_is_goldcarbon_3p.ltb",
 "sa_weapons/MODELS/TV/trg21_is_rose_3p.ltb",
 "sa_weapons/MODELS/WPV/CMN/000.LTB",
 "sa_weapons/MODELS/WPV/ET/000.ltb",
 "sa_weapons/MODELS/WPV/ET/001.ltb",
 "sa_weapons/MODELS/WPV/ET/002.ltb",
 "sa_weapons/MODELS/WPV/ET/432.LTB",
 "sa_weapons/MODELS/WPV/ET/classicgrenade_m.ltb",
 "sa_weapons/MODELS/WPV/KN/000.ltb",
 "sa_weapons/MODELS/WPV/KN/521.LTB",
 "sa_weapons/MODELS/WPV/KN/fruit_knife_s_w.ltb",
 "sa_weapons/MODELS/WPV/KN/knife_w.ltb",
 "sa_weapons/MODELS/WPV/KT/000.LTB",
 "sa_weapons/MODELS/WPV/PW/000.LTB",
 "sa_weapons/MODELS/WPV/PW/001.LTB",
 "sa_weapons/MODELS/WPV/PW/002.LTB",
 "sa_weapons/MODELS/WPV/PW/003.LTB",
 "sa_weapons/MODELS/WPV/PW/004.LTB",
 "sa_weapons/MODELS/WPV/PW/005.ltb",
 "sa_weapons/MODELS/WPV/PW/006.LTB",
 "sa_weapons/MODELS/WPV/PW/007.LTB",
 "sa_weapons/MODELS/WPV/PW/008.LTB",
 "sa_weapons/MODELS/WPV/PW/009.LTB",
 "sa_weapons/MODELS/WPV/PW/010.LTB",
 "sa_weapons/MODELS/WPV/PW/011.LTB",
 "sa_weapons/MODELS/WPV/PW/012.LTB",
 "sa_weapons/MODELS/WPV/PW/013.LTB",
 "sa_weapons/MODELS/WPV/PW/014.ltb",
 "sa_weapons/MODELS/WPV/PW/015.LTB",
 "sa_weapons/MODELS/WPV/PW/016.ltb",
 "sa_weapons/MODELS/WPV/PW/017.LTB",
 "sa_weapons/MODELS/WPV/PW/022.ltb",
 "sa_weapons/MODELS/WPV/PW/023.LTB",
 "sa_weapons/MODELS/WPV/PW/024.LTB",
 "sa_weapons/MODELS/WPV/PW/025.LTB",
 "sa_weapons/MODELS/WPV/PW/030.ltb",
 "sa_weapons/MODELS/WPV/PW/032.LTB",
 "sa_weapons/MODELS/WPV/PW/034.ltb",
 "sa_weapons/MODELS/WPV/PW/035.ltb",
 "sa_weapons/MODELS/WPV/PW/287.ltb",
 "sa_weapons/MODELS/WPV/PW/FAMAS_old.LTB",
 "sa_weapons/MODELS/WPV/PW/FN_SCAR.LTB",
 "sa_weapons/MODELS/WPV/PW/G36.LTB",
 "sa_weapons/MODELS/WPV/PW/K2.LTB",
 "sa_weapons/MODELS/WPV/PW/MG43.LTB",
 "sa_weapons/MODELS/WPV/PW/P90_v2_s_w.ltb",
 "sa_weapons/MODELS/WPV/PW/P90_v2_w.ltb",
 "sa_weapons/MODELS/WPV/PW/ak47_SApass2_w.ltb",
 "sa_weapons/MODELS/WPV/PW/ak47_isk_goldcarbon_w.ltb",
 "sa_weapons/MODELS/WPV/PW/famas_s_w.ltb",
 "sa_weapons/MODELS/WPV/PW/m4a1_aim_w.ltb",
 "sa_weapons/MODELS/WPV/PW/mp5ex.ltb",
 "sa_weapons/MODELS/WPV/PW/scar_v2_w.ltb",
 "sa_weapons/MODELS/WPV/PW/trg21_icegolem_w.ltb",
 "sa_weapons/MODELS/WPV/PW/trg21_is_goldcarbon_w.ltb",
 "sa_weapons/MODELS/WPV/PW/trg21_is_rose_w.ltb",
 "sa_weapons/MODELS/WPV/SW/000.LTB",
 "sa_weapons/MODELS/WPV/SW/001.LTB",
 "sa_weapons/MODELS/WPV/SW/002.LTB",
 "sa_weapons/MODELS/WPV/SW/003.LTB",
 "sa_weapons/MODELS/WPV/SW/005.LTB",
 "sa_weapons/MODELS/WPV/SW/009.ltb",
 "sa_weapons/MODELS/WPV/SW/321.ltb",
 "sa_weapons/MODELS/WPV/SW/Anaconda_old.LTB",
 "sa_weapons/MODELS/WPV/SW/DesertEgle_old.ltb",
 "sa_weapons/MODELS/WPV/SW/deagle_s_goldcarbon_w.ltb",
 "sa_weapons/SKINS/PV/AK47_BLACK.DTX",
 "sa_weapons/SKINS/PV/AKS74U.DTX",
 "sa_weapons/SKINS/PV/ASG_12_V2.DTX",
 "sa_weapons/SKINS/PV/BERETTA92FS.DTX",
 "sa_weapons/SKINS/PV/COLTANACONDA.DTX",
 "sa_weapons/SKINS/PV/C_MG43.DTX",
 "sa_weapons/SKINS/PV/ColtAnaconda_old.dtx",
 "sa_weapons/SKINS/PV/D.EAGLE_BLACK.DTX",
 "sa_weapons/SKINS/PV/D.EAGLE_SILVERHAWK.DTX",
 "sa_weapons/SKINS/PV/DRAGUNVO.DTX",
 "sa_weapons/SKINS/PV/D_DRAGONGRENADE.DTX",
 "sa_weapons/SKINS/PV/DesertEagle_old.dtx",
 "sa_weapons/SKINS/PV/FAMAS.DTX",
 "sa_weapons/SKINS/PV/FAMAS_F3.DTX",
 "sa_weapons/SKINS/PV/FAMAS_old.DTX",
 "sa_weapons/SKINS/PV/FLASHBANG.DTX",
 "sa_weapons/SKINS/PV/FN_SCAR512.DTX",
 "sa_weapons/SKINS/PV/G36.DTX",
 "sa_weapons/SKINS/PV/G36C.DTX",
 "sa_weapons/SKINS/PV/K2.DTX",
 "sa_weapons/SKINS/PV/K2C.DTX",
 "sa_weapons/SKINS/PV/KNIFE.DTX",
 "sa_weapons/SKINS/PV/M16A1.DTX",
 "sa_weapons/SKINS/PV/M4A1.DTX",
 "sa_weapons/SKINS/PV/M4A1INFINITY_SILVERHAWK.DTX",
 "sa_weapons/SKINS/PV/M4A1_DEVGRU.DTX",
 "sa_weapons/SKINS/PV/MG43.DTX",
 "sa_weapons/SKINS/PV/MG43_V2_1.DTX",
 "sa_weapons/SKINS/PV/MP5.DTX",
 "sa_weapons/SKINS/PV/MSG90A.DTX",
 "sa_weapons/SKINS/PV/P90.DTX",
 "sa_weapons/SKINS/PV/P90_Phoenix_default.dtx",
 "sa_weapons/SKINS/PV/REMINGTON870.DTX",
 "sa_weapons/SKINS/PV/SCARC.DTX",
 "sa_weapons/SKINS/PV/SCAR_SANDSTORM.DTX",
 "sa_weapons/SKINS/PV/SG_870_V2.DTX",
 "sa_weapons/SKINS/PV/SPAS12.DTX",
 "sa_weapons/SKINS/PV/SSG69.DTX",
 "sa_weapons/SKINS/PV/Scar_v2.dtx",
 "sa_weapons/SKINS/PV/TIMEBOMB.DTX",
 "sa_weapons/SKINS/PV/TIMEBOMB_KIT.DTX",
 "sa_weapons/SKINS/PV/USP45.DTX",
 "sa_weapons/SKINS/PV/UZI.DTX",
 "sa_weapons/SKINS/PV/ak47.dtx",
 "sa_weapons/SKINS/PV/ak47_SApass2_default.dtx",
 "sa_weapons/SKINS/PV/ak47_isk_goldcarbon_default.dtx",
 "sa_weapons/SKINS/PV/ak47_reddragon.dtx",
 "sa_weapons/SKINS/PV/anna_dknife.dtx",
 "sa_weapons/SKINS/PV/classicgrenade.dtx",
 "sa_weapons/SKINS/PV/deagle_s_gain.dtx",
 "sa_weapons/SKINS/PV/deagle_s_goldcarbon_default.dtx",
 "sa_weapons/SKINS/PV/deserteagle.dtx",
 "sa_weapons/SKINS/PV/dragon_knife_rdragon.dtx",
 "sa_weapons/SKINS/PV/famas_s_devil.dtx",
 "sa_weapons/SKINS/PV/fruit_knife_blue.dtx",
 "sa_weapons/SKINS/PV/grenade.dtx",
 "sa_weapons/SKINS/PV/knife_translucence_rainbow.dtx",
 "sa_weapons/SKINS/PV/m4a1_devil.dtx",
 "sa_weapons/SKINS/PV/m4a1_infi.dtx",
 "sa_weapons/SKINS/PV/mp5_infinity_default.dtx",
 "sa_weapons/SKINS/PV/p90_v2.dtx",
 "sa_weapons/SKINS/PV/p90_v2_s_nordic.dtx",
 "sa_weapons/SKINS/PV/smokegrenade.dtx",
 "sa_weapons/SKINS/PV/trg21.dtx",
 "sa_weapons/SKINS/PV/trg21_devil.dtx",
 "sa_weapons/SKINS/PV/trg21_is_goldcarbon_default.dtx",
 "sa_weapons/SKINS/PV/trg21_is_icegolem_default.dtx",
 "sa_weapons/SKINS/PV/trg21_is_rose_default.dtx",
 "sa_weapons/SKINS/TV/AKS47_BLACK.DTX",
 "sa_weapons/SKINS/TV/AKS74U.DTX",
 "sa_weapons/SKINS/TV/ANACONDA.DTX",
 "sa_weapons/SKINS/TV/ANACONDA_old.DTX",
 "sa_weapons/SKINS/TV/ASG_12_V2.DTX",
 "sa_weapons/SKINS/TV/BERETTA92FS.DTX",
 "sa_weapons/SKINS/TV/C_MG43.DTX",
 "sa_weapons/SKINS/TV/D.EEAGLE_SILVERHAWK.DTX",
 "sa_weapons/SKINS/TV/DESERTEAGLE.DTX",
 "sa_weapons/SKINS/TV/DRAGUNVO.DTX",
 "sa_weapons/SKINS/TV/D_DRAGONGRENADE.DTX",
 "sa_weapons/SKINS/TV/D_EAGLE_BLACK.DTX",
 "sa_weapons/SKINS/TV/DesertEagle_old.dtx",
 "sa_weapons/SKINS/TV/FAMAS.DTX",
 "sa_weapons/SKINS/TV/FAMAS_F3.DTX",
 "sa_weapons/SKINS/TV/FAMAS_old.DTX",
 "sa_weapons/SKINS/TV/FLASHBANG.DTX",
 "sa_weapons/SKINS/TV/FN_SCAR.DTX",
 "sa_weapons/SKINS/TV/G36.DTX",
 "sa_weapons/SKINS/TV/G36C.DTX",
 "sa_weapons/SKINS/TV/GRENADE.DTX",
 "sa_weapons/SKINS/TV/K2.DTX",
 "sa_weapons/SKINS/TV/K2C.DTX",
 "sa_weapons/SKINS/TV/KNIFE.DTX",
 "sa_weapons/SKINS/TV/M16A1.DTX",
 "sa_weapons/SKINS/TV/M4A1.DTX",
 "sa_weapons/SKINS/TV/M4A1INFINITY_SILVERHAWK.DTX",
 "sa_weapons/SKINS/TV/M4A1_DEVGRU.DTX",
 "sa_weapons/SKINS/TV/M4A1_INFINITY.DTX",
 "sa_weapons/SKINS/TV/MG43.DTX",
 "sa_weapons/SKINS/TV/MG43_V2.DTX",
 "sa_weapons/SKINS/TV/MP5.DTX",
 "sa_weapons/SKINS/TV/MSG90A.DTX",
 "sa_weapons/SKINS/TV/P90.DTX",
 "sa_weapons/SKINS/TV/REMINGTON870.DTX",
 "sa_weapons/SKINS/TV/SCARC.DTX",
 "sa_weapons/SKINS/TV/SCAR_SANDSTORM.DTX",
 "sa_weapons/SKINS/TV/SG_870_V2.DTX",
 "sa_weapons/SKINS/TV/SSG69.DTX",
 "sa_weapons/SKINS/TV/Scar_v2_3p.dtx",
 "sa_weapons/SKINS/TV/TIMEBOMB_KIT.DTX",
 "sa_weapons/SKINS/TV/TRG21.DTX",
 "sa_weapons/SKINS/TV/TRG21_SUPER.DTX",
 "sa_weapons/SKINS/TV/TimeBomb.dtx",
 "sa_weapons/SKINS/TV/USP45.DTX",
 "sa_weapons/SKINS/TV/UZI.DTX",
 "sa_weapons/SKINS/TV/ak47.dtx",
 "sa_weapons/SKINS/TV/ak47_SApass2_3p.dtx",
 "sa_weapons/SKINS/TV/ak47_isk_goldcarbon_3p.dtx",
 "sa_weapons/SKINS/TV/ak47_reddragon_3p.dtx",
 "sa_weapons/SKINS/TV/anna_dknife.dtx",
 "sa_weapons/SKINS/TV/deagle_s_gain_3p.dtx",
 "sa_weapons/SKINS/TV/deagle_s_goldcarbon_3p.dtx",
 "sa_weapons/SKINS/TV/dragon_knife_rdragon_3p.dtx",
 "sa_weapons/SKINS/TV/famas_s_devil_3p.dtx",
 "sa_weapons/SKINS/TV/fruit_knife_blue_3p.dtx",
 "sa_weapons/SKINS/TV/knife_translucence_rainbow_3p.dtx",
 "sa_weapons/SKINS/TV/m4a1_s_is_devil.dtx",
 "sa_weapons/SKINS/TV/m4a1_wghost_infi.dtx",
 "sa_weapons/SKINS/TV/mp5_ex_d.dtx",
 "sa_weapons/SKINS/TV/p90_phoenix_3p.dtx",
 "sa_weapons/SKINS/TV/p90_v2.dtx",
 "sa_weapons/SKINS/TV/p90_v2_s_nordic_3p.dtx",
 "sa_weapons/SKINS/TV/smokegrenade.dtx",
 "sa_weapons/SKINS/TV/spas12.dtx",
 "sa_weapons/SKINS/TV/trg21_devil.dtx",
 "sa_weapons/SKINS/TV/trg21_is_goldcarbon_3p.dtx",
 "sa_weapons/SKINS/TV/trg21_is_icegolem_3p.dtx",
 "sa_weapons/SKINS/TV/trg21_is_rose_3p.dtx"
]

def find_extractor(explicit=None):
    if explicit:
        return explicit
    for name in ("unrar", "7z", "7zz", "bsdtar"):
        p = shutil.which(name)
        if p:
            return p
    return None

def list_archive(tool, rar):
    try:
        if tool.endswith("bsdtar"):
            out = subprocess.run([tool, "-tf", rar], capture_output=True, text=True, timeout=600).stdout
        else:
            out = subprocess.run([tool, "lb", rar], capture_output=True, text=True, timeout=600).stdout
        names = [l.strip() for l in out.splitlines() if l.strip()]
        return names
    except Exception:
        return []

def detect_prefix(tool, rar, files):
    names = list_archive(tool, rar)
    if not names:
        return GAME_PREFIX_DEFAULT
    lines = set(n.lower() for n in names)
    probe = files[0].lower()
    if probe in lines:
        return ""
    for pref in (GAME_PREFIX_DEFAULT, "game/", "SAREVO/Game/"):
        if (pref + probe).lower() in lines:
            return pref
    return GAME_PREFIX_DEFAULT

def extract(tool, rar, prefix, files, tmp):
    files = list(files)
    lst = os.path.join(tmp, "_list.txt")
    with open(lst, "w", encoding="utf-8") as f:
        for p in files:
            f.write(prefix + p + "\n")
    if tool.endswith("bsdtar"):
        cmd = [tool, "-xf", rar, "-C", tmp, "-T", lst]
    elif tool.endswith("7z") or tool.endswith("7zz"):
        cmd = [tool, "x", "-y", "-o" + tmp, rar, "@" + lst]
    else:
        cmd = [tool, "x", "-o+", "-inul", rar, "@" + lst, tmp + os.sep]
    r = subprocess.run(cmd, capture_output=True, text=True)
    return r.returncode, (r.stderr or "")[-400:]

def decrypt_config(raw):
    out = []
    for line in raw.replace(b"\r\n", b"\n").split(b"\n"):
        if not line.strip():
            out.append("")
            continue
        try:
            d = base64.b64decode(line)
        except Exception:
            out.append("")
            continue
        out.append(bytes(b ^ XOR_KEY[i % 3] for i, b in enumerate(d)).decode("latin1"))
    return "\n".join(out)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rar", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--unrar")
    ap.add_argument("--prefix")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--check-config", action="store_true")
    ap.add_argument("--keep-temp", action="store_true")
    a = ap.parse_args()

    if not os.path.isfile(a.rar):
        sys.exit("Archive not found: %s" % a.rar)
    tool = find_extractor(a.unrar)
    if not tool:
        sys.exit("Need unrar (RAR5), 7z or bsdtar on PATH. p7zip 16.02 does NOT read this RAR5 archive.")

    os.makedirs(a.out, exist_ok=True)
    prefix = a.prefix if a.prefix is not None else detect_prefix(tool, a.rar, FILES)

    tmp = tempfile.mkdtemp(prefix="revo_extract_")
    print("extractor: %s\nprefix: %r\ntemp: %s" % (tool, prefix, tmp))
    extra = []
    if a.check_config:
        extra = ["SA_PS/SA_SCRIPTS/WEAPONS.TXT"]
    rc, err = extract(tool, a.rar, prefix, FILES + extra, tmp)
    if rc not in (0, 1):
        print("extractor exit=%s %s" % (rc, err))

    copied = skipped = 0
    missing = []
    total = 0
    for p in FILES:
        src = os.path.join(tmp, prefix.replace("/", os.sep), p.replace("/", os.sep))
        if not os.path.exists(src):
            # جرّب بدون البادئة (بعض الأرشيفات بتخزن المسار مباشرة)
            alt = os.path.join(tmp, p.replace("/", os.sep))
            src = alt if os.path.exists(alt) else src
        dst = os.path.join(a.out, p.replace("/", os.sep))
        if not os.path.exists(src):
            missing.append(p)
            continue
        if os.path.exists(dst) and not a.force:
            skipped += 1
            total += os.path.getsize(dst)
            continue
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(src, dst)
        copied += 1
        total += os.path.getsize(dst)

    with open(os.path.join(a.out, "MISSING.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(missing) + ("\n" if missing else ""))
    report = ("files required: %d\ncopied: %d\nskipped (already present): %d\nmissing: %d\ntotal size: %.1f MB\n"
              % (len(FILES), copied, skipped, len(missing), total / 1048576.0))
    with open(os.path.join(a.out, "EXTRACT_REPORT.txt"), "w", encoding="utf-8") as f:
        f.write(report)
    print(report)
    if missing:
        print("missing files listed in MISSING.txt")

    if a.check_config:
        cfg = os.path.join(tmp, prefix.replace("/", os.sep), "SA_PS", "SA_SCRIPTS", "WEAPONS.TXT")
        if os.path.exists(cfg):
            txt = decrypt_config(open(cfg, "rb").read())
            n = len(re.findall(r"^\[", txt, re.M))
            print("WEAPONS.TXT decrypted OK — sections: %d" % n)
        else:
            print("WEAPONS.TXT not found in archive (skip --check-config)")

    if not a.keep_temp:
        shutil.rmtree(tmp, ignore_errors=True)

if __name__ == "__main__":
    main()
