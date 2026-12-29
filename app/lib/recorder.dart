import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'api.dart';

/// Records a short message and makes it as clear as the watch's small speaker allows.
class Recorder {
  static const _channel = MethodChannel('awnak/recorder');
  static const maxLength = Duration(seconds: 10);

  Future<void> start() => _run(() => _channel.invokeMethod<void>('start'));

  /// The finished message as an AMR file.
  Future<Uint8List> stop() => _run(() async {
    final raw = (await _channel.invokeMethod<Uint8List>('stop'))!;
    final clean = polish(Int16List.view(Uint8List.fromList(raw).buffer, 0, raw.length ~/ 2));
    return (await _channel.invokeMethod<Uint8List>('encode', clean.buffer.asUint8List()))!;
  });

  Future<void> cancel() => _run(() => _channel.invokeMethod<void>('stop'));

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PlatformException catch (e) {
      throw ApiException(e.code == 'denied' ? 'no_microphone' : 'recording_failed');
    } on MissingPluginException {
      throw const ApiException('recording_failed');
    }
  }
}

const _rate = 8000;
const _frame = _rate ~/ 50;

/// Cuts the silence at both ends, removes rumble, lifts the sounds that make
/// words clear, and brings quiet and loud recordings to the same level without
/// distortion.
Int16List polish(Int16List pcm) {
  var sound = [for (final v in pcm) v / 32768];
  sound = _filter(sound, _highPass(200));
  sound = _filter(sound, _peak(2500, 3));

  final levels = [
    for (var i = 0; i + _frame <= sound.length; i += _frame)
      sqrt(sound.skip(i).take(_frame).fold(0.0, (sum, v) => sum + v * v) / _frame),
  ];
  final sorted = [...levels]..sort();
  final loud = sorted.isEmpty ? 0.0 : sorted[sorted.length * 9 ~/ 10];
  if (loud < 0.003) throw const ApiException('empty_recording');
  bool speech(double level) => level > loud / 12;
  final first = max(0, levels.indexWhere(speech) - 4) * _frame;
  final last = min(levels.length, levels.lastIndexWhere(speech) + 8) * _frame;

  final gain = min(0.18 / loud, 12);
  double limit(double v) => v.abs() <= 0.5 ? v : v.sign * (0.5 + 0.2 * _tanh((v.abs() - 0.5) / 0.2));
  // A speaker that is waking up swallows the first sound, so silence comes first.
  final lead = _rate * 3 ~/ 10;
  final out = Int16List(lead + last - first);
  for (var i = first; i < last; i++) {
    out[lead + i - first] = (limit(sound[i] * gain) * 32767).round();
  }
  return out;
}

double _tanh(double x) => 1 - 2 / (exp(2 * x) + 1);

typedef _Biquad = (double b0, double b1, double b2, double a1, double a2);

_Biquad _highPass(double hz) {
  final w = 2 * pi * hz / _rate, c = cos(w), alpha = sin(w) / sqrt2, a0 = 1 + alpha;
  return ((1 + c) / 2 / a0, -(1 + c) / a0, (1 + c) / 2 / a0, -2 * c / a0, (1 - alpha) / a0);
}

_Biquad _peak(double hz, double db) {
  final w = 2 * pi * hz / _rate, a = pow(10, db / 40), alpha = sin(w) / 2, a0 = 1 + alpha / a;
  return ((1 + alpha * a) / a0, -2 * cos(w) / a0, (1 - alpha * a) / a0, -2 * cos(w) / a0, (1 - alpha / a) / a0);
}

List<double> _filter(List<double> input, _Biquad f) {
  final (b0, b1, b2, a1, a2) = f;
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
  return [
    for (final x in input)
      () {
        final y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
        x2 = x1;
        x1 = x;
        y2 = y1;
        return y1 = y;
      }(),
  ];
}
