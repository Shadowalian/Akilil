#!/bin/sh
# Starts the TURN relay with Caddy's certificate and reloads it on renewal.
set -eu
: "${MEET_DOMAIN:?}" "${TURN_SECRET:?}" "${PUBLIC_IP:?}"

find_cert() { find /caddy/caddy/certificates -name "$MEET_DOMAIN.crt" 2>/dev/null | head -n1; }

while [ -z "$(find_cert)" ]; do
  echo "Waiting for Caddy to get the certificate for $MEET_DOMAIN..."
  sleep 10
done

mkdir -p /tmp/turn
copy_cert() {
  crt=$(find_cert)
  cp "$crt" /tmp/turn/cert.pem
  cp "${crt%.crt}.key" /tmp/turn/key.pem
  chmod 600 /tmp/turn/key.pem
}
copy_cert

# The relay may only reach public addresses, never this server's internals.
turnserver -n --log-file=stdout --no-cli --fingerprint \
  --use-auth-secret --static-auth-secret="$TURN_SECRET" --realm="$MEET_DOMAIN" \
  --listening-port=3478 --tls-listening-port=5349 \
  --cert=/tmp/turn/cert.pem --pkey=/tmp/turn/key.pem \
  --no-tlsv1 --no-tlsv1_1 \
  --external-ip="$PUBLIC_IP" --min-port=49160 --max-port=49400 \
  --no-multicast-peers --user-quota=20 --total-quota=400 \
  --denied-peer-ip=0.0.0.0-0.255.255.255 \
  --denied-peer-ip=10.0.0.0-10.255.255.255 \
  --denied-peer-ip=100.64.0.0-100.127.255.255 \
  --denied-peer-ip=127.0.0.0-127.255.255.255 \
  --denied-peer-ip=169.254.0.0-169.254.255.255 \
  --denied-peer-ip=172.16.0.0-172.31.255.255 \
  --denied-peer-ip=192.168.0.0-192.168.255.255 &
pid=$!
trap 'kill $pid 2>/dev/null; exit 0' TERM INT

while kill -0 "$pid" 2>/dev/null; do
  sleep 3600 &
  wait $! || true
  if ! cmp -s "$(find_cert)" /tmp/turn/cert.pem; then
    copy_cert
    kill -USR2 "$pid"   # turnserver re-reads its certificate
  fi
done
exit 1
