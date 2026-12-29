#!/bin/sh
# Turns on indoor location: asks for a Google Geolocation API key, checks it
# with Google, saves it in .env and restarts the server.
set -eu
cd "$(dirname "$0")"
URL=${GOOGLE_URL:-https://www.googleapis.com/geolocation/v1/geolocate}

printf 'Paste the Google key (right-click pastes), then press Enter: '
read -r KEY
KEY=$(printf %s "$KEY" | tr -d '[:space:]')
case $KEY in
  ''|*[!A-Za-z0-9_-]*) echo "That does not look like a Google key. Nothing was changed."; exit 1 ;;
esac

ANSWER=$(curl -4sS -X POST -H 'content-type: application/json' -d '{"considerIp":true}' "$URL?key=$KEY") || {
  echo "Could not reach Google. Nothing was changed."; exit 1; }
case $ANSWER in
  *'"location"'*) echo "Google accepted the key." ;;
  *) echo "Google refused the key. Nothing was changed. Google says:"; echo "$ANSWER"; exit 1 ;;
esac

touch .env
sed -i '/^GEOLOCATE_URL=/d' .env
echo "GEOLOCATE_URL=$URL?key=$KEY" >> .env
chmod 600 .env
[ -n "${SKIP_SETUP:-}" ] || sh setup.sh
