// One pool, opened once. DB_CONN is a standard mssql connection string, e.g.
// Server=localhost;Database=SA;User Id=sa;Password=***;Encrypt=false
const sql = require('mssql');

let pool = null;

async function getPool() {
  if (pool) return pool;
  if (!process.env.DB_CONN) throw new Error('DB_CONN is not set');
  pool = await sql.connect(process.env.DB_CONN);
  return pool;
}

async function query(text, params) {
  const p = await getPool();
  const req = p.request();
  for (const k of Object.keys(params || {})) req.input(k, params[k]);
  return req.query(text);
}

module.exports = { getPool, query, sql };
