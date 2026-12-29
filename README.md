<p align="center"><img src="app/assets/logo.png" width="220" alt="Awnak"></p>

# Awnak عونك

Awnak lets families look after someone who wears an L16PRO 4G smartwatch. The watch talks to our own server, and caregivers follow it from an Android app in Arabic or English.

**User manual:** [English](docs/Awnak-User-Manual-English.pdf) · [العربية](docs/Awnak-User-Manual-Arabic.pdf)

<p>
<img src="docs/images/home.jpg" width="23%" alt="Home screen with the map and heart rate">
<img src="docs/images/sos.jpg" width="23%" alt="SOS alert with call buttons">
<img src="docs/images/reports.jpg" width="23%" alt="Weekly steps and night rest">
<img src="docs/images/home-arabic.jpg" width="23%" alt="Home screen in Arabic">
</p>

The screenshots show demo data.

## What it does

- **SOS and falls:** alerts every caregiver with the last known location, and repeats until someone has seen it. The watch itself calls the family's numbers.
- **Location:** GPS outdoors, Wi-Fi and cell towers indoors, plus alerts for leaving and returning to safe zones.
- **Health readings:** heart rate, blood pressure and blood oxygen with a rating. A very dangerous reading is measured again before the family is alerted.
- **Reminders:** medicine, water and movement, spoken on the watch in the caregiver's own voice.
- **Family:** several caregivers for each watch, who can either view only or also change settings.
- **Also:** voice messages from the watch, watch contacts, low battery and not-worn alerts, and 7-day reports.

> Awnak is not a medical device and does not replace emergency services. Never test the SOS button while 911 is set as the last call: the watch really dials it.

## How it works

```mermaid
flowchart LR
  W[L16PRO watch] <-->|"IWAP over TCP, port 5088"| S[Awnak server]
  S <-->|HTTPS| A[Awnak app]
  S -->|Alerts| F[Firebase]
  F --> A
  S -->|"Wi-Fi and cell data"| G[Location service]
```

| Folder | Contents |
| --- | --- |
| [`server/`](server) | Node.js server with SQLite and no npm dependencies. Runs in Docker behind Caddy, which provides HTTPS. |
| [`app/`](app) | Flutter app for Android. |
| [`docs/`](docs) | User manuals and screenshots. |

## Try it without a watch

You need [Node.js](https://nodejs.org) 22.13 or newer and [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or newer.

To see only the app, run it and tap **Look around with demo data**:

```sh
cd app
flutter pub get
flutter run
```

To run the server with a simulated watch, use two terminals:

```sh
cd server
npm start
```

```sh
cd server
npm run simulate
```

Type `sos`, `fall`, `health` or `away` in the second terminal to send events. To see them in the app on an Android emulator, use the server address `http://10.0.2.2:8080` and pair the IMEI `353456789012345`.

## Run it for real

1. **Server:** follow [`server/README.md`](server/README.md). On an Ubuntu machine, one script installs everything and prints the app's server address and the SMS that connects the watch.
2. **App:** build it with your server's address. [`app/README.md`](app/README.md) covers signing.

   ```sh
   cd app
   flutter build apk --release --dart-define=AWNAK_SERVER=https://YOUR_ADDRESS
   ```

## Private files you add yourself

These are left out of the repository on purpose, and `.gitignore` keeps them out.

| File | Needed for | Where it comes from |
| --- | --- | --- |
| `app/android/app/google-services.json` | Notifications in the app | Firebase console, for an Android app named `com.awnak.app` |
| `server/secrets/firebase.json` | Sending notifications | Firebase console > Project settings > Service accounts |
| `server/.env` | Server settings, including the Google location key | Created by `setup.sh` and `set-location-key.sh` |
| `app/android/key.properties` and the `.jks` keystore | Signing app updates | Your private backup. Without the same key, an update cannot install over the existing app. |

Everything else works without the Firebase files, but alerts then appear only while the app is open.

## Tests

```sh
cd server && npm test
cd app && flutter test
```

## Known limits

- The watch's protocol has no encryption or password, so anyone who knows a watch's IMEI could imitate it. Set `ALLOWED_IMEIS` to accept only your own watches.
- Night rest is estimated from steps, because the watch does not measure sleep.
- The map uses OpenStreetMap's public tiles, which suit a small group of testers. Use a paid tile service before a public launch.

## Credits

Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). The Cairo and Inter fonts are under the SIL Open Font License, included in `app/assets/fonts`.
