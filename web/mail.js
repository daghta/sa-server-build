// SMTP comes from the environment. With no SMTP_HOST the link is printed to the
// console instead, which is what you want with MailHog or a bare local test.
const nodemailer = require('nodemailer');

function transport() {
  if (!process.env.SMTP_HOST) return null;
  return nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port: Number(process.env.SMTP_PORT || 1025),
    secure: false,
    auth: process.env.SMTP_USER
      ? { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS }
      : undefined
  });
}

async function sendVerify(to, link) {
  const t = transport();
  const subject = 'Activate your Sudden Attack account';
  const text = 'Open this link within 24 hours to activate your account:\n\n' + link + '\n';
  if (!t) {
    console.log('[mail] SMTP_HOST is not set, the verification link is: ' + link);
    return;
  }
  await t.sendMail({ from: process.env.SMTP_FROM || 'no-reply@localhost', to, subject, text });
}

module.exports = { sendVerify };
