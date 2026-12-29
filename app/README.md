# Awnak app

Flutter app for caregivers. English and Arabic.

    flutter run --dart-define=AWNAK_SERVER=https://ADDRESS
    flutter test
    flutter build appbundle --dart-define=AWNAK_SERVER=https://ADDRESS   # for Google Play

Without `AWNAK_SERVER` the sign-in screen asks for the server address.

- **Signing:** `android/key.properties` with `storeFile`, `storePassword`, `keyAlias`, `keyPassword`. Keep it and the keystore private and backed up.
- **Notifications:** put `google-services.json` for package `com.awnak.app` in `android/app/`.
- **Version:** raise the number after `+` in `pubspec.yaml` for every Google Play upload.
- **Map:** uses OpenStreetMap's public tiles, which suit a small test group. Move to a paid tile service or Google Maps before a public launch.
