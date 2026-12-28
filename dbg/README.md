# dbg - what the OLEDB response actually holds

A diagnostic build for the "every output parameter comes back 0" report. It does
not change behaviour: it prints the parameter collection the provider hands back
after each stored-procedure call, so a zero the database returned can be told
apart from a zero the OLEDB layer left behind.

- `db-params.patch` adds `DbgDumpParameters()` to
  `Jolyo/NJean/Session/SessionManager.cpp` and calls it either side of
  `Command::Execute` in the DB thread. Each line is
  `DBPARAM <msg> <pre|post> <ordinal> <name> dir=<attributes> type=<DataTypeEnum> size=<n> vt=<variant type> value=<value>`
  and goes to the server's own `Event.txt`.
- `params.sql` prints the same procedures as SQL Server declares them
  (`sys.parameters`: ordinal, name, type, size, `is_output`).
- `server-run-dbparams.ps1` is `sap/server-run-revo1.ps1` plus this patch, plus a
  `sqlcmd` dump of `sys.parameters`, plus a seed of `GM_RESULT.user_exp = 500`
  and `user_money = 1234567` (still level 1) before the server starts, so the
  106 has real numbers to carry.

Run it through the existing harness, which installs SQL Express, applies
`sql/` and `sql/migrations/`, registers the test account and drives the packet
client:

    gh workflow run harness1.yml --ref fix/oledb-outputs \
      -f build_script=dbg/server-run-dbparams.ps1 -f install_sql=yes

The DBPARAM lines are in the run's `harness1-out` artifact, in `run/Event.txt`.

## What it showed (run 52125198482)

The output parameters are fine, all of them:

    DBPARAM 200 post  1  @o_level_no      dir=0 type=3   size=4  vt=3  value=i4(1)
    DBPARAM 200 post  2  @o_level_name    dir=0 type=200 size=20 vt=8  value=bstr(훈련병)
    DBPARAM 200 post  3  @o_user_exp      dir=0 type=20  size=8  vt=14 value=dec(scale=0,sign=0,hi=0,lo=500) intval=500
    DBPARAM 200 post  4  @o_user_money    dir=0 type=20  size=8  vt=14 value=dec(scale=0,sign=0,hi=0,lo=1234567) intval=1234567
    DBPARAM 200 post  5  @o_kill_cnt      dir=0 type=3   size=4  vt=3  value=i4(0)
    ...
    DBPARAM 200 post 15  @o_sp_rtn        dir=0 type=3   size=4  vt=3  value=i4(0)

Sixteen parameters, ordinals 0-15 in exactly the order `002` declares them and
`Logining.cpp` builds them, types and sizes matching the declaration, every
output holding what the procedure set (the pre-call lines hold the -99 seeds).
The provider tags the two bigint outputs `VT_DECIMAL`; `Value.intVal` still
reads their value exactly, checked with 0, 500, 50000 and 1234567. So there is
no ordinal problem and no output-flag problem, and nothing in the OLEDB layer
needed changing.

The zeros in the 106 were the database's: `GM_RESULT` holds zeros for a freshly
registered account, and `sql/09_accounts_schema.sql` writes `level_no = 0`.
Migration `004_result_level.sql` resolves the level from `GM_LEVEL` and the 106
carries grade 1; with a seeded row it carries exp 500 and money 1234567.
