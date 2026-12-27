#!/bin/bash
# Prepares this server for https, private video and backups.
#
#   ./setup.sh --domain akilil.app --meet meet.akilil.app \
#              --ip 203.0.113.10 [--email ops@akilil.app] [--admin you@akilil.app]
#
# Writes deploy/.env and jitsi/.env. On a server that already runs, it keeps
# APP_KEY, the database passwords and every other value you have set, and
# saves the old files as .env.bak-<date>. It does not start or stop anything.
set -euo pipefail
cd "$(dirname "$0")"
umask 077

APP=""; MEET=""; IP=""; EMAIL=""; ADMIN=""
while [ $# -gt 0 ]; do
  case "$1" in
    --domain) APP=$2; shift 2 ;;
    --meet)   MEET=$2; shift 2 ;;
    --ip)     IP=$2; shift 2 ;;
    --email)  EMAIL=$2; shift 2 ;;
    --admin)  ADMIN=$2; shift 2 ;;
    *) echo "Unknown option: $1"; sed -n 2,12p "$0"; exit 2 ;;
  esac
done
if [ -z "$APP" ] || [ -z "$MEET" ] || [ -z "$IP" ]; then
  sed -n 2,12p "$0"; exit 2
fi
for d in "$APP" "$MEET"; do
  [[ "$d" =~ ^[a-z0-9.-]+\.[a-z]{2,}$ ]] || { echo "\"$d\" is not a domain name (no https://, no IP address)."; exit 2; }
done
[ "$APP" != "$MEET" ] || { echo "Video needs its own name, for example meet.$APP"; exit 2; }
command -v openssl >/dev/null || { echo "Install openssl first."; exit 1; }

ENV=.env
JENV=../jitsi/.env
stamp=$(date -u +%Y%m%d%H%M%S)
fresh=0
if [ -f "$ENV" ]; then cp -p "$ENV" ".env.bak-$stamp"; else cp .env.example "$ENV"; fresh=1; fi
if [ -f "$JENV" ]; then cp -p "$JENV" "$JENV.bak-$stamp"; else cp ../jitsi/env.production.example "$JENV"; fi
# Files edited on Windows can carry a marker and line ends that break them.
sed -i -e '1s/^\xEF\xBB\xBF//' -e 's/\r$//' "$ENV" "$JENV"

get() { { grep -E "^$2=" "$1" || true; } | tail -n1 | cut -d= -f2-; }
put() { # file key value: replace the line, or add it
  local tmp; tmp=$(mktemp)
  K="$2" V="$3" awk 'BEGIN{k=ENVIRON["K"];v=ENVIRON["V"]} index($0,k"=")==1{if(!d)print k"="v;d=1;next}{print} END{if(!d)print k"="v}' "$1" > "$tmp"
  cat "$tmp" > "$1"; rm -f "$tmp"
}
fill() { [ -n "$(get "$1" "$2")" ] || put "$1" "$2" "$3"; }   # only when empty
secret() { openssl rand -hex "${1:-32}"; }

# New settings from the template that an older .env does not have yet.
while IFS= read -r line; do
  key=${line%%=*}
  grep -qE "^$key=" "$ENV" || echo "$line" >> "$ENV"
done < <(grep -E '^[A-Z_]+=' .env.example)

# --- App -----------------------------------------------------------------
if [ $fresh = 0 ]; then
  for k in APP_KEY DB_PASSWORD DB_ROOT_PASSWORD; do
    [ -n "$(get $ENV $k)" ] || { echo "$k is empty in the existing .env. Put the value this server already uses there first; a new one would lock you out of the data."; exit 1; }
  done
fi
fill $ENV APP_KEY "base64:$(openssl rand -base64 32)"
fill $ENV DB_PASSWORD "$(secret 24)"
fill $ENV DB_ROOT_PASSWORD "$(secret 24)"
put $ENV APP_DOMAIN "$APP"
put $ENV MEET_DOMAIN "$MEET"
put $ENV PUBLIC_IP "$IP"
put $ENV APP_ENV production
put $ENV APP_DEBUG false
put $ENV APP_URL "https://$APP"
put $ENV HTTP_BIND 127.0.0.1:8081
put $ENV SESSION_SECURE_COOKIE true
put $ENV ADMIN_REQUIRE_2FA true
profiles=$(get $ENV COMPOSE_PROFILES)
[[ ",$profiles," == *,https,* ]] || put $ENV COMPOSE_PROFILES "https${profiles:+,$profiles}"
domain=$(get $ENV SESSION_DOMAIN)
[ -z "$domain" ] || [ "$domain" = null ] || put $ENV SESSION_DOMAIN "$APP"
put $ENV SANCTUM_STATEFUL_DOMAINS "$APP"
fill $ENV MAIL_FROM_ADDRESS "hello@$APP"
fill $ENV BACKUP_PASSPHRASE "$(secret 24)"

