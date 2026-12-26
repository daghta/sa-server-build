-- =====================================================================
-- ach_weapon_model - generated from WEAPONS.TXT
-- generator: gen_weapon_map.py (its header carries the evidence)
-- weapon_id = WEAPON::nId = the section number, which is the value the
-- client puts in NN_Kill::m_nModelID.  75 sections in the file, 71 mapped.
-- =====================================================================
SET NOCOUNT ON;
GO

DELETE FROM dbo.ach_weapon_model;
GO

INSERT INTO dbo.ach_weapon_model (weapon_id, item_id, note)
SELECT v.weapon_id, i.id, v.note
  FROM (VALUES
    (0, N'jeongong.melee', N'SA_Knife [melee] AniType=2 (melee)'),
    (1, N'jeongong.secondary', N'SA_DesertEagle [secondary] AniType=1 (pistol)'),
    (2, N'jeongong.secondary', N'SA_Anaconda [secondary] AniType=1 (pistol)'),
    (3, N'jeongong.special', N'SA_AK74u [special] AniType=0 (rifle family) + name, base weapon ''ak74u'' (class)'),
    (4, N'jeongong.assault', N'SA_M4A3 [assault] AniType=0 (rifle family) + name, base weapon ''m4a3'' (catalog)'),
    (5, N'jeongong.special', N'SA_MP5 [special] AniType=0 (rifle family) + name, base weapon ''mp5'' (catalog)'),
    (6, N'jeongong.sniper', N'SA_Dragunov [sniper] AniType=4 (sniper)'),
    (7, N'jeongong.sniper', N'SA_MSG90A [sniper] AniType=4 (sniper)'),
    (8, N'jeongong.thrown', N'S_Grenade [thrown] AniType=3 (throw)'),
    (9, N'jeongong.assault', N'SA_AKs47 [assault] AniType=0 (rifle family) + name, base weapon ''aks47'' (catalog)'),
    (10, N'jeongong.secondary', N'SA_Beretta [secondary] AniType=1 (pistol)'),
    (11, N'jeongong.assault', N'SA_M16A1 [assault] AniType=0 (rifle family) + name, skin of base weapon ''m16'' (class)'),
    (12, N'jeongong.special', N'SA_Remington [special] AniType=5 (shotgun)'),
    (13, N'jeongong.special', N'SA_Spas [special] AniType=5 (shotgun)'),
    (14, N'jeongong.assault', N'SA_FAMAS [assault] AniType=0 (rifle family) + name, base weapon ''famas'' (catalog)'),
    (15, N'jeongong.assault', N'SA_G36 [assault] AniType=0 (rifle family) + name, base weapon ''g36'' (class)'),
    (16, N'jeongong.special', N'SA_P90 [special] AniType=0 (rifle family) + name, base weapon ''p90'' (class)'),
    (17, N'jeongong.sniper', N'SA_SSG69 [sniper] AniType=4 (sniper)'),
    (18, N'jeongong.special', N'SA_UZI [special] AniType=0 (rifle family) + name, base weapon ''uzi'' (class)'),
    (19, N'jeongong.secondary', N'SA_USP45 [secondary] AniType=1 (pistol)'),
    (22, N'jeongong.sniper', N'SA_TRG21 [sniper] AniType=4 (sniper)'),
    (23, N'jeongong.special', N'SA_MG43 [special] AniType=0 (rifle family) + name, base weapon ''mg43'' (catalog)'),
    (24, N'jeongong.assault', N'SA_SCAR [assault] AniType=0 (rifle family) + name, base weapon ''scar'' (catalog)'),
    (25, N'jeongong.assault', N'SA_K2 [assault] AniType=0 (rifle family) + name, base weapon ''k2'' (class)'),
    (26, N'jeongong.melee', N'PILE [melee] AniType=2 (melee)'),
    (27, N'jeongong.melee', N'VAMPIREKNIFE [melee] AniType=2 (melee)'),
    (28, N'jeongong.melee', N'SILVER_PILE [melee] AniType=2 (melee)'),
    (29, N'jeongong.assault', N'SA_AK47BLACK [assault] AniType=0 (rifle family) + name, skin of base weapon ''ak47'' (catalog)'),
    (30, N'jeongong.assault', N'AK47_RDragon2 [assault] AniType=0 (rifle family) + name, skin of base weapon ''ak47'' (catalog)'),
    (31, N'jeongong.assault', N'AK47_KNIFE [assault] owner decision: AK-47 + bayonet, not a combat knife (30 rounds, AKs47 ammo, AniType=0)'),
    (32, N'jeongong.assault', N'SA_AK47_Goldcarbon [assault] AniType=0 (rifle family) + name, skin of base weapon ''ak47'' (catalog)'),
    (33, N'jeongong.assault', N'AK47_Chaos [assault] AniType=0 (rifle family) + name, skin of base weapon ''ak47'' (catalog)'),
    (34, N'jeongong.assault', N'M4A1_WGHOST [assault] AniType=0 (rifle family) + name, skin of base weapon ''m4a1'' (catalog)'),
    (35, N'jeongong.assault', N'SA_M4A1DEVGRU [assault] AniType=0 (rifle family) + name, skin of base weapon ''m4a1'' (catalog)'),
    (36, N'jeongong.assault', N'SA_M4A1SILVERHAWK [assault] AniType=0 (rifle family) + name, skin of base weapon ''m4a1'' (catalog)'),
    (37, N'jeongong.assault', N'M4A1_AIM [assault] AniType=0 (rifle family) + name, skin of base weapon ''m4a1'' (catalog)'),
    (38, N'jeongong.assault', N'M4A1_s_devil [assault] AniType=0 (rifle family) + name, skin of base weapon ''m4a1'' (catalog)'),
    (39, N'jeongong.secondary', N'SA_DEAGLE_S [secondary] AniType=1 (pistol)'),
    (40, N'jeongong.secondary', N'DEAGLE_S_CARBON [secondary] AniType=1 (pistol)'),
    (41, N'jeongong.secondary', N'SA_DEAGLEVH [secondary] AniType=1 (pistol)'),
    (42, N'jeongong.secondary', N'SA_DEAGLE_HAWK [secondary] AniType=1 (pistol)'),
    (43, N'jeongong.secondary', N'SA_DesertEagle_old [secondary] AniType=1 (pistol)'),
    (44, N'jeongong.special', N'SA_MP5EX [special] AniType=0 (rifle family) + name, skin of base weapon ''mp5'' (catalog)'),
    (45, N'jeongong.special', N'SA_P90v2 [special] AniType=0 (rifle family) + name, skin of base weapon ''p90'' (class)'),
    (46, N'jeongong.special', N'SA_P90v2_skin [special] AniType=0 (rifle family) + name, skin of base weapon ''p90'' (class)'),
    (47, N'jeongong.special', N'SA_P90_skin [special] AniType=0 (rifle family) + name, skin of base weapon ''p90'' (class)'),
    (48, N'jeongong.sniper', N'SA_TRG21_goldcarbon [sniper] AniType=4 (sniper)'),
    (49, N'jeongong.sniper', N'TRG21_infinity_s [sniper] AniType=4 (sniper)'),
    (50, N'jeongong.sniper', N'SA_TRG21_Devil [sniper] AniType=4 (sniper)'),
    (51, N'jeongong.sniper', N'TRG21_ROSE [sniper] AniType=4 (sniper)'),
    (52, N'jeongong.sniper', N'TRG21_ICEGOLEM [sniper] AniType=4 (sniper)'),
    (53, N'jeongong.assault', N'SA_SCARC [assault] AniType=0 (rifle family) + name, skin of base weapon ''scar'' (catalog)'),
    (54, N'jeongong.assault', N'SA_SCARSAND [assault] AniType=0 (rifle family) + name, skin of base weapon ''scar'' (catalog)'),
    (55, N'jeongong.assault', N'SA_SCARv2 [assault] AniType=0 (rifle family) + name, skin of base weapon ''scar'' (catalog)'),
    (56, N'jeongong.assault', N'SA_FAMAS_DEVIL [assault] AniType=0 (rifle family) + name, skin of base weapon ''famas'' (catalog)'),
    (57, N'jeongong.assault', N'SA_FAMASF3 [assault] AniType=0 (rifle family) + name, skin of base weapon ''famas'' (catalog)'),
    (58, N'jeongong.assault', N'SA_FAMAS_old [assault] AniType=0 (rifle family) + name, skin of base weapon ''famas'' (catalog)'),
    (59, N'jeongong.melee', N'DDragonKnife_Anna [melee] AniType=2 (melee)'),
    (60, N'jeongong.melee', N'DDragonKnife_Redd [melee] AniType=2 (melee)'),
    (61, N'jeongong.assault', N'AK47_KNIFE [assault] owner decision: AK-47 + bayonet, not a combat knife (30 rounds, AKs47 ammo, AniType=0)'),
    (62, N'jeongong.melee', N'KNIFE_RAINBOW [melee] AniType=2 (melee)'),
    (63, N'jeongong.melee', N'PetitKnife(s)_Blue [melee] AniType=2 (melee)'),
    (64, N'jeongong.special', N'SA_MG43C [special] AniType=0 (rifle family) + name, skin of base weapon ''mg43'' (catalog)'),
    (65, N'jeongong.special', N'SA_MG43v2 [special] AniType=0 (rifle family) + name, skin of base weapon ''mg43'' (catalog)'),
    (66, N'jeongong.thrown', N'D_Dragon_Grenade [thrown] AniType=3 (throw)'),
    (68, N'jeongong.thrown', N'S_Grenade_old [thrown] AniType=3 (throw)'),
    (69, N'jeongong.assault', N'SA_G36C [assault] AniType=0 (rifle family) + name, skin of base weapon ''g36'' (class)'),
    (70, N'jeongong.secondary', N'SA_Anaconda_old [secondary] AniType=1 (pistol)'),
    (71, N'jeongong.special', N'SA_SG870v2 [special] AniType=5 (shotgun)'),
    (72, N'jeongong.special', N'SA_Spasv2 [special] AniType=5 (shotgun)'),
    (74, N'jeongong.assault', N'SA_K2C [assault] AniType=0 (rifle family) + name, skin of base weapon ''k2'' (class)')
  ) AS v (weapon_id, item_code, note)
  JOIN dbo.ach_item i ON i.code = v.item_code;
DECLARE @inserted INT = @@ROWCOUNT;
IF @inserted <> 71
    RAISERROR(N'ach_weapon_model: %d rows inserted, 71 expected - an item code in this map is missing from ach_item', 16, 1, @inserted);
GO

-- NOT in the table on purpose (the rule could not settle them):
--   id 20  SA_FlashBang         AniType=3  AniType=3 (throw) but the ach catalog note on jeongong.thrown says flash and smoke are not counted
--   id 21  TimeBomb             AniType=6  AniType=6 (place), IsAmmo=1: the planted C4, not a kill weapon
--   id 67  SA_SmokeGrenade      AniType=3  AniType=3 (throw) but the ach catalog note on jeongong.thrown says flash and smoke are not counted
--   id 73  TimeBomb_Kit         AniType=6  AniType=6 (place), IsAmmo=1: the planted C4, not a kill weapon

-- 254 and 255 are never mapped: the client writes them for choke and crush
-- (WMGR_INVALID_ID-1 and WMGR_INVALID_ID), not for a weapon.

SELECT i.code, COUNT(*) AS weapons FROM dbo.ach_weapon_model w JOIN dbo.ach_item i ON i.id = w.item_id GROUP BY i.code ORDER BY i.code;
GO
