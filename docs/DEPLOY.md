# Putting Akilil on a server with https

You need a Linux server with Docker, a domain, and an email (SMTP) account.

1. **DNS.** Point `your-domain` and `meet.your-domain` at the server's IP address.
   No domain yet? Use the free names `13-140-131-249.sslip.io` and `meet.13-140-131-249.sslip.io`, and skip this step. The current test apps already look for the first one. Both names contain the IP address, so they only work while the server keeps 13.140.131.249.
2. **Ports.** Open 80/tcp, 443/tcp+udp, 10000/udp, 3478/tcp+udp, 5349/tcp and 49160-49400/udp.
3. **Settings.** Run the script, then put the SMTP values in `deploy/.env`.
   ```bash
   cd deploy
   bash setup.sh --domain your-domain --meet meet.your-domain --ip SERVER_IP \
              --email you@your-domain --admin you@your-domain
   ```
   It keeps the existing `APP_KEY` and database passwords. Save `APP_KEY` and `BACKUP_PASSPHRASE` somewhere else too.
4. **Video server.**
   ```bash
   cd ../jitsi && bash prepare-brand.sh && docker compose up -d
   ```
5. **App server.**
   ```bash
   cd ../deploy && docker compose up -d --build
   ```
   On a server that already runs, copy the database first. Old test apps that use the plain `http://` address stop working after this step.
6. **Check.** Fix every FAIL line.
   ```bash
   docker compose exec app php artisan akilil:check --mail=you@your-domain
   ```
7. **First admin.** Sign in at `/admin`, set up two-step sign-in, change the password under your profile, then delete `BOOTSTRAP_ADMIN_PASSWORD` from `.env`.

## Backups
The `backup` service makes an encrypted copy in `deploy/backups` every night and tries restoring one every Sunday.
- Now: `docker compose exec backup /bin/bash /backup/backup.sh run` (or `verify` to test a restore)
- Put one back: `bash restore.sh backups/akilil-….tar.gz.enc`
- Copies elsewhere: see `BACKUP_REMOTE` in `.env.example`.

## Android release
1. Make a key once and keep a copy; a lost key cannot be replaced:
   `keytool -genkey -v -keystore akilil.jks -keyalg RSA -keysize 2048 -validity 10000 -alias akilil`
2. In each app's `android/` folder, create `key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`.
3. Build: `flutter build appbundle --release --dart-define=FRIEND_API_BASE_URL=https://your-domain/api`

Plain http is blocked in release builds. To test against an http server, set `ORG_GRADLE_PROJECT_cleartext=true` before building.