# --- Video: both files must hold the same secret -------------------------
jwt=$(get $ENV JITSI_JWT_SECRET)
[ ${#jwt} -ge 32 ] || jwt=$(get $JENV JWT_APP_SECRET)
[ ${#jwt} -ge 32 ] || jwt=$(secret 32)
fill $ENV TURN_SECRET "$(secret 32)"
fill $ENV JITSI_WEBHOOK_SECRET "$(secret 24)"
put $ENV JITSI_DOMAIN "$MEET"
put $ENV JITSI_BASE_URL "https://$MEET"
put $ENV JITSI_USE_JWT true
put $ENV JITSI_JWT_APP_ID akilil
put $ENV JITSI_JWT_AUDIENCE jitsi
put $ENV JITSI_JWT_SUBJECT '*'
put $ENV JITSI_JWT_SECRET "$jwt"
put $ENV JITSI_ALLOWED_IFRAME_ORIGINS "https://$APP"

while IFS= read -r line; do   # the security settings always win
  key=${line%%=*}; value=${line#*=}
  case "$key" in
    CONFIG|TZ|RESTART_POLICY|JVB_COLIBRI_PORT) fill $JENV "$key" "$value" ;;
    *) [ -z "$value" ] || put $JENV "$key" "$value" ;;
  esac
done < <(grep -E '^[A-Z_]+=' ../jitsi/env.production.example)
put $JENV PUBLIC_URL "https://$MEET"
put $JENV JVB_ADVERTISE_IPS "$IP"
put $JENV JWT_APP_SECRET "$jwt"
put $JENV TURN_CREDENTIALS "$(get $ENV TURN_SECRET)"
put $JENV TURN_HOST "$MEET"
put $JENV TURNS_HOST "$MEET"
put $JENV CORS_HEADER_ACCESS_CONTROL_ALLOW_ORIGIN "https://$APP"
put $JENV X_FRAME_OPTIONS ""
for k in JICOFO_AUTH_PASSWORD JVB_AUTH_PASSWORD JIGASI_XMPP_PASSWORD JIGASI_TRANSCRIBER_PASSWORD JIBRI_RECORDER_PASSWORD JIBRI_XMPP_PASSWORD; do
  fill $JENV $k "$(secret 16)"
done

# --- First admin ---------------------------------------------------------
shown=""
if [ -n "$ADMIN" ]; then
  put $ENV BOOTSTRAP_ADMIN_EMAIL "$ADMIN"
  if [ -z "$(get $ENV BOOTSTRAP_ADMIN_PASSWORD)" ]; then
    shown=$(secret 10)
    put $ENV BOOTSTRAP_ADMIN_PASSWORD "$shown"
  fi
fi
mkdir -p secrets backups
chmod 600 $ENV $JENV

echo "Settings written to deploy/.env and jitsi/.env."
for d in "$APP" "$MEET"; do
  found=$(getent ahostsv4 "$d" 2>/dev/null | awk '{print $1; exit}' || true)
  if [ "$found" != "$IP" ]; then
    echo "  ! $d points to ${found:-nothing} and must point to $IP before you start, or there is no certificate."
  fi
done
echo
echo "Open these ports to the internet: 80/tcp, 443/tcp+udp, 10000/udp (video),"
echo "3478/tcp+udp, 5349/tcp and 49160-49400/udp (video relay)."
[ -n "$(get $ENV MAIL_HOST)" ] || echo "Still empty in deploy/.env: MAIL_HOST, MAIL_USERNAME, MAIL_PASSWORD."
[ -f secrets/firebase.json ] || echo "Still missing: deploy/secrets/firebase.json (phone notifications)."
if [ -n "$shown" ]; then
  echo
  echo "First admin:  $ADMIN"
  echo "Password:     $shown   (used only if there is no admin yet; change it after signing in)"
fi
echo
echo "Write down BACKUP_PASSPHRASE from deploy/.env and keep it somewhere else."
echo "Next: docs/DEPLOY.md, step 4."
