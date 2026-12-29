#!/bin/sh
# Installs or updates the Awnak server on a fresh Ubuntu machine:
#   sudo sh setup.sh                  uses a free name based on the machine's IP
#   sudo sh setup.sh api.example.com  uses your own domain (point it here first)
set -eu
cd "$(dirname "$0")"
[ "$(id -u)" = 0 ] || { echo "Run it with sudo"; exit 1; }

command -v docker >/dev/null || curl -fsSL https://get.docker.com | sh
mkdir -p secrets
touch .env

IP=$(curl -4fsS https://api.ipify.org)
set_value() { sed -i "/^$1=/d" .env; echo "$1=$2" >> .env; }
if [ -n "${1:-}" ]; then
  set_value DOMAIN "$1"
elif ! grep -q '^DOMAIN=' .env; then
  set_value DOMAIN "$(echo "$IP" | tr . -).sslip.io"
fi
DOMAIN=$(sed -n 's/^DOMAIN=//p' .env)

# Firebase key: readable by the server's user inside the container (uid 1000).
[ ! -f secrets/firebase.json ] || { chown 1000 secrets/firebase.json; chmod 400 secrets/firebase.json; }

# Updating replaces the container and its log, so keep what the watch has sent.
if [ -n "$(docker compose ps -q awnak 2>/dev/null)" ]; then
  docker compose logs --no-log-prefix awnak >> watch-log.txt 2>/dev/null || true
fi

# The server reads the Firebase key only when it starts, so always start it anew.
docker compose up -d --build --force-recreate awnak
docker compose up -d
echo "Waiting for the secure address..."
for _ in $(seq 30); do
  if curl -fsS "https://$DOMAIN/health" >/dev/null 2>&1; then
    echo
    echo "Awnak is running."
    echo "  App server address:   https://$DOMAIN"
    echo "  SMS to the watch:     #ip#=$IP,5088#"
    echo "  See watch messages:   docker compose logs -f awnak"
    exit 0
  fi
  sleep 3
done
echo "The server started but https://$DOMAIN does not answer yet."
echo "Check that ports 80, 443 and 5088 are open in your provider's firewall,"
echo "then look at: docker compose logs caddy"
exit 1
