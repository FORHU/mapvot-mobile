// API shapes from mapvot-api (GET /api/clusters) and the Story view model built from them.

import 'dart:math' as math;
import 'dart:ui' show Color;

const categories = ['Political', 'Economic', 'Social'];

class Article {
  Article({
    required this.id,
    required this.title,
    required this.publisher,
    required this.sourceUrl,
    required this.publishedAt,
    required this.initialSentiment,
  });

  final String id;
  final String title;
  final String publisher;
  final String sourceUrl;
  final DateTime publishedAt;
  final double initialSentiment;

  factory Article.fromJson(Map<String, dynamic> j) => Article(
    id: j['id'] as String,
    title: (j['title'] as String?) ?? '',
    publisher: (j['publisher'] as String?) ?? '',
    sourceUrl: (j['sourceUrl'] as String?) ?? '',
    publishedAt: DateTime.tryParse(j['publishedAt'] as String? ?? '') ?? DateTime.now(),
    initialSentiment: _num(j['initialSentiment']),
  );
}

const indicatorKeys = ['mis', 'bias', 'lie', 'trust', 'acc', 'rec'];

class RatingSummary {
  RatingSummary(this.total, this.counts);

  /// Readers who rated the story.
  final int total;

  /// Readers who picked each indicator; each reader picks two.
  final Map<String, int> counts;

  static RatingSummary? fromJson(Object? j) {
    if (j is! Map) return null;
    final c = (j['counts'] as Map?) ?? const {};
    return RatingSummary(_num(j['total']).round(), {for (final k in indicatorKeys) k: _num(c[k]).round()});
  }
}

class Cycle {
  Cycle({required this.phase, required this.startsAt, required this.endsAt});

  final String phase;
  final DateTime startsAt;
  final DateTime endsAt;

  bool get shock => phase == 'SHOCK_0_6H';

  static Cycle? fromJson(Object? j) {
    if (j is! Map) return null;
    final s = DateTime.tryParse(j['startsAt'] as String? ?? '');
    final e = DateTime.tryParse(j['endsAt'] as String? ?? '');
    if (s == null || e == null) return null;
    return Cycle(phase: j['phase'] as String? ?? '', startsAt: s, endsAt: e);
  }
}

class Story {
  Story({
    required this.id,
    required this.title,
    required this.summary,
    required this.cat,
    required this.city,
    required this.cc,
    required this.lat,
    required this.lng,
    required this.sent,
    required this.sentStart,
    required this.n,
    required this.outlets,
    required this.firstAt,
    required this.updatedAt,
    DateTime? postedAt,
    required this.imageUrl,
    required this.articles,
    required this.ratings,
  }) : postedAt = postedAt ?? firstAt;

  final String id;
  final String title;
  final String summary;
  final String cat;
  final String city;
  final String cc;
  final double lat;
  final double lng;

  /// -1 .. 1
  final double sent;

  /// Sentiment of the earliest article, used by the replay to show the shift.
  final double sentStart;
  final int n;
  final int outlets;
  final DateTime firstAt;
  final DateTime updatedAt;

  /// When the Grok bot posted the headline, which starts its 12-hour cycle.
  final DateTime postedAt;
  final String? imageUrl;

  /// Newest first.
  final List<Article> articles;

  /// Reader ratings from mapvot-api; null when the API doesn't send them.
  final RatingSummary? ratings;

  Story withRatings(RatingSummary r) => Story(
    id: id,
    title: title,
    summary: summary,
    cat: cat,
    city: city,
    cc: cc,
    lat: lat,
    lng: lng,
    sent: sent,
    sentStart: sentStart,
    n: n,
    outlets: outlets,
    firstAt: firstAt,
    updatedAt: updatedAt,
    postedAt: postedAt,
    imageUrl: imageUrl,
    articles: articles,
    ratings: r,
  );

  factory Story.fromCluster(Map<String, dynamic> c) {
    final arts = ((c['articles'] as List?) ?? const []).whereType<Map<String, dynamic>>().map(Article.fromJson).toList()
      ..sort((a, b) => a.publishedAt.compareTo(b.publishedAt));
    final first = arts.isEmpty ? null : arts.first;
    final sent = _clamp(_num(c['sentimentScore']));
    final created = DateTime.tryParse(c['createdAt'] as String? ?? '') ?? DateTime.now();
    return Story(
      id: c['id'] as String,
      title: (c['l1Theme'] as String?) ?? '',
      summary: (c['aiSummary'] as String?) ?? '',
      cat: (c['l2Category'] as String?) ?? 'Social',
      city: (c['city'] as String?) ?? '',
      cc: (c['countryCode'] as String?) ?? '',
      lat: _num(c['lat']),
      lng: _num(c['lng']),
      sent: sent,
      sentStart: first == null ? sent : _clamp(first.initialSentiment),
      n: math.max(1, math.max(_num(c['articleCount']).round(), arts.length)),
      outlets: math.max(1, arts.map((a) => a.publisher).toSet().length),
      firstAt: first?.publishedAt ?? created,
      updatedAt: DateTime.tryParse(c['updatedAt'] as String? ?? '') ?? created,
      postedAt: created,
      imageUrl: c['imageUrl'] as String?,
      articles: arts.reversed.toList(),
      ratings: RatingSummary.fromJson(c['ratings']),
    );
  }

