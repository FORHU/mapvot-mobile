// Short sound effects: soft clicks for taps, a pop for opening a headline or link, a tick
// for a vote, and beeps and chimes for recording and posting a voice. They are
// synthesised as tiny WAVs in memory, so there are no audio files to ship, and play on
// their own player so they never interrupt a voice clip.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

enum Sfx { tap, open, vote, recStart, recStop, posted, failed }

class Sounds {
  /// Tests turn this off: there is no audio plugin there.
  static bool enabled = true;

  AudioPlayer? _player;
  final Map<Sfx, String> _files = {};

  /// How long [Sfx.recStart] lasts, so recording can begin after it (not record it).
  static const startMs = 180;

  Future<void> play(Sfx s) async {
    if (!enabled) return;
    try {
      final p = _player ??= AudioPlayer();
      await p.setFilePath(_files[s] ??= await _write(s));
      await p.setVolume(0.6);
      await p.play();
    } catch (_) {
      // a missing sound is never worth an error
    }
  }

  void dispose() => _player?.dispose();

  /// Writes the sound to the app's temp folder once per run.
  static Future<String> _write(Sfx s) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}${Platform.pathSeparator}mapvot-sfx-${s.name}.wav');
    await f.writeAsBytes(_make(s), flush: true);
    return f.path;
  }

  static Uint8List _make(Sfx s) => switch (s) {
    // a very short soft click: picking a country, selecting a link
    Sfx.tap => _wav([(1200, 22)], gain: 0.35),
    // a quick rising pop: opening a headline, going into a link's links
    Sfx.open => _wav([(523, 45), (784, 70)], gain: 0.4),
    // a light tick: giving a mark
    Sfx.vote => _wav([(1568, 35), (2093, 45)], gain: 0.3),
    // two quick notes up: "recording"
    Sfx.recStart => _wav([(660, 80), (990, 100)]),
    // two quick notes down: "stopped"
    Sfx.recStop => _wav([(880, 80), (587, 110)]),
    // a little rising arpeggio: "posted"
    Sfx.posted => _wav([(784, 90), (988, 90), (1319, 220)]),
    // one low note: "didn't upload"
    Sfx.failed => _wav([(311, 120), (233, 200)]),
  };

  /// Mono 16-bit PCM at 22.05 kHz: each (Hz, ms) note a sine with a soft attack and decay.
  static Uint8List _wav(List<(double, int)> notes, {double gain = 0.5}) {
    const rate = 22050;
    final samples = <int>[];
    for (final (hz, ms) in notes) {
      final n = rate * ms ~/ 1000;
      for (var i = 0; i < n; i++) {
        final t = i / rate;
        final env = math.min(1.0, i / (rate * 0.008)) * math.pow(1 - i / n, 1.6);
        // a touch of the octave above makes it chime instead of buzz
        final v = math.sin(2 * math.pi * hz * t) * 0.8 + math.sin(4 * math.pi * hz * t) * 0.2;
        samples.add((v * env * gain * 32767).round());
      }
    }
    final data = samples.length * 2;
    final b = ByteData(44 + data);
    void str(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        b.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    b.setUint32(4, 36 + data, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little); // PCM
    b.setUint16(22, 1, Endian.little); // mono
    b.setUint32(24, rate, Endian.little);
    b.setUint32(28, rate * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    str(36, 'data');
    b.setUint32(40, data, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      b.setInt16(44 + i * 2, samples[i], Endian.little);
    }
    return b.buffer.asUint8List();
  }
}
