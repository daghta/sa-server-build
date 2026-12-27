-- 007: the equipped set, and the way back out of a slot.
--
-- 006 gave the item namespace its tables and its equip procedure, but the
-- server could never tell the client what was already equipped, and there was
-- no way to take an item out of a slot.
--
-- What this migration adds:
--
--   SP_GM_ITEM_EQUIP_R   the equipped set, one row per slot. SN_Equipment (713)
--                        is built from it. Without it the client draws every
--                        slot empty each time the inventory screen opens, so an
--                        equip made in an earlier session - or in this one,
--                        before the screen was closed - is invisible.
--   SP_GM_ITEM_EQUIP_D   take the item out of a slot.
--
-- Additive and safe to re-run: CREATE OR ALTER.

-------------------------------------------------------- SP_GM_ITEM_EQUIP_R
-- The table is one row per equipped slot:
--
--   slot|itemIndex CR      ... one row per slot, CR after each
--
-- item_index, not item_cd: the client equips and draws by the item index it
-- knows from the catalogue (class1|class2|itemIndex), and SN_Equipment carries
-- those indexes. GM_EQUIP stores item_cd, so the join is here and not on the
-- wire.
--
-- @o_sp_rtn  0 ok, -3 db error.
CREATE OR ALTER PROCEDURE dbo.SP_GM_ITEM_EQUIP_R
    @i_user_no      VARCHAR(20),
    @o_equip_table  VARCHAR(MAX) OUTPUT,
    @o_sp_rtn       INT          OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn = 0;
    SET @o_equip_table = '';

    BEGIN TRY
        SELECT @o_equip_table = @o_equip_table
                              + CAST(e.slot_no AS VARCHAR(4)) + '|'
                              + CAST(i.item_index AS VARCHAR(8)) + CHAR(13)
          FROM dbo.GM_EQUIP e
          JOIN dbo.GM_ITEM  i ON i.item_cd = e.item_cd
         WHERE e.user_no = @i_user_no
         ORDER BY e.slot_no;
    END TRY
    BEGIN CATCH
        SET @o_sp_rtn = -3;
        SET @o_equip_table = '';
    END CATCH
END
GO

-------------------------------------------------------- SP_GM_ITEM_EQUIP_D
-- @o_sp_rtn  0 ok, -1 nothing was equipped in that slot, -3 db error.
CREATE OR ALTER PROCEDURE dbo.SP_GM_ITEM_EQUIP_D
    @i_user_no    VARCHAR(20),
    @i_slot_no    INT,
    @o_sp_rtn     INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_sp_rtn = 0;

    BEGIN TRY
        DELETE FROM dbo.GM_EQUIP
         WHERE user_no = @i_user_no AND slot_no = @i_slot_no;

        IF @@ROWCOUNT = 0
            SET @o_sp_rtn = -1;
    END TRY
    BEGIN CATCH
        SET @o_sp_rtn = -3;
    END CATCH
END
GO
