// SAMPLE DATA. mapvot-api has no endpoints yet for voices or vote origins (and older
// APIs send no reader ratings). Everything here is generated per story from a seeded
// hash, so it stays stable between refreshes, and the UI marks it with a "Sample" tag.
// Same generator as mapvot-web, so both apps show the same sample numbers.

import 'dart:math' as math;
import 'dart:ui' show Color;

import 'icons.dart';
import 'models.dart';

class Indicator {
  const Indicator(this.k, this.t, this.d, this.c, this.i);
  final String k;
  final String t;
  final String d;
  final Color c;
  final Ic i;
}

const indNeg = [
  Indicator('mis', 'Misinformation', 'Honest mistake. Shrinks the story on the map.', Color(0xFFD9A21B), Ic.alert),
  Indicator('bias', 'Bias', "Selective framing. Pushes it to the map's edge.", Color(0xFFE9792F), Ic.scale),
  Indicator('lie', 'Lie', 'Clear fabrication. Needs a source as proof.', Color(0xFFE0403A), Ic.x),
];
const indPos = [
  Indicator('trust', 'Trustworthy', "Clear sources. Thickens the story's border.", Color(0xFF3E8EF7), Ic.shield),
  Indicator('acc', 'Accurate', 'Holds up to fact-checks. Moves it to the centre.', Color(0xFF1FA97C), Ic.check),
  Indicator('rec', 'Recommended', "Worth everyone's time. Can become a Golden node.", Color(0xFF0B8A8F), Ic.star),
];
const allInd = [...indNeg, ...indPos];

const emo = <String, Color>{
  'Angry': Color(0xFFE8553A),
  'Frustrated': Color(0xFFE9792F),
  'Worried': Color(0xFFD9A21B),
  'Hopeful': Color(0xFF1FA97C),
  'Relieved': Color(0xFF3E8EF7),
};

class Voice {
  Voice({
    required this.id,
    required this.storyId,
    required this.cc,
    required this.emo,
    required this.dur,
    required this.exp,
    required this.cap,
    required this.picks,
    this.path,
    this.url,
    this.mine = false,
  });

  final String id;
  final String storyId;
  final String cc;
  final String emo;

  /// seconds
  final int dur;

  /// When the clip deletes itself.
  final DateTime exp;
  final String cap;
  final List<String> picks;

  /// Local audio file; only set for the viewer's own recording.
  final String? path;

  /// Streamable audio for a public clip from mapvot-api.
  final String? url;
  final bool mine;
}

/// FNV-1a seed + xorshift, so the same story always gets the same sample numbers.
double Function() seeded(String str) {
  const mask = 0xFFFFFFFF;
  var h = 2166136261;
  for (final c in str.codeUnits) {
    h ^= c;
    h = (h * 16777619) & mask;
  }
  return () {
    h = (h ^ (h << 13)) & mask;
    h ^= h >> 17;
    h = (h ^ (h << 5)) & mask;
    return (h % 10000) / 10000;
  };
}

class IndPct {
  IndPct(this.ind, this.pct);
  final Indicator ind;
  final int pct;
}

List<IndPct> sampleIndicators(Story st, [List<String> extra = const []]) {
  final r = seeded('${st.id}i');
  final p = (st.sent + 1) / 2;
  final w = <String, double>{
    'mis': (1 - p) * 0.8 + r() * 0.3,
    'bias': 0.35 + r() * 0.5,
    'lie': (1 - p) * 0.45 + r() * 0.12,
    'trust': p * 0.9 + r() * 0.3,
    'acc': p * 0.8 + r() * 0.3,
    'rec': p * 0.55 + r() * 0.2,
  };
  for (final k in extra) {
    w[k] = (w[k] ?? 0) + 0.08;
  }
  final tot = w.values.fold<double>(0, (a, b) => a + b);
  return [for (final x in allInd) IndPct(x, math.min(96, (w[x.k]! / tot * 200).round()))];
}

class Origin {
  Origin(this.cc, this.p, [this.s]);
  final String cc;
  int p;
  final Story? s;
}

/// Share of votes per country, home country first, drawn from other stories' locations.
List<Origin> origins(Story st, List<Story> all) {
  final r = seeded('${st.id}o');
  final home = (38 + r() * 22).round();
  final seen = {st.cc};
  final others = <Story>[];
  final shuffled = [...all]..sort((a, b) => seeded(st.id + a.id)().compareTo(seeded(st.id + b.id)()));
  for (final o in shuffled) {
    if (seen.contains(o.cc)) continue;
    seen.add(o.cc);
    others.add(o);
    if (others.length == 3) break;
  }
  var left = 100 - home - 8;
  final out = [Origin(st.cc, home, st)];
  for (var i = 0; i < others.length; i++) {
    final v = i < others.length - 1 ? (left * (0.45 + r() * 0.15)).round() : left;
    left -= v;
    out.add(Origin(others[i].cc, v, others[i]));
  }
  if (others.isEmpty) out[0].p += left;
  out.add(Origin('···', 8));
  return out;
}

// Neutral captions: they have to make sense next to any headline.
const _caps = [
  ('Worried', 'I keep reading about this and nobody is saying what happens next for ordinary people.'),
  ('Frustrated', 'Same story every few months. The coverage changes, the outcome never does.'),
  ('Hopeful', 'If this goes the way they say it will, it could actually help. Big if.'),
  ('Angry', 'Nobody asked the people who live with the consequences. Again.'),
  ('Relieved', 'Honestly better news than I expected this morning.'),
  ('Worried', "My family is right in the middle of this. We're waiting to see."),
  ('Hopeful', 'First time in a while a headline made me feel something other than tired.'),
  ('Frustrated', 'Half the reports leave out the part that matters most.'),
  ('Angry', "The numbers in these articles don't match what we see on the ground."),
  ('Relieved', 'Good to see someone finally explaining this clearly.'),
];

/// Sample clips for the top stories. [base] should be rounded (to 10 minutes) so the
/// clips don't regenerate, and reset their countdowns, on every tick.
List<Voice> sampleVoices(List<Story> stories, DateTime base) {
  final out = <Voice>[];
  for (final st in stories.take(8)) {
    final r = seeded('${st.id}v');
    final count = 1 + (r() * 3).floor();
    for (var i = 0; i < count; i++) {
      final (e, cap) = _caps[(r() * _caps.length).floor()];
      final picks = [indNeg[(r() * 2).floor()].k, indPos[(r() * 3).floor()].k];
      out.add(
        Voice(
          id: '${st.id}-$i',
          storyId: st.id,
          cc: i == 0 ? st.cc : stories[(r() * stories.length).floor()].cc,
          emo: e,
          dur: 8 + (r() * 13).floor(),
          exp: base.add(Duration(milliseconds: ((8 + r() * 21) * 60000).round())),
          cap: cap,
          picks: picks,
        ),
      );
    }
  }
  return out;
}

/// Waveform bar heights for a clip, 0..1.
List<double> bars(String id, [int n = 30]) {
  final r = seeded('${id}w');
  return List.generate(n, (_) => (18 + r() * 82).round() / 100);
}
