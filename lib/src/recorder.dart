// Records up to 20 seconds from the microphone into a temp .m4a (AAC in MP4) on this
// device; VoiceFlow decides whether to publish it. Microphone failures stop recording.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

const maxMs = 20000;

class Recording {
  Recording(this.ms, [this.path]);
  final int ms;

  /// Audio file, or null when no microphone was available.
  final String? path;
}

class Recorder extends ChangeNotifier {
  Recorder(this.onDone);

  final void Function(Recording) onDone;

  /// Tests turn this off: there is no microphone plugin there, so every take is simulated.
  @visibleForTesting
  static bool useMic = true;

  // Created on first use, so a screen that never records never touches the plugin.
  AudioRecorder? _recorder;
  AudioRecorder get _rec => _recorder ??= AudioRecorder();

  bool recording = false;
  bool simulated = false;

  /// True while the system's microphone permission prompt is open.
  bool asking = false;
  int left = maxMs;

  /// 26 bar heights (0..1) from the live mic level, or null when there's no mic.
  List<double>? levels;

  bool _done = true;
  bool _usingMic = false;
  final _sw = Stopwatch();
  Timer? _timer;
  StreamSubscription<Amplitude>? _amp;
  bool _disposed = false;

  Future<void> start() async {
    if (!_done) return;
    _done = false;
    _usingMic = false;
    asking = true;
    _notify();
    try {
      if (useMic && await _rec.hasPermission()) {
        final dir = await getTemporaryDirectory();
        final path = '${dir.path}${Platform.pathSeparator}mapvot-${DateTime.now().millisecondsSinceEpoch}.m4a';
        // 48 kbps mono: ~120 KB per 20 s, well under the API's 400 KB upload cap.
        await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, numChannels: 1, bitRate: 48000), path: path);
        _usingMic = true;
        final hist = List<double>.filled(26, 0.18);
        _amp = _rec.onAmplitudeChanged(const Duration(milliseconds: 80)).listen((a) {
          // dBFS: about -45 is quiet room, 0 is clipping.
          final v = ((a.current + 45) / 45).clamp(0.0, 1.0);
          hist
            ..removeAt(0)
            ..add(0.18 + v * 0.82);
          levels = List.of(hist);
        });
      }
    } catch (_) {}
    if (useMic && !_usingMic) {
      asking = false;
      _done = true;
      await _cleanup();
      _notify();
      throw StateError('Microphone unavailable');
    }
    asking = false;
    if (_done) {
      await _cleanup();
      return;
    }
    simulated = !_usingMic;
    levels = null;
    recording = true;
    left = maxMs;
    _sw
      ..reset()
      ..start();
    _timer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      left = math.max(0, maxMs - _sw.elapsedMilliseconds);
      _notify();
      if (left <= 0) stop();
    });
    _notify();
  }

  Future<void> stop() async {
    if (_done) return;
    _done = true;
    final ms = math.min(maxMs, _sw.elapsedMilliseconds);
    recording = false;
    _notify();
    String? path;
    if (_usingMic) {
      try {
        path = await _rec.stop();
      } catch (_) {}
    }
    await _cleanup();
    onDone(Recording(ms, path));
  }

  Future<void> cancel() async {
    _done = true;
    recording = false;
    try {
      final r = _recorder;
      if (r != null && await r.isRecording()) await r.cancel();
    } catch (_) {}
    await _cleanup();
    _notify();
  }

  Future<void> _cleanup() async {
    _timer?.cancel();
    _timer = null;
    _sw.stop();
    await _amp?.cancel();
    _amp = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    cancel().whenComplete(() => _recorder?.dispose());
    super.dispose();
  }
}
