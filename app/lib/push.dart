import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// Firebase notifications. Stays off when the build has no google-services.json.
class Push {
  bool _ready = false;

  Future<void> init({required void Function() onAlert}) async {
    if (kIsWeb) return;
    try {
      await Firebase.initializeApp();
      _ready = true;
    } on Exception catch (e) {
      debugPrint('Push is off: $e');
      return;
    }
    FirebaseMessaging.onMessage.listen((_) => onAlert());
    FirebaseMessaging.onMessageOpenedApp.listen((_) => onAlert());
  }

  /// Asks for permission and returns this phone's token, or null if alerts cannot arrive.
  Future<String?> token() async {
    if (!_ready) return null;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return null;
      // The replacement, register(), is off by default on Android and needs a
      // different kind of address on the server. Tokens still work.
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } on Exception catch (e) {
      debugPrint('No push token: $e');
      return null;
    }
  }

  // ignore: deprecated_member_use
  Stream<String> get tokenChanges => _ready ? FirebaseMessaging.instance.onTokenRefresh : const Stream.empty();
}
