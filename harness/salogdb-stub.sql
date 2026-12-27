-- harness/salogdb-stub.sql
-- SP_GS_MB_LOGIN ends with EXEC SALOGDB.dbo.SP_GM_CONN_LOG_C(...). SALOGDB is a
-- separate database in the original deployment and it is not in sql/, so the
-- call throws "Database 'SALOGDB' does not exist", the login query comes back
-- as -99, and the server answers 101 with a failure and closes.
-- This creates the database and a stub that accepts the same ten parameters and
-- reports success, so the login can finish. It writes no log rows.
IF DB_ID(N'SALOGDB') IS NULL
    CREATE DATABASE SALOGDB;
GO

USE SALOGDB;
GO

CREATE OR ALTER PROCEDURE dbo.SP_GM_CONN_LOG_C
    @p_unused     INT           = NULL,
    @i_user_no    VARCHAR(20)   = NULL,
    @i_server_id  CHAR(4)       = NULL,
    @i_flag       VARCHAR(1)    = NULL,
    @i_login_flag INT           = NULL,
    @i_ip         VARCHAR(15)   = NULL,
    @i_at         DATETIME      = NULL,
    @i_comm       VARCHAR(600)  = NULL,
    @o_conn_no    CHAR(16)      = NULL OUTPUT,
    @o_sp_rtn     INT           = 0    OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @o_conn_no = 'CI0000000000001';
    SET @o_sp_rtn  = 0;
END
GO
