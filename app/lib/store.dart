import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'demo.dart';
import 'models.dart';
import 'push.dart';

/// Set at build time: --dart-define=AWNAK_SERVER=https://...
const builtInServer = String.fromEnvironment('AWNAK_SERVER');

/// App state: who is signed in, their watches, and refreshing them.
class Store extends ChangeNotifier with WidgetsBindingObserver {
  Store(this._prefs);

  final SharedPreferences _prefs;
  final _storage = const FlutterSecureStorage();
  final _push = Push();

  Api? _api;
  Timer? _timer;
  bool _refreshing = false;

  List<Watch>? watches;
  String? _selected;
  String email = '';
  bool offline = false;
  bool pushWorking = true;

  bool get signedIn => _api != null;
  bool get demo => _api is DemoApi;
  String get server => builtInServer.isNotEmpty ? builtInServer : _prefs.getString('server') ?? '';

  Locale? get locale => switch (_prefs.getString('language')) {
    final String code => Locale(code),
    null => null,
  };
  bool get _arabic => (locale ?? PlatformDispatcher.instance.locale).languageCode == 'ar';

  Watch? get watch {
    final all = watches;
    if (all == null || all.isEmpty) return null;
    return all.firstWhere((w) => w.imei == _selected, orElse: () => all.first);
  }

  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    await _push.init(onAlert: refresh);
    _push.tokenChanges.listen((_) => _registerPush());
    String? token;
    try {
      token = await _storage.read(key: 'token');
    } on PlatformException {
      // Keys can be lost when a phone is restored from backup. Sign in again.
      await _storage.deleteAll();
    }
    if (token != null && server.isNotEmpty) _begin(Api(server, token: token));
  }

  void _begin(Api api) {
    _api = api;
    watches = null;
    offline = false;
    _selected = null;
    pushWorking = true;
    notifyListeners();
    refresh();
    if (!demo) _registerPush();
  }

  Future<void> _registerPush() async {
    final api = _api;
    if (api == null || demo) return;
    try {
      final token = await _push.token();
      await api.request('POST', '/push-token', {'token': token, 'language': _arabic ? 'ar' : 'en'});
      final me = await api.request('GET', '/me');
      email = (me['user'] as Map)['email'] as String;
      pushWorking = token != null && me['push'] == true;
      notifyListeners();
    } on ApiException {
      // Tried again on the next start or resume.
      pushWorking = false;
    }
  }

  Future<void> signIn({required String server, required String email, required String password, String? name}) async {
    server = server.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(server);
    final secure =
        uri != null && uri.host.isNotEmpty && (uri.scheme == 'https' || (!kReleaseMode && uri.scheme == 'http'));
    if (!secure) throw const ApiException('bad_server');
    final api = Api(server);
    final res = await api.request('POST', name == null ? '/login' : '/signup', {
      'email': email,
      'password': password,
      'name': ?name,
      'language': _arabic ? 'ar' : 'en',
    });
    api.token = res['token'] as String;
    await _storage.write(key: 'token', value: api.token);
    await _prefs.setString('server', server);
    _begin(api);
  }

  void startDemo() => _begin(DemoApi(arabic: _arabic));

  Future<void> signOut() async {
    final api = _api;
    await _end();
    try {
      await api?.request('POST', '/logout');
    } on ApiException {
      // The session expires on the server by itself.
    }
  }

  Future<void> deleteAccount(String password) async {
    await _api!.request('POST', '/delete-account', {'email': email, 'password': password});
    await _end();
  }

  Future<void> _end() async {
    _timer?.cancel();
    final wasDemo = demo;
    _api = null;
    watches = null;
    notifyListeners();
    if (!wasDemo) await _storage.delete(key: 'token');
  }

  Future<void> refresh() async {
    final api = _api;
    if (api == null || _refreshing) return;
    _refreshing = true;
    try {
      final data = await api.request('GET', '/watches');
      if (api != _api) return;
      final before = {for (final w in watches ?? <Watch>[]) ...w.unseen.map((a) => a.id)};
      final first = watches == null;
      watches = [for (final w in data['watches'] as List) Watch(w as Map<String, dynamic>)];
      offline = false;
      final fresh = watches!.expand((w) => w.unseen).where((a) => a.urgent && !before.contains(a.id));
      if (!first && fresh.isNotEmpty) {
        HapticFeedback.vibrate();
        SystemSound.play(SystemSoundType.alert);
      }
    } on ApiException catch (e) {
      if (api != _api) return;
      if (e.code == 'signed_out') {
        await _end();
        return;
      }
      offline = true;
    } finally {
      _refreshing = false;
      if (api == _api) {
        _schedule();
        notifyListeners();
      }
    }
  }

  /// Faster while waiting for the watch to answer a request.
  void _schedule() {
    _timer?.cancel();
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return;
    final waiting = watches?.any((w) => w.online && w.pending.isNotEmpty) ?? false;
    _timer = Timer(Duration(seconds: waiting ? 3 : 10), refresh);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
      if (!pushWorking) _registerPush();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  void select(String imei) {
    _selected = imei;
    notifyListeners();
  }

  Future<void> pair(String imei, String name) async {
    await _api!.request('POST', '/watches', {'imei': imei, 'name': name});
    _selected = imei;
    await refresh();
  }

  /// Runs an action on the selected watch. Returns whether the watch was
  /// connected to receive it.
  Future<bool> _act(String method, String path, [Map<String, dynamic>? body]) async {
    final res = await _api!.request(method, '/watches/${watch!.imei}$path', body);
    await refresh();
    return res['sent'] as bool? ?? true;
  }

  Future<bool> command(String type) => _act('POST', '/commands', {'type': type});
  Future<bool> saveSosNumbers(List<String> family, String finalNumber, {required bool last911}) => _act(
    'PUT',
    '/sos-numbers',
    {'numbers': family, 'finalNumber': finalNumber, 'lastCall': last911 ? '911' : 'number'},
  );
  Future<void> savePhone(String phone) => _act('PUT', '/phone', {'phone': phone});
  Future<bool> saveContacts(List<Contact> contacts, {required bool only}) => _act('PUT', '/contacts', {
    'contacts': [for (final c in contacts) c.toJson()],
    'contactsOnly': only,
  });
  Future<bool> speak(String kind, int? clip) => _act('POST', '/speak', {'kind': kind, 'clip': ?clip});
  Future<Uint8List> clip(int id) => _api!.download('/watches/${watch!.imei}/clips/$id');
  Future<int> addClip(Uint8List audio) async {
    final res = await _api!.request('POST', '/watches/${watch!.imei}/clips', {'audio': base64Encode(audio)});
    return res['id'] as int;
  }

  Future<void> saveMeasureEvery(int minutes) => _act('PUT', '/measure-every', {'minutes': minutes});
  Future<bool> saveReminders(List<Reminder> reminders, {bool? spoken}) => _act('PUT', '/reminders', {
    'spoken': ?spoken,
    'reminders': [for (final r in reminders) r.toJson()],
  });
  Future<void> addZone(String name, double lat, double lon, double radius) =>
      _act('POST', '/zones', {'name': name, 'lat': lat, 'lon': lon, 'radius': radius});
  Future<void> removeZone(int id) => _act('DELETE', '/zones/$id');
  Future<void> setRole(int id, String role) => _act('PATCH', '/caregivers/$id', {'role': role});
  Future<void> removeCaregiver(int id) => _act('DELETE', '/caregivers/$id');

  Future<String> invite(String role) async {
    final res = await _api!.request('POST', '/watches/${watch!.imei}/invites', {'role': role});
    return res['code'] as String;
  }

  Future<void> join(String code) async {
    final res = await _api!.request('POST', '/join', {'code': code});
    _selected = (res['watch'] as Map)['imei'] as String;
    await refresh();
  }

  /// The last seven days, newest first.
  Future<List<DayReport>> reports() async {
    final res = await _api!.request('GET', '/watches/${watch!.imei}/activity');
    return [for (final d in res['days'] as List) DayReport(d as Map<String, dynamic>)];
  }

  Future<bool> saveFall(String level) => _act('PUT', '/fall', {'level': level});
  Future<bool> saveMode(String mode) => _act('PUT', '/mode', {'mode': mode});
  Future<void> rename(String name) => _act('PATCH', '', {'name': name});
  Future<void> unpair() => _act('DELETE', '');
  Future<Uint8List> voice(int id) => _api!.download('/watches/${watch!.imei}/voice/$id');

  Future<void> markHeard(int id) async {
    try {
      await _act('POST', '/voice/$id/heard');
    } on ApiException {
      // It only stays marked as new.
    }
  }

  Future<void> markSeen() => _act('POST', '/alerts/seen');

  Future<void> setLanguage(String code) async {
    await _prefs.setString('language', code);
    notifyListeners();
    _registerPush();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child}) : super(notifier: store);

  static Store of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
