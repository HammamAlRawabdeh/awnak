import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../api.dart';
import '../models.dart';
import '../recorder.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

IconData _icon(String kind) => switch (kind) {
  'medicine' => Icons.medication,
  'water' => Icons.local_drink,
  _ => Icons.directions_walk,
};

class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    final watch = store.watch;
    if (watch == null) return const Scaffold();
    final all = watch.reminders;

    Future<bool> save(List<Reminder> reminders, {bool? spoken}) => attempt(
      context,
      () async => s(await store.saveReminders(reminders, spoken: spoken) ? 'sentToWatch' : 'savedForLater'),
    );

    return Scaffold(
      appBar: AppBar(title: Text(s('reminders'))),
      floatingActionButton: watch.canEdit && all.length < 10
          ? FloatingActionButton.extended(
              onPressed: () => open(context, const _ReminderScreen()),
              icon: const Icon(Icons.add),
              label: Text(s('addReminder')),
            )
          : null,
      body: all.isEmpty
          ? Empty(icon: Icons.medication_outlined, title: s('noReminders'), help: s('remindersHelp'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Text(s('remindersHelp')),
                const SizedBox(height: 12),
                for (final (i, r) in all.indexed) ...[
                  Panel(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      onTap: watch.canEdit ? () => open(context, _ReminderScreen(index: i)) : null,
                      leading: Icon(_icon(r.kind), color: r.on ? Brand.teal : Brand.muted, size: 30),
                      title: Text(
                        '\u2066${r.time}\u2069  ${s('remind_${r.kind}')}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          if (r.label.isNotEmpty) r.label,
                          r.days.length == 7 ? s('everyDay') : r.days.map(s.dayName).join(s.arabic ? '، ' : ', '),
                          if (r.clip != null) '🎙 ${s('clipOwn')}',
                        ].join('\n'),
                      ),
                      trailing: watch.canEdit
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Switch(value: r.on, onChanged: (on) => save([...all]..[i] = r.turned(on))),
                                IconButton(
                                  tooltip: s('remove'),
                                  onPressed: () => save([...all]..removeAt(i)),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Panel(
                  padding: EdgeInsets.zero,
                  child: SwitchListTile(
                    value: watch.remindersSpoken,
                    onChanged: watch.canEdit ? (on) => save(all, spoken: on) : null,
                    title: Text(s('spoken')),
                    subtitle: Text(s('spokenHelp')),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Adds a reminder, or edits the one at [index].
class _ReminderScreen extends StatefulWidget {
  const _ReminderScreen({this.index});
  final int? index;
  @override
  State<_ReminderScreen> createState() => _ReminderScreenState();
}

class _ReminderScreenState extends State<_ReminderScreen> {
  final _label = TextEditingController();
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 0);
  String _kind = 'medicine';
  final _days = {1, 2, 3, 4, 5, 6, 7};
  bool _on = true;
  int? _clip;
  bool _recording = false;
  bool _busy = false;
  bool _loaded = false;

  /// The reminder as it was when this screen opened.
  Reminder? _before;

  String get _timeText => '${'${_time.hour}'.padLeft(2, '0')}:${'${_time.minute}'.padLeft(2, '0')}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    if (widget.index case final i?) {
      final r = _before = StoreScope.of(context).watch!.reminders[i];
      _label.text = r.label;
      _time = TimeOfDay(hour: int.parse(r.time.substring(0, 2)), minute: int.parse(r.time.substring(3)));
      _kind = r.kind;
      _days
        ..clear()
        ..addAll(r.days);
      _on = r.on;
      _clip = r.clip;
    }
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final store = StoreScope.of(context);
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      final reminder = Reminder(
        time: _timeText,
        kind: _kind,
        days: _days.toList()..sort(),
        label: _label.text.trim(),
        on: _on,
        clip: _clip,
      );
      // Someone else may have changed the list meanwhile, so look for the same reminder again.
      final before = jsonEncode(_before);
      final reminders = [...store.watch!.reminders];
      final at = _before == null ? -1 : reminders.indexWhere((r) => jsonEncode(r) == before);
      if (at >= 0) reminders.removeAt(at);
      reminders
        ..add(reminder)
        ..sort((a, b) => a.time.compareTo(b.time));
      return s(await store.saveReminders(reminders) ? 'sentToWatch' : 'savedForLater');
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    const heading = TextStyle(fontWeight: FontWeight.w700, color: Brand.teal);
    return Scaffold(
      appBar: AppBar(title: Text(s(widget.index == null ? 'addReminder' : 'editReminder'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final kind in Reminder.kinds)
                  ListTile(
                    leading: Icon(_icon(kind)),
                    title: Text(s('remind_$kind')),
                    selected: _kind == kind,
                    trailing: _kind == kind ? const Icon(Icons.check) : null,
                    onTap: () => setState(() => _kind = kind),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(s('time')),
              trailing: Text(
                '\u2066$_timeText\u2069',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Brand.teal),
              ),
              onTap: () async {
                final picked = await showTimePicker(context: context, initialTime: _time);
                if (picked != null) setState(() => _time = picked);
              },
            ),
          ),
          const SizedBox(height: 16),
          Text(s('days'), style: heading),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final day in const [7, 1, 2, 3, 4, 5, 6])
                FilterChip(
                  label: Text(s.dayName(day)),
                  selected: _days.contains(day),
                  onSelected: (on) => setState(() => on ? _days.add(day) : _days.remove(day)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _label,
            maxLength: 60,
            decoration: InputDecoration(labelText: s('note'), counterText: ''),
          ),
          const SizedBox(height: 16),
          _ClipPanel(
            kind: _kind,
            clip: _clip,
            onChanged: (clip) => setState(() => _clip = clip),
            onRecording: (on) => setState(() => _recording = on),
          ),
          const SizedBox(height: 20),
          BusyButton(label: s('save'), busy: _busy, onPressed: _recording ? null : _save),
        ],
      ),
    );
  }
}

/// The voice message of one reminder: record, listen, try on the watch, or go
/// back to the default voice.
class _ClipPanel extends StatefulWidget {
  const _ClipPanel({required this.kind, required this.clip, required this.onChanged, required this.onRecording});
  final String kind;
  final int? clip;
  final ValueChanged<int?> onChanged;
  final ValueChanged<bool> onRecording;
  @override
  State<_ClipPanel> createState() => _ClipPanelState();
}

class _ClipPanelState extends State<_ClipPanel> with AutomaticKeepAliveClientMixin {
  /// Scrolling away must not end a recording.
  @override
  bool get wantKeepAlive => true;

  final _recorder = Recorder();
  final _player = AudioPlayer();
  late final StreamSubscription<void> _finished;
  Timer? _timer;
  int _tenths = 0;
  bool _recording = false, _busy = false, _playing = false;

  @override
  void initState() {
    super.initState();
    _finished = _player.onPlayerComplete.listen((_) => setState(() => _playing = false));
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_recording) unawaited(_recorder.cancel().catchError((_) {}));
    _finished.cancel();
    _player.dispose();
    super.dispose();
  }

  /// Runs one step at a time, so a second tap cannot start another.
  Future<void> _step(Future<String?> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    await attempt(context, action);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _start() => _step(() async {
    if (_playing) await _player.stop();
    await _recorder.start();
    if (!mounted) {
      await _recorder.cancel();
      return null;
    }
    widget.onRecording(true);
    setState(() {
      _playing = false;
      _recording = true;
      _tenths = 0;
    });
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      setState(() => _tenths++);
      if (_tenths >= Recorder.maxLength.inMilliseconds ~/ 100) _stop();
    });
    return null;
  });

  Future<void> _stop() async {
    if (!_recording) return;
    _timer?.cancel();
    final store = StoreScope.of(context);
    setState(() => _recording = false);
    await _step(() async {
      final id = await store.addClip(await _recorder.stop());
      if (mounted) widget.onChanged(id);
      return null;
    });
    if (mounted) widget.onRecording(false);
  }

  Future<void> _listen() async {
    final store = StoreScope.of(context);
    if (_playing) {
      await _player.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    await _step(() async {
      final Uint8List audio = await store.clip(widget.clip!);
      try {
        final file = File('${(await getTemporaryDirectory()).path}/clip-${widget.clip}.amr');
        await file.writeAsBytes(audio);
        await _player.play(DeviceFileSource(file.path, mimeType: 'audio/amr'));
      } on Exception catch (e) {
        debugPrint('Recording ${widget.clip}: $e');
        throw const ApiException('playback');
      }
      if (mounted) setState(() => _playing = true);
      return null;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = S.of(context);
    final store = StoreScope.of(context);
    final own = widget.clip != null;
    Widget action(IconData icon, String label, VoidCallback onTap, {Color color = Brand.teal}) => ListTile(
      leading: Icon(icon, color: color),
      title: Text(
        s(label),
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
      enabled: !_busy,
      onTap: onTap,
    );
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            title: Text(
              s('clipTitle'),
              style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.teal),
            ),
            subtitle: Text(
              store.watch?.remindersSpoken == false
                  ? s('spokenOff')
                  : '${s(own ? 'clipOwn' : 'clipDefault')}. ${s('clipHelp')}',
            ),
            trailing: _busy
                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                : null,
          ),
          if (_recording) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s('recording')),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: _tenths * 100 / Recorder.maxLength.inMilliseconds,
                    color: Brand.danger,
                    backgroundColor: Brand.mint,
                  ),
                ],
              ),
            ),
            action(Icons.stop_circle, 'stopRecording', _stop, color: Brand.danger),
          ] else ...[
            action(Icons.mic, own ? 'recordAgain' : 'record', _start, color: Brand.danger),
            if (own) action(_playing ? Icons.stop : Icons.play_arrow, _playing ? 'stopListening' : 'listen', _listen),
            action(
              Icons.watch,
              'tryVoice',
              () => _step(() async => s(await store.speak(widget.kind, widget.clip) ? 'sentToWatch' : 'voiceOffline')),
            ),
            if (own) action(Icons.undo, 'useDefault', () => widget.onChanged(null)),
          ],
        ],
      ),
    );
  }
}
