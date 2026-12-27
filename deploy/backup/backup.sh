#!/bin/bash
# Encrypted backups of the database, uploaded files and .env.
#   backup.sh run      make one now
#   backup.sh verify   restore the newest one into a scratch database, check it
#   backup.sh loop     run nightly, verify weekly (how the service starts it)
set -euo pipefail

: "${DB_ROOT_PASSWORD:?}"
export BACKUP_PASSPHRASE="${BACKUP_PASSPHRASE:-}"
export MYSQL_PWD="$DB_ROOT_PASSWORD"
DB=akilil
SCRATCH=akilil_restore_test
SQL=(mysql -hmysql -uroot --batch --skip-column-names)
OUT=/backups

log() { echo "$(date -u +%FT%TZ) $*"; }

need_passphrase() {
  if [ "${#BACKUP_PASSPHRASE}" -lt 20 ]; then
    log "BACKUP_PASSPHRASE is missing or shorter than 20 characters. No backup was made."
    return 1
  fi
}

# The body is a subshell so its clean-up always runs.
run() (
  need_passphrase || exit 1
  name="akilil-$(date -u +%Y%m%d-%H%M%S)"
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT

  mysqldump -hmysql -uroot --single-transaction --quick --routines --triggers \
    --no-tablespaces --set-gtid-purged=OFF "$DB" > "$work/database.sql" || exit 1
  tail -n1 "$work/database.sql" | grep -q "Dump completed" || { log "The dump is cut short."; exit 1; }
  cp /backup/env "$work/env" || exit 1   # holds APP_KEY: without it journals cannot be read

  # tar answers 1 when somebody uploads during the backup; that is fine.
  { tar -cf - -C "$work" database.sql env -C / --exclude=uploads/last-backup uploads || [ $? -eq 1 ]; } \
    | gzip -6 | openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt -pass env:BACKUP_PASSPHRASE \
    > "$OUT/$name.partial" || exit 1
  mv "$OUT/$name.partial" "$OUT/$name.tar.gz.enc"
  (cd "$OUT" && sha256sum "$name.tar.gz.enc" > "$name.tar.gz.enc.sha256")
  chmod 600 "$OUT/$name".*

  find "$OUT" -maxdepth 1 -name 'akilil-*' -mtime "+${BACKUP_KEEP_DAYS:-14}" -delete
  date -u +%s > /uploads/last-backup && chmod 644 /uploads/last-backup   # read by `php artisan akilil:check`
  log "Backup made: $name.tar.gz.enc ($(du -h "$OUT/$name.tar.gz.enc" | cut -f1))"
)

open_backup() { openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -pass env:BACKUP_PASSPHRASE -in "$1" | gunzip; }

verify() (
  need_passphrase || exit 1
  file=$(ls -1 "$OUT"/akilil-*.tar.gz.enc 2>/dev/null | tail -n1)
  [ -n "$file" ] || { log "There is no backup to check."; exit 1; }
  (cd "$OUT" && sha256sum -c --quiet "$(basename "$file").sha256") || exit 1
  work=$(mktemp -d)
  trap 'rm -rf "$work"; "${SQL[@]}" -e "DROP DATABASE IF EXISTS $SCRATCH" || true' EXIT

  open_backup "$file" | tar -xf - -C "$work" database.sql env || exit 1
  grep -q '^APP_KEY=base64:' "$work/env" || { log "APP_KEY is missing from the backup."; exit 1; }
  "${SQL[@]}" -e "DROP DATABASE IF EXISTS $SCRATCH; CREATE DATABASE $SCRATCH" || exit 1
  "${SQL[@]}" "$SCRATCH" < "$work/database.sql" || exit 1

  tables=$("${SQL[@]}" -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$SCRATCH'")
  live=$("${SQL[@]}" -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$DB'")
  if [ "$tables" -lt 10 ] || [ "$tables" -ne "$live" ]; then
    log "RESTORE TEST FAILED: $tables tables restored, $live live."
    exit 1
  fi
  log "Restore test passed: $(basename "$file"), $tables tables, $("${SQL[@]}" -e "SELECT COUNT(*) FROM $SCRATCH.users") accounts."
)

loop() {
  # One straight away if there is none from the last day.
  if [ -z "$(find "$OUT" -maxdepth 1 -name '*.enc' -mmin -1440 | head -n1)" ]; then
    run && verify || log "FAILED. Trying again at the next run."
  fi
  while true; do
    local now next
    now=$(date -u +%s)
    next=$(date -u -d "today ${BACKUP_HOUR_UTC:-0}:15" +%s)
    [ "$next" -gt "$now" ] || next=$((next + 86400))
    sleep $((next - now)) &
    wait $!
    if run; then
      [ "$(date -u +%u)" != 7 ] || verify || log "RESTORE TEST FAILED."
    else
      log "BACKUP FAILED. Trying again tomorrow. See the lines above."
    fi
  done
}

trap 'exit 0' TERM INT
case "${1:-}" in
  run|verify|loop) "$1" ;;
  *) echo "Usage: backup.sh run|verify|loop"; exit 2 ;;
esac