  double get heat => n * (0.6 + sent.abs());
}

/// Hottest first: volume, then how strong the mood is, then recency.
int byHeat(Story a, Story b) {
  final d = b.heat.compareTo(a.heat);
  return d != 0 ? d : b.updatedAt.compareTo(a.updatedAt);
}

double _num(Object? v) {
  final d = v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
  return d.isFinite ? d : 0;
}

double _clamp(double v) => v.clamp(-1.0, 1.0);

/* ---------------- mood colours and formatting ---------------- */

/// Tense red → mixed light blue → hopeful teal.
Color sentColor(double s) {
  const neg = [230, 57, 70];
  const mid = [168, 218, 220];
  const pos = [15, 139, 141];
  final b = s < 0 ? neg : pos;
  final k = math.min(1.0, s.abs() * 1.4);
  int ch(int i) => (mid[i] + (b[i] - mid[i]) * k).round();
  return Color.fromARGB(255, ch(0), ch(1), ch(2));
}

String fmtS(double s) => '${s < 0 ? '−' : '+'}${s.abs().toStringAsFixed(2)}';

String moodWord(double s) {
  if (s <= -0.5) return 'Tense';
  if (s < -0.15) return 'Uneasy';
  if (s <= 0.15) return 'Mixed';
  if (s < 0.5) return 'Hopeful';
  return 'Upbeat';
}

String pad2(int n) => n.toString().padLeft(2, '0');

String clock(DateTime t) {
  final d = t.toLocal();
  return '${pad2(d.hour)}:${pad2(d.minute)}';
}

String mmss(int ms) {
  ms = math.max(0, ms);
  return '${pad2(ms ~/ 60000)}:${pad2((ms % 60000) ~/ 1000)}';
}

String hm(int ms) {
  ms = math.max(0, ms);
  return '${ms ~/ 3600000}h ${pad2((ms % 3600000) ~/ 60000)}m';
}

String minsAgo(DateTime t, DateTime now) {
  final m = math.max(0, now.difference(t).inMinutes);
  if (m < 1) return 'just now';
  if (m < 60) return '$m min ago';
  final h = m ~/ 60;
  return h < 24 ? '$h h ago' : '${h ~/ 24} d ago';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String dayMonth(DateTime t) {
  final d = t.toLocal();
  return '${d.day} ${_months[d.month - 1]}';
}

class CycleInfo {
  CycleInfo(this.shock, this.pct, this.reset);
  final bool shock;

  /// 0..100 through the 12-hour cycle
  final double pct;
  final String reset;
}

CycleInfo? cycleInfo(Cycle? c, DateTime now) {
  if (c == null) return null;
  final total = c.endsAt.difference(c.startsAt).inMilliseconds;
  final pct = total <= 0 ? 0.0 : (now.difference(c.startsAt).inMilliseconds / total * 100).clamp(0.0, 100.0);
  return CycleInfo(c.shock, pct, hm(c.endsAt.difference(now).inMilliseconds));
}

/// Name and rough centre for every country the app can open on.
const countries = <String, (String, double, double)>{
  'AR': ('Argentina', -38.4, -63.6),
  'AU': ('Australia', -25.3, 133.8),
  'BR': ('Brazil', -10.8, -52.9),
  'CA': ('Canada', 56, -106),
  'CN': ('China', 35.9, 104.2),
  'EG': ('Egypt', 26.8, 30.8),
  'FR': ('France', 46.2, 2.2),
  'DE': ('Germany', 51.2, 10.4),
  'IN': ('India', 22.5, 79),
  'ID': ('Indonesia', -2.5, 117.9),
  'IT': ('Italy', 41.9, 12.6),
  'JP': ('Japan', 36.2, 138.3),
  'KE': ('Kenya', 0.2, 37.9),
  'MX': ('Mexico', 23.6, -102.5),
  'NG': ('Nigeria', 9.08, 8.68),
  'PH': ('Philippines', 12.9, 121.8),
  'RU': ('Russia', 61.5, 105.3),
  'KR': ('South Korea', 36.5, 127.8),
  'ZA': ('South Africa', -30.6, 22.9),
  'ES': ('Spain', 40.4, -3.7),
  'TW': ('Taiwan', 23.7, 121),
  'UA': ('Ukraine', 48.4, 31.2),
  'GB': ('United Kingdom', 54, -2),
  'US': ('United States', 39.5, -98.4),
};

String countryName(String cc) => countries[cc]?.$1 ?? cc;

final countryOptions = countries.entries.toList()..sort((a, b) => a.value.$1.compareTo(b.value.$1));
