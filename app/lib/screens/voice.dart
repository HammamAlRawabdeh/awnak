import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

/// Voice messages recorded on the watch.
class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});
  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  final _player = AudioPlayer();
  late final StreamSubscription<void> _finished;
  int? _playing;
  int? _loading;

  @override
  void initState() {
    super.initState();
    _finished = _player.onPlayerComplete.listen((_) => setState(() => _playing = null));
  }

  @override
  void dispose() {
    _finished.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle(VoiceMessage v) async {
    final store = StoreScope.of(context);
    final wasPlaying = _playing == v.id;
    await _player.stop();
    if (!mounted) return;
    setState(() => _playing = null);
    if (wasPlaying) return;

    setState(() => _loading = v.id);
    await attempt(context, () async {
      try {
        final file = File('${(await getTemporaryDirectory()).path}/voice-${v.id}.amr');
        await file.writeAsBytes(await store.voice(v.id));
        await _player.play(DeviceFileSource(file.path, mimeType: 'audio/amr'));
      } on ApiException {
        rethrow;
      } on Exception catch (e) {
        debugPrint('Voice message ${v.id}: $e');
        throw const ApiException('playback');
      }
      if (mounted) setState(() => _playing = v.id);
      unawaited(store.markHeard(v.id));
      return null;
    });
    if (mounted) setState(() => _loading = null);
  }

  @override
  Widget build(BuildContext context) {
    final watch = StoreScope.of(context).watch;
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context)('voiceTitle'))),
      body: watch == null ? null : _list(context, watch),
    );
  }

  Widget _list(BuildContext context, Watch watch) {
    final s = S.of(context);
    final messages = watch.voice;
    if (messages.isEmpty) return Empty(icon: Icons.mic_none, title: s('noVoice'), help: s('noVoiceHelp'));
    return RefreshIndicator(
      onRefresh: StoreScope.of(context).refresh,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: messages.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final v = messages[i];
          final playing = _playing == v.id;
          return Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              onTap: _loading == null ? () => _toggle(v) : null,
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: v.heard && !playing ? Brand.mint : Brand.orange,
                foregroundColor: v.heard && !playing ? Brand.teal : Colors.white,
                child: _loading == v.id
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Brand.teal),
                      )
                    : Icon(playing ? Icons.stop : Icons.play_arrow, size: 28),
              ),
              title: Text(
                s(playing ? 'playing' : 'voiceFrom', playing ? null : watch.name),
                style: TextStyle(fontWeight: v.heard ? FontWeight.w500 : FontWeight.w700),
              ),
              subtitle: Text(s.ago(v.at), style: captionStyle),
              trailing: v.seconds == null ? null : Text(_length(v.seconds!), style: captionStyle),
            ),
          );
        },
      ),
    );
  }

  static String _length(double seconds) {
    final t = seconds.round().clamp(1, 3599);
    return '\u2066${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}\u2069';
  }
}
