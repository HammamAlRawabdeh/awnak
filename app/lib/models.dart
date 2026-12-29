DateTime? _time(Object? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms as int);

class Place {
  Place(Map<String, dynamic> j)
    : lat = (j['lat'] as num).toDouble(),
      lon = (j['lon'] as num).toDouble(),
      accuracy = (j['accuracy'] as num?)?.toDouble(),
      gps = j['source'] == 'gps',
      at = _time(j['at'])!;

  final double lat, lon;
  final double? accuracy;
  final bool gps;
  final DateTime at;
}

class Reading {
  Reading(Map<String, dynamic> j)
    : value = j['value'] as int,
      value2 = j['value2'] as int?,
      level = j['level'] as String?,
      direction = j['direction'] as String?,
      at = _time(j['at'])!;

  final int value;
  final int? value2;

  /// 'normal', 'slight', 'marked' or 'critical', and 'low' or 'high' unless normal.
  final String? level, direction;
  final DateTime at;
}

class WatchAlert {
  WatchAlert(Map<String, dynamic> j)
    : id = j['id'] as int,
      kind = j['kind'] as String,
      detail = j['detail'] as String?,
      lat = (j['lat'] as num?)?.toDouble(),
      lon = (j['lon'] as num?)?.toDouble(),
      locationAt = _time(j['locationAt']),
      at = _time(j['at'])!,
      seen = j['seenAt'] != null,
      seenBy = j['seenBy'] as String?;

  final int id;
  final String kind;
  final String? detail, seenBy;
  final double? lat, lon;
  final DateTime? locationAt;
  final DateTime at;
  final bool seen;

  bool get urgent => kind == 'sos' || kind == 'fall' || kind == 'health' || kind == 'zone_exit';
  bool get emergency => kind == 'sos' || kind == 'fall' || kind == 'health';

  /// For a health alert: which reading, its value, and whether it was measured twice.
  (String, String, bool)? get health {
    if (kind != 'health') return null;
    final [reading, value, certainty] = detail!.split('|');
    return (reading, value, certainty == 'confirmed');
  }
}

class VoiceMessage {
  VoiceMessage(Map<String, dynamic> j)
    : id = j['id'] as int,
      seconds = (j['seconds'] as num?)?.toDouble(),
      at = _time(j['at'])!,
      heard = j['heardAt'] != null;

  final int id;
  final double? seconds;
  final DateTime at;
  final bool heard;
}

class Zone {
  Zone(Map<String, dynamic> j)
    : id = j['id'] as int,
      name = j['name'] as String,
      lat = (j['lat'] as num).toDouble(),
      lon = (j['lon'] as num).toDouble(),
      radius = (j['radius'] as num).toDouble(),
      inside = j['inside'] as bool?;

  final int id;
  final String name;
  final double lat, lon, radius;

  /// Null until the first precise position.
  final bool? inside;
}

class Contact {
  const Contact(this.name, this.number);
  Contact.fromJson(Map<String, dynamic> j) : this(j['name'] as String, j['number'] as String);
  final String name, number;
  Map<String, dynamic> toJson() => {'name': name, 'number': number};
}

class Reminder {
  const Reminder({
    required this.time,
    required this.kind,
    required this.days,
    this.label = '',
    this.on = true,
    this.clip,
  });
  Reminder.fromJson(Map<String, dynamic> j)
    : this(
        time: j['time'] as String,
        kind: j['kind'] as String,
        days: (j['days'] as List).cast<int>(),
        label: j['label'] as String? ?? '',
        on: j['on'] as bool? ?? true,
        clip: j['clip'] as int?,
      );

  static const kinds = ['medicine', 'water', 'move'];

  final String time, kind, label;

  /// 1 is Monday, 7 is Sunday.
  final List<int> days;
  final bool on;

  /// The family's own voice message, or null for the default voice.
  final int? clip;

  Reminder turned(bool on) => Reminder(time: time, kind: kind, days: days, label: label, on: on, clip: clip);
  Map<String, dynamic> toJson() => {'time': time, 'kind': kind, 'days': days, 'label': label, 'on': on, 'clip': clip};
}

class Caregiver {
  Caregiver(Map<String, dynamic> j)
    : id = j['id'] as int,
      name = j['name'] as String,
      email = j['email'] as String?,
      role = j['role'] as String,
      me = j['me'] as bool;

  final int id;
  final String name, role;
  final String? email;
  final bool me;
}

