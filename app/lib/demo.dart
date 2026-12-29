import 'dart:convert';

import 'package:flutter/services.dart';

import 'api.dart';

/// Answers like the server with made-up data, so the app can be shown without a watch.
class DemoApi extends Api {
  DemoApi({required this.arabic}) : super('');

  final bool arabic;
  int _lastId = 10;
  static const _imei = '000000000000000';
  static int _ago(int minutes) => DateTime.now().subtract(Duration(minutes: minutes)).millisecondsSinceEpoch;

  late final Map<String, dynamic> _watch = {
    'imei': _imei,
    'name': arabic ? 'ماما' : 'Mama',
    'online': true,
    'lastSeen': _ago(0),
    'battery': 64,
    'steps': {'value': 2315, 'at': _ago(0)},
    'location': {'lat': 31.9634, 'lon': 35.9304, 'accuracy': null, 'source': 'gps', 'at': _ago(4)},
    'health': {
      'heart_rate': {'value': 74, 'at': _ago(18), 'level': 'normal'},
      'blood_pressure': {'value': 122, 'value2': 78, 'at': _ago(18), 'level': 'slight', 'direction': 'high'},
      'spo2': {'value': 97, 'at': _ago(18), 'level': 'normal'},
    },
    'voice': [
      {'id': 1, 'seconds': 2.0, 'at': _ago(42), 'heardAt': null},
    ],
    'role': 'owner',
    'phone': '0770000000',
    'sosNumbers': <String>['0790000000'],
    'finalNumber': '0780000000',
    'lastCall': 'number',
    'contacts': [
      {'name': arabic ? 'سارة' : 'Sara', 'number': '0790000000'},
    ],
    'contactsOnly': false,
    'reminders': [
      {
        'time': '08:00',
        'kind': 'medicine',
        'days': [1, 2, 3, 4, 5, 6, 7],
        'label': arabic ? 'دواء الضغط' : 'Blood pressure pill',
        'on': true,
      },
    ],
    'remindersSpoken': true,
    'measureEvery': 180,
    'zones': <Map<String, dynamic>>[
      {'id': 1, 'name': arabic ? 'البيت' : 'Home', 'lat': 31.9634, 'lon': 35.9304, 'radius': 300, 'inside': true},
    ],
    'caregivers': [
      {'id': 1, 'name': arabic ? 'أنت' : 'You', 'email': 'you@example.com', 'role': 'owner', 'me': true},
      {'id': 2, 'name': arabic ? 'سارة' : 'Sara', 'email': 'sara@example.com', 'role': 'view', 'me': false},
    ],
    'mode': 'gps',
    'pending': <String>[],
    'failed': <String>[],
    'alerts': [_alert(2, 'sos', 6), _alert(1, 'low_battery', 60 * 26)..['seenAt'] = _ago(60 * 25)],
  };

  static Map<String, dynamic> _alert(int id, String kind, int minutes) => {
    'id': id,
    'kind': kind,
    'lat': 31.9634,
    'lon': 35.9304,
    'locationAt': _ago(minutes),
    'at': _ago(minutes),
    'seenAt': null,
  };

  static Map<String, dynamic> _day(int i) {
    final day = DateTime.now().subtract(Duration(days: i));
    final slept = DateTime(day.year, day.month, day.day).subtract(Duration(minutes: 30 + i * 9 % 40));
    final minutes = [452, 418, 475, 390, 441, 463, 402][i];
    return {
      'day': '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}',
      'steps': [2315, 3120, 1840, 2760, 3480, 2210, 1950][i],
      'rest': {
        'from': slept.millisecondsSinceEpoch,
        'to': slept.add(Duration(minutes: minutes + 12)).millisecondsSinceEpoch,
        'minutes': minutes,
        'breaks': i % 3,
      },
      'heartRate': {'min': 61 + i % 4, 'max': 88 + i * 3 % 9},
      'spo2': {'min': 95 + i % 2, 'max': 98},
    };
  }

  @override
  Future<Uint8List> download(String path) async =>
      (await rootBundle.load('assets/demo-voice.amr')).buffer.asUint8List();

  @override
  Future<Map<String, dynamic>> request(String method, String path, [Map<String, dynamic>? body]) async {
    final action = path.replaceFirst('/watches/$_imei', '');
    switch ('$method $action') {
      case 'GET /watches':
        return {
          'watches': [_watch],
        };
      case 'GET /me':
        return {
          'user': {'email': 'demo', 'name': 'Demo'},
          'push': true,
        };
      case 'POST /alerts/seen':
        for (final a in _watch['alerts'] as List) {
          (a as Map)['seenAt'] ??= _ago(0);
        }
      case 'POST /voice/1/heard':
        ((_watch['voice'] as List).first as Map)['heardAt'] = _ago(0);
      case 'PUT /sos-numbers':
        _watch['sosNumbers'] = (body!['numbers'] as List).cast<String>().where((n) => n.isNotEmpty).toList();
        _watch['finalNumber'] = body['finalNumber'];
        _watch['lastCall'] = body['lastCall'];
      case 'POST /clips':
        return {'id': ++_lastId};
      case 'POST /speak':
        break;
      case 'PUT /measure-every':
        _watch['measureEvery'] = body!['minutes'];
      case 'PUT /phone' || 'PUT /contacts' || 'PUT /reminders':
        // Copied as JSON, as the server would.
        final saved = jsonDecode(jsonEncode(body)) as Map<String, dynamic>;
        if (saved.remove('spoken') case final bool spoken) _watch['remindersSpoken'] = spoken;
        _watch.addAll(saved);
      case 'POST /zones':
        (_watch['zones'] as List).add({...body!, 'id': ++_lastId, 'inside': null});
      case 'POST /invites':
        return {'code': 'DEMO2345'};
      case 'GET /activity':
        return {
          'days': [for (var i = 0; i < 7; i++) _day(i)],
        };
      case 'PUT /fall':
        _watch['fallLevel'] = body!['level'];
      case 'PUT /mode':
        _watch['mode'] = body!['mode'];
      case 'PATCH ':
        _watch['name'] = body!['name'];
      case 'POST /commands':
        if (body!['type'] == 'locate') {
          (_watch['location'] as Map)['at'] = _ago(0);
        } else {
          ((_watch['health'] as Map)[body['type']] as Map)['at'] = _ago(0);
        }
      case 'POST /logout':
        break;
      default:
        final id = int.tryParse(action.split('/').last);
        if (method == 'DELETE' && id != null) {
          for (final key in ['zones', 'caregivers']) {
            if (action.startsWith('/$key/')) (_watch[key] as List).removeWhere((e) => (e as Map)['id'] == id);
          }
          break;
        }
        if (method == 'PATCH' && id != null) {
          ((_watch['caregivers'] as List).firstWhere((e) => (e as Map)['id'] == id) as Map)['role'] = body!['role'];
          break;
        }
        throw const ApiException('server_error');
    }
    return {'sent': true};
  }
}
