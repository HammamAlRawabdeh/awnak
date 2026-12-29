# Awnak server

Receives messages from L16PRO watches over TCP and serves the Awnak app over HTTPS.
It has no npm dependencies and stores everything in one SQLite file.

## Install

You need an Ubuntu server with a public IPv4 address and TCP ports 80, 443 and 5088 open.

1. Copy this folder to it: `scp -r server root@SERVER_IP:awnak`
2. Run `sudo sh awnak/setup.sh`. It prints the address for the app and the SMS for the watch.
3. Send that SMS to the watch's SIM number then text `#status#`. The reply must show your server's IP and port 5088.
4. Run `cd awnak && docker compose logs -f awnak`. `<< ... IWAP00<IMEI>#` means the watch has connected.
   `RAW ...` lines mean it reached the server but speaks a different protocol; keep them.

`setup.sh` is safe to run again after changing files or `.env`. It adds the old log to `watch-log.txt`.

## Settings (`.env`)

| Name | Meaning |
| --- | --- |
| `CONTACT_EMAIL` | Shown on the privacy page. Google Play expects one. |
| `GEOLOCATE_URL` | Position from Wi-Fi and cell towers when there is no GPS. Google: `https://www.googleapis.com/geolocation/v1/geolocate?key=YOUR_KEY`. Free but with patchy coverage: `https://api.beacondb.net/v1/geolocate`. Empty means GPS only. |
| `GEOLOCATE_DAILY_LIMIT` | Lookups per day, 320 if empty, which stays under Google's 10,000 free a month. |
| `ALLOWED_IMEIS` | Comma-separated IMEIs. Set it to accept only your own watches. |

**Google location key:** run `sh set-location-key.sh`. It asks for the key, checks it with Google and restarts the server.

**Notifications:** in the Firebase console open Project settings > Service accounts > Generate new
private key, save the file as `secrets/firebase.json`, and run `setup.sh` again.

## Pages for Google Play

- Privacy policy: `https://ADDRESS/privacy`
- Account deletion: `https://ADDRESS/delete-account`

## Tools

- `npm test` runs the tests (Node 22.13 or newer).
- `npm run simulate -- SERVER_IP 5088 123456789012345` pretends to be a watch. Type `sos`, `fall`, `health`, `voice`, `danger`, `move`, `away` or `battery 15`.
- `docker compose exec awnak node tools/reset-password.js EMAIL NEW_PASSWORD` resets a password.

## Known limits

- The first account to enter an IMEI owns the watch until it is removed. The IMEI is printed on
  the box, so pair watches before handing them out, or set `ALLOWED_IMEIS`.
- The protocol has no encryption or password between the watch and the server. Someone who knows an
  IMEI could imitate that watch.