/// One day in the reports. The night belongs to the morning it ended.
class DayReport {
  DayReport(Map<String, dynamic> j)
    : day = DateTime.parse(j['day'] as String),
      steps = j['steps'] as int?,
      restMinutes = (j['rest'] as Map?)?['minutes'] as int?,
      restFrom = _time((j['rest'] as Map?)?['from']),
      restTo = _time((j['rest'] as Map?)?['to']),
      restBreaks = (j['rest'] as Map?)?['breaks'] as int?,
      heartRate = _range(j['heartRate']),
      spo2 = _range(j['spo2']);

  final DateTime day;
  final int? steps, restMinutes, restBreaks;
  final DateTime? restFrom, restTo;
  final (int, int)? heartRate, spo2;

  static (int, int)? _range(Object? j) => j is Map ? (j['min'] as int, j['max'] as int) : null;
}

class Watch {
  Watch(Map<String, dynamic> j)
    : imei = j['imei'] as String,
      name = j['name'] as String? ?? '',
      online = j['online'] as bool,
      lastSeen = _time(j['lastSeen']),
      battery = j['battery'] as int?,
      steps = _todaySteps(j['steps'] as Map<String, dynamic>?),
      place = j['location'] == null ? null : Place(j['location'] as Map<String, dynamic>),
      noFixAt = _noFix(j['report'] as Map<String, dynamic>?),
      voice = _list(j['voice'], VoiceMessage.new),
      health = {
        for (final e in (j['health'] as Map<String, dynamic>).entries)
          if (e.value != null) e.key: Reading(e.value as Map<String, dynamic>),
      },
      sosNumbers = (j['sosNumbers'] as List).cast<String>(),
      finalNumber = j['finalNumber'] as String? ?? '',
      last911 = j['lastCall'] == '911',
      phone = j['phone'] as String? ?? '',
      contacts = _list(j['contacts'], Contact.fromJson),
      contactsOnly = j['contactsOnly'] as bool? ?? false,
      reminders = _list(j['reminders'], Reminder.fromJson),
      remindersSpoken = j['remindersSpoken'] as bool? ?? false,
      measureEvery = j['measureEvery'] as int? ?? 0,
      zones = _list(j['zones'], Zone.new),
      caregivers = _list(j['caregivers'], Caregiver.new),
      role = j['role'] as String? ?? 'owner',
      mode = j['mode'] as String?,
      fallLevel = j['fallLevel'] as String?,
      pending = (j['pending'] as List).cast<String>().toSet(),
      failed = (j['failed'] as List).cast<String>().toSet(),
      alerts = [for (final a in j['alerts'] as List) WatchAlert(a as Map<String, dynamic>)];

  final String imei, name;
  final bool online;
  final DateTime? lastSeen;
  final int? battery;
  final int? steps;
  final Place? place;

  /// When the watch last reported without a GPS signal, if that is its latest report.
  final DateTime? noFixAt;
  final List<VoiceMessage> voice;
  final Map<String, Reading> health;
  final List<String> sosNumbers;

  /// Called after the family numbers, unless 911 was chosen for that.
  final String finalNumber;
  final bool last911;
  final String phone;
  final List<Contact> contacts;
  final bool contactsOnly;
  final List<Reminder> reminders;
  final bool remindersSpoken;

  /// Minutes, 0 when off.
  final int measureEvery;
  final List<Zone> zones;
  final List<Caregiver> caregivers;

  /// 'owner', 'full' or 'view'.
  final String role;
  final String? mode;

  /// off, low, medium or high. Null until someone chooses.
  final String? fallLevel;
  final Set<String> pending, failed;
  final List<WatchAlert> alerts;

  bool get canEdit => role != 'view';
  bool get isOwner => role == 'owner';
  int get unheard => voice.where((v) => !v.heard).length;

  Iterable<WatchAlert> get unseen => alerts.where((a) => !a.seen);

  /// Empty when the server is older than the app.
  static List<T> _list<T>(Object? j, T Function(Map<String, dynamic>) make) => [
    for (final e in j as List? ?? const []) make(e as Map<String, dynamic>),
  ];

  static DateTime? _noFix(Map<String, dynamic>? j) => j == null || j['gps'] == true ? null : _time(j['at']);

  /// The watch clears its counter at midnight, so yesterday's count is not shown.
  static int? _todaySteps(Map<String, dynamic>? j) {
    if (j == null) return null;
    final at = _time(j['at'])!, now = DateTime.now();
    return at.year == now.year && at.month == now.month && at.day == now.day ? j['value'] as int : null;
  }
}
