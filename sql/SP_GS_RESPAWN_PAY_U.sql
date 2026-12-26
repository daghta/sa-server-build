/* ============================================================================
   Occupation mode - paid instant respawn.

   One call = one respawn attempt. Charges the shop wallet
   (GM_RESULT.user_money, bigint) atomically and leaves a row in the mod's own
   log table.

   SP_GS_GM_RESULT_U adds the match money as a delta clamped at zero
   (user_money = CASE SIGN(...) WHEN -1 THEN 0 ELSE user_money + @i ... END),
   so a charge made mid-match survives the end-of-match update.

   Called from GameServer with IQUERY::IBUILDER(), the same way
   SP_GS_GM_RESULT_U is called in Player/Provider.cpp:337.

   Result codes:
      0   charged, respawn allowed
     -1   not enough money
     -2   user row not found
    -99   database failure

   Note: SP_SC_GM_MONEY_LOG_C is NOT used here. It writes a snapshot of every
   player, not a movement, so it cannot record a single charge.
   ============================================================================ */

IF NOT EXISTS ( SELECT 1 FROM sysobjects WHERE id = OBJECT_ID( N'dbo.GM_RESPAWN_LOG' ) AND type = 'U' )
BEGIN
    CREATE TABLE dbo.GM_RESPAWN_LOG
    (
        idx             BIGINT IDENTITY( 1, 1 )    NOT NULL,
        user_no         VARCHAR(12)                 NOT NULL,
        cost            INT                         NOT NULL,
        money_old       BIGINT                      NOT NULL,
        money_new       BIGINT                      NOT NULL,
        room_no         INT                         NOT NULL,
        round_no        INT                         NOT NULL,
        reg_date        DATETIME                    NOT NULL DEFAULT GETDATE(),
        CONSTRAINT PK_GM_RESPAWN_LOG PRIMARY KEY CLUSTERED ( idx )
    );
END
GO

CREATE PROCEDURE [dbo].[SP_GS_RESPAWN_PAY_U]
    @i_user_no      VARCHAR(12),
    @i_cost         INT,
    @i_room_no      INT         = 0,
    @i_round        INT         = 0,
    @o_result       INT         = -99 OUTPUT,
    @o_user_money   BIGINT      = 0   OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @nRows      INT     = 0;
    DECLARE @nBefore    BIGINT  = 0;
    DECLARE @nAfter     BIGINT  = 0;

    SET @o_result       = -99;
    SET @o_user_money   = 0;

    IF @i_user_no IS NULL OR LEN( @i_user_no ) = 0 OR @i_cost IS NULL OR @i_cost < 0
    BEGIN
        SET @o_result = -2;
        RETURN -2;
    END

    BEGIN TRANSACTION;

    BEGIN TRY
        /* The charge itself. The WHERE clause is what makes it atomic: no
           read-then-write, so two calls can never both spend the last coin. */
        UPDATE GM_RESULT
           SET user_money = user_money - @i_cost
         WHERE user_no     = @i_user_no
           AND user_money >= @i_cost;

        SET @nRows = @@ROWCOUNT;

        IF @nRows = 0
        BEGIN
            /* Either there is no such user, or the wallet is short. Tell the
               two apart so the client can say "not enough money". */
            SELECT @nBefore = user_money
              FROM GM_RESULT
             WHERE user_no = @i_user_no;

            IF @@ROWCOUNT = 0
            BEGIN
                ROLLBACK TRANSACTION;
                SET @o_result = -2;
                RETURN -2;
            END

            COMMIT TRANSACTION;
            SET @o_user_money = @nBefore;
            SET @o_result     = -1;
            RETURN -1;
        END

        SELECT @nAfter = user_money
          FROM GM_RESULT
         WHERE user_no = @i_user_no;

        SET @nBefore = @nAfter + @i_cost;

        INSERT INTO GM_RESPAWN_LOG
                    ( user_no, cost, money_old, money_new, room_no, round_no )
             VALUES ( @i_user_no, @i_cost, @nBefore, @nAfter, @i_room_no, @i_round );

        COMMIT TRANSACTION;

        SET @o_user_money = @nAfter;
        SET @o_result     = 0;
        RETURN 0;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        SET @o_result = -99;
        RETURN -99;
    END CATCH
END
GO
