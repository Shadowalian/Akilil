# Akilil production readiness

Status: **not ready for public launch yet.** The apps and API are feature-complete for a closed beta. The blockers below must be cleared before real users and real money.

## Fixed in this audit
- **Payments fail closed.** In production without payment keys (and without `PAYMENTS_MODE=test`) the API returns 503 "Payments are not set up yet". It no longer falls back to the fake gateway. The fake confirm endpoint is a 404 outside local and testing.
- **Demo mode** can no longer be switched on in production.
- **Login throttling:** 5 attempts a minute per email and IP, on top of a 60 a minute IP ceiling.
- **API tokens expire** after `SANCTUM_TOKEN_LIFETIME_MINUTES` (default 30 days). Expired tokens are pruned daily.
- **HTTPS:** HTTPS is forced for generated URLs in production. Proxy headers are trusted (`TRUSTED_PROXIES`).
- **Dependencies:** upgraded to Laravel 12. `composer audit` now reports 0 advisories, down from about 40, including a critical token-auth bypass.
- **Journal and mood saves:** these never worked before (field-name mismatch). They are fixed and covered by contract tests.
- **Admin panel rebuilt for operations** (see `docs/ADMIN_GUIDE.md`):
  - Roles: admin, support and moderator.
  - Sign-in requires an authenticator code.
  - Real refunds, cancellations and payouts.
  - Account suspension.
  - Verification document review.
  - Group, recipe and review moderation.
  - Runtime settings for fees, age limits, sign-ups and the in-app notice.
  - Broadcast messages.
  - An audit log with secrets redacted.
- **Deploys are safe to repeat:**
  - `db:seed` no longer creates demo people or strips staff roles.
  - The first admin comes only from `BOOTSTRAP_ADMIN_*`.
  - A `scheduler` service runs the scheduled jobs.
- Backend: 233 tests pass. Flutter: core, client and Pro test suites pass.

## Blockers before launch
1. **Payment gateway.** Chapa (API v2) is wired for payments in and withdrawals out. With `PAYMENTS_MODE=test` everything is simulated and succeeds. Wallets are credited only after the server has verified the payment.
   - Professionals withdraw from Earnings to their own bank or mobile wallet, without staff approval. The account number is stored encrypted and changing it needs their password.
   - The live API has not been exercised with a real key yet. Before going live, set a `CHAPA_TEST_` key and `CHAPA_TEST_PAGES=true` and try a payment, a refund and a withdrawal against Chapa.
   - To go live: register `https://<host>/api/webhooks/chapa` in the Chapa dashboard (Chapa Signature), set `CHAPA_SECRET_KEY` (`CHAPA_LIVE_…`) and `CHAPA_WEBHOOK_SECRET`, run `php artisan akilil:clear-test-money`, then set `PAYMENTS_MODE=live`. Payments refuse to start while test money is left.
   - Withdrawals are paid from the Chapa balance, so keep enough in it.
2. **First admin.** Ready. `deploy/setup.sh` creates the settings and turns on required two-step sign-in. Password change is under the profile menu.
3. **TLS and domain.** Written (Caddy, automatic certificates), not yet run on a server. Needs a domain. Steps: `docs/DEPLOY.md`.
4. **Production `.env`.** `setup.sh` writes it. You add the SMTP account. `php artisan akilil:check` lists anything unsafe.
5. **Push notifications.** The server side is done and tested. **Still open:** the apps do not register phones yet; that needs a Firebase project (and an APNs key for iPhone).
6. **Jitsi.** Configuration fixed and one-to-one and three-person group calls tested in a browser. Needs its own https name on the server. Still to check there: live, the TURN relay, and real phones.
7. **Mobile release.**
   - Android: signing, https-only traffic and camera/microphone requests are in place. You create the key.
   - iPhone: needs a Mac and an Apple developer account.
   - **Still open:** the stores require account deletion inside the app, and the privacy page already promises it. It does not exist yet.
   - The app IDs (`app.akilil.user` and `app.akilil.pro`) are permanent once published.
8. **Human review:**
   - A native speaker reviews the Amharic.
   - A clinician reviews the crisis flows and safety plan.
   - Legal review of the privacy policy and terms, and of data handling for minors' accounts.
9. **Backups.** Written (nightly, encrypted, weekly trial restore), not yet run. Make one and restore it on the server before launch.
