const path = require('path');
const crypto = require('crypto');
const express = require('express');
const rateLimit = require('express-rate-limit');
const { query, sql } = require('./db');
const hash = require('./hash');
const mail = require('./mail');

const app = express();
app.set('trust proxy', 1);
app.use(express.json({ limit: '8kb' }));
app.use(express.static(path.join(__dirname, 'public')));

const PORT = Number(process.env.PORT || 8080);
const BASE_URL = process.env.BASE_URL || ('http://localhost:' + PORT);
const TOKEN_HOURS = 24;

// The same answer for "the account exists" and "it does not", on purpose.
const SAME_ANSWER = 'If that address can be registered, a message with the activation link is on its way.';

const registerLimiter = rateLimit({ windowMs: 15 * 60 * 1000, max: 5, standardHeaders: true, legacyHeaders: false });
const loginLimiter = rateLimit({ windowMs: 15 * 60 * 1000, max: 10, standardHeaders: true, legacyHeaders: false });

function normalizeAccount(raw) {
  const s = String(raw || '').trim();
  if (/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(s)) {
    return { account: s.toLowerCase(), type: 1, email: s.toLowerCase(), phone: null };
  }
  const digits = s.replace(/[^\d+]/g, '').replace(/^\+/, '');
  if (/^\d{8,15}$/.test(digits)) {
    return { account: digits, type: 2, email: null, phone: digits };
  }
  return null;
}

function badPassword(pw) {
  if (typeof pw !== 'string' || pw.length < 8 || pw.length > 128) return true;
  return false;
}

app.post('/api/register', registerLimiter, async (req, res) => {
  const acc = normalizeAccount(req.body && req.body.account);
  const pw = req.body && req.body.password;
  if (!acc || badPassword(pw)) {
    return res.status(400).json({ ok: false, message: 'Enter a valid email or phone number and a password of at least 8 characters.' });
  }

  const made = hash.make(pw);
  const token = crypto.randomBytes(32).toString('hex');
  const expires = new Date(Date.now() + TOKEN_HOURS * 3600 * 1000);

  try {
    const existing = await query('SELECT id, email_verified FROM dbo.SA_USERS WHERE account = @a', { a: { type: sql.NVarChar(120), value: acc.account } });
    if (existing.recordset.length === 0) {
      await query(
        `INSERT INTO dbo.SA_USERS (account, account_type, email, phone, pw_algo, pw_iter, pw_salt, pw_hash, email_verified, verify_token, verify_expires)
         VALUES (@a, @t, @e, @p, @algo, @iter, @salt, @hash, 0, @tok, @exp)`,
        {
          a: { type: sql.NVarChar(120), value: acc.account },
          t: { type: sql.TinyInt, value: acc.type },
          e: { type: sql.NVarChar(120), value: acc.email },
          p: { type: sql.VarChar(20), value: acc.phone },
          algo: { type: sql.VarChar(24), value: made.algo },
          iter: { type: sql.Int, value: made.iter },
          salt: { type: sql.VarBinary(16), value: made.salt },
          hash: { type: sql.VarBinary(32), value: made.hash },
          tok: { type: sql.Char(64), value: token },
          exp: { type: sql.DateTime, value: expires }
        }
      );
      if (acc.email) await mail.sendVerify(acc.email, BASE_URL + '/verify?token=' + token);
    } else if (existing.recordset[0].email_verified === false && acc.email) {
      await query('UPDATE dbo.SA_USERS SET verify_token = @tok, verify_expires = @exp WHERE account = @a',
        { tok: { type: sql.Char(64), value: token }, exp: { type: sql.DateTime, value: expires }, a: { type: sql.NVarChar(120), value: acc.account } });
      await mail.sendVerify(acc.email, BASE_URL + '/verify?token=' + token);
    }
  } catch (e) {
    console.error('[register] ' + e.message);
  }
  res.json({ ok: true, message: SAME_ANSWER });
});

app.post('/api/resend', registerLimiter, async (req, res) => {
  const acc = normalizeAccount(req.body && req.body.account);
  if (!acc) return res.status(400).json({ ok: false, message: 'Enter a valid email or phone number.' });
  const token = crypto.randomBytes(32).toString('hex');
  const expires = new Date(Date.now() + TOKEN_HOURS * 3600 * 1000);
  try {
    const r = await query(
      'UPDATE dbo.SA_USERS SET verify_token = @tok, verify_expires = @exp WHERE account = @a AND email_verified = 0',
      { tok: { type: sql.Char(64), value: token }, exp: { type: sql.DateTime, value: expires }, a: { type: sql.NVarChar(120), value: acc.account } }
    );
    if (r.rowsAffected[0] > 0 && acc.email) await mail.sendVerify(acc.email, BASE_URL + '/verify?token=' + token);
  } catch (e) {
    console.error('[resend] ' + e.message);
  }
  res.json({ ok: true, message: SAME_ANSWER });
});

app.get('/verify', async (req, res) => {
  const token = String(req.query.token || '');
  if (!/^[0-9a-f]{64}$/.test(token)) return res.redirect('/result?ok=0');
  try {
    const r = await query(
      'UPDATE dbo.SA_USERS SET email_verified = 1, verify_token = NULL, verify_expires = NULL WHERE verify_token = @tok AND verify_expires > GETDATE()',
      { tok: { type: sql.Char(64), value: token } }
    );
    res.redirect('/result?ok=' + (r.rowsAffected[0] > 0 ? '1' : '0'));
  } catch (e) {
    console.error('[verify] ' + e.message);
    res.redirect('/result?ok=0');
  }
});

// Same rule as the game server: the password is checked against the same bytes,
// and an unverified account is refused.
app.post('/api/login', loginLimiter, async (req, res) => {
  const acc = normalizeAccount(req.body && req.body.account);
  const pw = req.body && req.body.password;
  const fail = { ok: false, message: 'Wrong account or password.' };
  if (!acc || badPassword(pw)) return res.status(400).json(fail);
  try {
    const r = await query('SELECT pw_salt, pw_hash, pw_iter, email_verified, banned FROM dbo.SA_USERS WHERE account = @a',
      { a: { type: sql.NVarChar(120), value: acc.account } });
    if (r.recordset.length === 0) {
      hash.make(pw);
      return res.status(401).json(fail);
    }
    const row = r.recordset[0];
    const ok = hash.verify(pw, row.pw_salt, row.pw_hash, row.pw_iter);
    if (!ok || row.banned) return res.status(401).json(fail);
    if (!row.email_verified) return res.status(403).json({ ok: false, message: 'Activate the account from the email first.' });
    await query('UPDATE dbo.SA_USERS SET last_login = GETDATE() WHERE account = @a', { a: { type: sql.NVarChar(120), value: acc.account } });
    res.json({ ok: true });
  } catch (e) {
    console.error('[login] ' + e.message);
    res.status(500).json(fail);
  }
});

app.listen(PORT, () => console.log('register site on ' + BASE_URL));
