// History views use saved cycle and country totals from mapvot-api.
import 'dart:ui' show Color;
import 'app_state.dart';
import 'history_data.dart';
import 'links.dart';
import 'models.dart';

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
List<Object> layerKeys(HLayer l) => switch (l) {
  HLayer.votes => Mark.values,
  HLayer.claims => Side.values,
  HLayer.voices => emotions.keys.toList(),
};
Map<Object, int> layerMix(CycleStat c, HLayer l) => switch (l) {
  HLayer.votes => {for (final m in Mark.values) m: c.votes[m] ?? 0},
  HLayer.claims => {Side.against: c.against, Side.support: c.support},
  HLayer.voices => {for (final e in emotions.keys) e: c.emo[e] ?? 0},
};
int layerActivity(CycleStat c, HLayer l) => switch (l) {
  HLayer.votes => c.voteTotal,
  HLayer.claims => c.claimTotal,
  HLayer.voices => c.emoTotal,
};

Map<String, Map<Object, double>> countryAgg(AppState app, Story s, LinkNode root, int cyc, HLayer l) {
  final saved = app.cycleOf(root, cyc);
  if (saved == null || app.historyErrors.contains(s.id)) return {};
  final key = switch (l) {
    HLayer.votes => 'marks',
    HLayer.claims => 'claims',
    HLayer.voices => 'feelings',
  };
  final rows = saved.byCountry[key] as Map<String, dynamic>;
  return {
    for (final country in rows.entries)
      country.key: {
        for (final category in layerKeys(l))
          category:
              ((country.value as Map)[switch (category) {
                            Mark m => markKey(m),
                            Side side => side.name,
                            _ => category,
                          }]
                          as num? ??
                      0)
                  .toDouble(),
      },
  };
}

DateTime cycleStart(AppState app, int c) => app.histories[app.storyId]![c].startsAt;
String cycleLabel(AppState app, int c) {
  final saved = app.histories[app.storyId]![c];
  if (saved.clusterId == app.storyId) return 'This cycle';
  final t = saved.startsAt.toLocal();
  return '${t.month}/${t.day} ${t.hour.toString().padLeft(2, '0')}:00';
}

String cycleShort(AppState app, int c) {
  if (app.histories[app.storyId]![c].clusterId == app.storyId) return 'Now';
  final t = cycleStart(app, c).toLocal();
  return '${t.month}/${t.day}';
}

List<MonthRow> monthOf(AppState app, String cc) => app.months[cc] ?? const [];
