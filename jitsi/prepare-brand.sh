#!/bin/bash
# Puts the Akilil name, logo and colours where docker-compose.yml mounts them.
# index.html, lang-main.json and app.bundle.min.js come from the Jitsi image
# itself with "Jitsi Meet" replaced, so they always match its version.
# Files already there are kept. After changing the Jitsi version, rebuild them:
#   ./prepare-brand.sh --force && docker compose up -d --force-recreate web
set -euo pipefail
cd "$(dirname "$0")"

read_env() { [ -f .env ] && grep -E "^$1=" .env | tail -n1 | cut -d= -f2- | tr -d '\r' || true; }
CONFIG=$(read_env CONFIG); CONFIG=${CONFIG:-./.jitsi-meet-cfg}; CONFIG=${CONFIG/#\~/$HOME}
VERSION=$(read_env JITSI_IMAGE_VERSION); VERSION=${VERSION:-stable-11146-2}
REPO=$(read_env JITSI_IMAGE_REPO); REPO=${REPO:-ghcr.io/jitsi}
WEB="$CONFIG/web"
mkdir -p "$WEB/images" "$WEB/nginx-custom"

# A start without these files makes Docker create empty folders in their place.
for f in title.html plugin.head.html index.html lang-main.json akilil-meet.css app.bundle.min.js images/akilil-logo.svg; do
  if [ -d "$WEB/$f" ]; then rmdir "$WEB/$f"; fi
done

cp akilil-brand/{title.html,plugin.head.html,akilil-meet.css,custom-config.js,custom-interface_config.js} "$WEB/"
cp akilil-brand/images/akilil-logo.svg "$WEB/images/"

FORCE=${1:-}
if [ "$FORCE" != --force ] && [ -s "$WEB/index.html" ] && [ -s "$WEB/lang-main.json" ] && [ -s "$WEB/app.bundle.min.js" ]; then
  echo "Akilil branding is already in $WEB"
  exit 0
fi

from_image() { MSYS_NO_PATHCONV=1 docker run --rm --entrypoint cat "$REPO/web:$VERSION" "/usr/share/jitsi-meet/$1"; }
from_image lang/main.json | sed 's/Jitsi Meet/Akilil Meet/g' > "$WEB/lang-main.json"
from_image libs/app.bundle.min.js | sed 's/Jitsi Meet/Akilil Meet/g' > "$WEB/app.bundle.min.js"

# Browsers keep the scripts for a year: a new stamp makes them fetch again.
stamp="akilil$(cat "$WEB/app.bundle.min.js" "$WEB/akilil-meet.css" | sha256sum | cut -c1-8)"
from_image index.html | sed -E "s/\?v=[^\"' ]+/?v=$stamp/g" > "$WEB/index.html"
sed -i -E "s/\?v=akilil[0-9a-f]+/?v=$stamp/g" "$WEB/plugin.head.html"

for f in index.html lang-main.json app.bundle.min.js; do
  [ -s "$WEB/$f" ] || { echo "Could not read $f from the image."; exit 1; }
done
echo "Akilil branding is ready in $WEB"
