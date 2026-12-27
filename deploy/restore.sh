#!/bin/bash
# Puts a backup back: ./restore.sh backups/akilil-20270101-000000.tar.gz.enc
# REPLACES the current database and uploaded files. Makes a backup first.
set -euo pipefail
cd "$(dirname "$0")"

file=${1:?Usage: ./restore.sh backups/akilil-....tar.gz.enc}
[ -f "$file" ] || { echo "No such file: $file"; exit 1; }
read_env() { grep -E "^$1=" .env | tail -n1 | cut -d= -f2- | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/"; }
BACKUP_PASSPHRASE=${BACKUP_PASSPHRASE:-$(read_env BACKUP_PASSPHRASE)}
export BACKUP_PASSPHRASE
root_mysql() { docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot "$@"' sh "$@"; }

umask 077
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
echo "Opening the backup..."
openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -pass env:BACKUP_PASSPHRASE -in "$file" | gunzip | tar -xf - -C "$work"
tail -n1 "$work/database.sql" | grep -q "Dump completed" || { echo "This backup is damaged."; exit 1; }

old_key=$(grep '^APP_KEY=' "$work/env")
if [ "$old_key" != "$(grep '^APP_KEY=' .env)" ]; then
  echo "APP_KEY in .env differs from the one in the backup."
  echo "Journals and messages can only be read with the old key. Copy this line into .env first:"
  echo "  $old_key"
  exit 1
fi

echo "This replaces the current database and uploads with $(basename "$file")."
read -r -p "Type RESTORE to go on: " answer
[ "$answer" = RESTORE ] || { echo "Nothing was changed."; exit 1; }

docker compose up -d --wait mysql
if root_mysql -e "SELECT 1 FROM akilil.users LIMIT 1" </dev/null >/dev/null 2>&1; then
  echo "Backing up the current state first..."
  docker compose run --rm --entrypoint /bin/bash backup /backup/backup.sh run
fi
docker compose stop app queue scheduler
root_mysql -e "DROP DATABASE IF EXISTS akilil; CREATE DATABASE akilil; GRANT ALL ON akilil.* TO 'akilil'@'%'" </dev/null
root_mysql akilil < "$work/database.sql"
cp -a "$work/uploads/." ../friend-backend/storage/app/
docker compose up -d
echo "Restored. Check it with: docker compose exec app php artisan akilil:check"
