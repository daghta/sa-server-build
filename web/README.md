# Registration site

Small Node service that creates game accounts and verifies their email. It writes
straight into the same SQL Server the game server reads, so there is nothing to sync.

## What it needs (all from the environment, never from this repo)

    DB_CONN     mssql connection string, e.g.
                Server=localhost;Database=SA;User Id=sa;Password=***;Encrypt=false
    PORT        default 8080
    BASE_URL    the public address, used to build the activation link
    SMTP_HOST   mail server; leave it empty and the activation link is printed to the console
    SMTP_PORT   default 1025
    SMTP_USER   optional
    SMTP_PASS   optional
    SMTP_FROM   optional

For a local test use MailHog (docker run -p 1025:1025 -p 8025:8025 mailhog/mailhog)
and set SMTP_HOST=localhost SMTP_PORT=1025. With no SMTP_HOST at all the link is
printed in the console, which is enough to click through.

## Setup

    npm install
    node server.js

Then apply `../db/001_users.sql` to the game database once.

## The password

    input = sha256(password)                       <- what the client sends
    hash  = pbkdf2-sha256(input, salt, 210000, 32)  <- what is stored

16 random bytes of salt per account, 32 bytes of output, 210000 iterations, and the
comparison is constant time. The game server derives exactly the same bytes with
Windows CNG (`BCryptDeriveKeyPBKDF2`), so a password set here works there unchanged.

**The transport is not encrypted.** The game protocol has no TLS, so the client sends
a digest of the password rather than the password itself. That digest is enough to
log in if it is captured, so it is a smaller secret, not a safe one. Do not reuse a
password from anywhere else.
