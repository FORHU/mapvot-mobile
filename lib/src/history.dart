// History of a headline, per 12-hour cycle and per country, and a country's month of
// headlines. Earlier cycles and months are sample data until mapvot-api keeps them.

import 'dart:math' as math;
import 'dart:ui' show Color;

import 'app_state.dart';
import 'links.dart';
import 'models.dart';
import 'sample.dart' show seeded;

/// A category on the history map: a [Mark] (votes), a [Side] (claims) or an emotion name (voices).
Color layerColor(Object k) => switch (k) {
  Mark m => m.color,
  Side s => s.color,
  String e => emotions[e] ?? noVoteColor,
  _ => noVoteColor,
};

String layerName(Object k) => switch (k) {
  Mark m => m.word,
  Side s => s.word,
  String e => e,
  _ => '$k',
};

/// The categories of a layer, in display order.
List<Object> layerKeys(HLayer l) => switch (l) {
  HLayer.votes => Mark.values,
  HLayer.claims => Side.values,
  HLayer.voices => emotions.keys.toList(),
};

/// One cycle's totals for a layer, by category.
Map<Object, int> layerMix(CycleStat c, HLayer l) => switch (l) {
  HLayer.votes => {for (final m in Mark.values) m: c.votes[m] ?? 0},
  HLayer.claims => {Side.against: c.against, Side.support: c.support},
  HLayer.voices => {for (final e in emotions.keys) e: c.emo[e] ?? 0},
};

int layerActivity(CycleStat c, HLayer l) => switch (l) {
  HLayer.votes => c.voteTotal,
  HLayer.claims => c.nodes.length,
  HLayer.voices => c.emoTotal,
};

/// Each country's share of one cycle of a headline, by category of [l]. Votes are split
/// over the countries people joined from; claims count where each source was published;
/// voices count where each speaker is.
Map<String, Map<Object, double>> countryAgg(AppState app, Story s, LinkNode root, int cyc, HLayer l) {
  final c = app.cycleOf(root, cyc);
  final out = <String, Map<Object, double>>{};
  void add(String cc, Object k, double v) {
    if (!countries.containsKey(cc) || v <= 0) return;
    final o = out.putIfAbsent(cc, () => {});
    o[k] = (o[k] ?? 0) + v;
  }

  switch (l) {
    case HLayer.votes:
      for (final (cc, share) in partsOf(s, root.all.expand(app.clipsOn))) {
        final r = seeded('${s.id}$cc$cyc');
        for (final m in Mark.values) {
          add(cc, m, (c.votes[m] ?? 0) * share * (0.6 + r() * 0.8));
        }
      }
    case HLayer.claims:
      for (final x in c.nodes) {
        add(x.n.from.isEmpty ? s.cc : x.n.from, x.n.side, 1);
      }
    case HLayer.voices:
      final all = root.all.expand(app.clipsOn).toList();
      final f = c.emoTotal / math.max(1, all.length);
      for (final v in all) {
        add(v.cc, v.emo, f);
      }
  }
  return out;
}

/// When cycle [c] started: cycles run back from the current one in 12-hour steps.
DateTime cycleStart(AppState app, int c) => (app.cycle?.startsAt ?? app.now).subtract(Duration(hours: 12 * (cycles - 1 - c)));

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _dayWord(DateTime t, DateTime now) {
  final a = DateTime(now.year, now.month, now.day), b = DateTime(t.year, t.month, t.day);
  final d = a.difference(b).inDays;
  return d <= 0
      ? 'Today'
      : d == 1
      ? 'Yesterday'
      : _days[t.weekday - 1];
}

String cycleLabel(AppState app, int c) {
  if (c == cycles - 1) return 'This cycle';
  final t = cycleStart(app, c).toLocal();
  return '${_dayWord(t, app.now)} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// Under the scrubber: the day under each morning cycle, a dot under each evening one.
String cycleShort(AppState app, int c) {
  if (c == cycles - 1) return 'Now';
  final t = cycleStart(app, c).toLocal();
  if (t.hour >= 12) return '·';
  final w = _dayWord(t, app.now);
  return w == 'Yesterday' ? 'Yday' : w;
}

/// A country's headlines this month: its live ones, then earlier waves (sample).
List<MonthRow> monthOf(AppState app, String cc) {
  final today = app.now.day;
  final out = <MonthRow>[];
  final live = app.ofCountry(cc);
  for (final s in live) {
    final root = app.tree(s.id);
    final len = math.min(daysRunning(s, app.now), today);
    final c = root == null ? null : app.cycleOf(root, cycles - 1);
    out.add(MonthRow(s.id, s.title, today - len + 1, len, true, math.max(s.n * 20, (c?.voteTotal ?? 0) + (c?.emoTotal ?? 0)), c?.votes ?? const {}));
  }
  for (var i = 0; i < math.min(2, live.length); i++) {
    final s = live[i];
    final len = 2 + i;
    final start = math.max(1, math.min(4 + i * 8, today - len - daysRunning(s, app.now)));
    if (start + len > today) continue;
    out.add(MonthRow('p$i', '${s.title} (first wave)', start, len, false, s.n * 9, pastVotes('$cc$i', s.sent)));
  }
  return out..sort((a, b) => b.start.compareTo(a.start));
}

int daysInMonth(DateTime t) => DateTime(t.year, t.month + 1, 0).day;

const monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
