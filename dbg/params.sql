-- The procedures the login path calls, exactly as SQL Server declares them:
-- ordinal, name, type, size, direction. This is the side the server's
-- IQUERY::IBUILDER()->Build(...) order has to match, so it is printed next to
-- the DBPARAM lines the server writes after each call.
SET NOCOUNT ON;

SELECT  'SP_GS_GM_RESULT_R' AS sp, p.parameter_id AS ord, p.name,
        TYPE_NAME(p.user_type_id) AS type_name, p.max_length, p.is_output
FROM    sys.parameters p
WHERE   p.object_id = OBJECT_ID(N'dbo.SP_GS_GM_RESULT_R')
UNION ALL
SELECT  'SP_GS_MB_LOGIN', p.parameter_id, p.name,
        TYPE_NAME(p.user_type_id), p.max_length, p.is_output
FROM    sys.parameters p
WHERE   p.object_id = OBJECT_ID(N'dbo.SP_GS_MB_LOGIN')
ORDER BY sp, ord;
