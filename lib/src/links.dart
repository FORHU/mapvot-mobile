// The mind map behind a headline: claims (linked sources) hang off the headline or off
// another claim, each on the Against or Support side. People give each claim one of seven
// statuses and can hang 20-second voices on it. Headlines themselves take no votes or voices.
//
// mapvot-api has no claims yet. A story's real articles become its first Support claims;
// claims the reader adds, their marks, reports and +1s are kept on this phone (LinkStore).
// Other people's counts, reports, emotions and voices are generated per claim from a seeded
// hash, tagged "Sample".

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'models.dart';
import 'sample.dart' show seeded;

/* ---------------- emotions ---------------- */

/// The six feelings a voice can carry, in display order.
const emotions = <String, Color>{
  'Angry': Color(0xFFE8553A),
  'Sad': Color(0xFF4A78D4),
  'Frustrated': Color(0xFFD6336C),
  'Overwhelmed': Color(0xFF8B5CF6),
  'Hopeful': Color(0xFF1FA97C),
  'Happy': Color(0xFFE2AE2A),
};

/// mapvot-api accepts Angry, Frustrated, Worried, Hopeful and Relieved; the three newer
/// feelings travel as their nearest one until it accepts all six.
String toApiEmotion(String e) => switch (e) {
  'Sad' || 'Overwhelmed' => 'Worried',
  'Happy' => 'Relieved',
  _ => e,
};

String fromApiEmotion(String e) => switch (e) {
  'Worried' => 'Sad',
  'Relieved' => 'Happy',
  _ => emotions.containsKey(e) ? e : 'Sad',
};

/* ---------------- statuses ---------------- */

enum Mark {
  trust('Trust', 'Trust', Color(0xFF3E8EF7)),
  accurate('Accurate', 'Accurate', Color(0xFF1FA97C)),
  rec('Recommended', 'Recomm.', Color(0xFF8B6CF0)),
  misinfo('Misinformed', 'Misinf.', Color(0xFFC99A10)),
  bias('Bias', 'Bias', Color(0xFFE9792F)),
  lie('Lie', 'Lie', Color(0xFFE8553A)),

  /// Off-topic: the claim sinks below the others instead of being deleted.
  unrel('Not related', 'Not rel.', Color(0xFF8C969E));

  const Mark(this.word, this.short, this.color);
  final String word;
  final String short;
  final Color color;

  bool get doubt => this == misinfo || this == bias || this == lie;

  /// Λ: the claim holds up.
  bool get up => ups.contains(this);

  /// The six a voice can be tagged with (not "Not related").
  static const voice = [trust, accurate, rec, misinfo, bias, lie];

  /// v3.1 verdict: Λ holds up, V falls. "Not related" is in neither.
  static const ups = [trust, accurate, rec];
  static const downs = [misinfo, bias, lie];
}

const noVoteColor = Color(0xFF8C969E);

/// v3.1 verdict colours: teal for Λ holds up, slate for V falls.
const holdsUpColor = Color(0xFF0B6477);
const fallsColor = Color(0xFF5A6B78);

enum Side {
  against('Against', Color(0xFFEE4B33)),
  support('Support', Color(0xFF2F7FF0));

  const Side(this.word, this.color);
  final String word;
  final Color color;
}

enum Kind {
  news('News'),
  yt('YouTube'),
  tt('TikTok'),
  fb('Facebook'),
  x('X');

  const Kind(this.word);
  final String word;

  bool get video => this == yt || this == tt;
}

Kind kindOf(String url) {
  final u = url.toLowerCase();
  if (u.contains('tiktok')) return Kind.tt;
  if (RegExp(r'youtu\.?be').hasMatch(u)) return Kind.yt;
  if (RegExp(r'facebook|fb\.com').hasMatch(u)) return Kind.fb;
  if (RegExp(r'(^|//|\.)(x|twitter)\.com').hasMatch(u)) return Kind.x;
  return Kind.news;
}

/// Same link however it was pasted: no scheme, www, fragment, tracking params or trailing slash.
String normUrl(String u) => u
    .trim()
    .toLowerCase()
    .replaceFirst(RegExp(r'^https?://'), '')
    .replaceFirst(RegExp(r'^www\.'), '')
    .replaceFirst(RegExp(r'#.*$'), '')
    .replaceAllMapped(RegExp(r'([?&])(utm_[a-z]+|si|fbclid|igshid)=[^&]*&?'), (m) => m[1]!)
    .replaceFirst(RegExp(r'[?&]+$'), '')
    .replaceFirst(RegExp(r'/+$'), '');

/// A pasted link as a full URL, or null if it isn't one.
String? cleanUrl(String raw) {
  var u = raw.trim();
  if (u.isEmpty || u.contains(' ')) return null;
  if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(u)) u = 'https://$u';
  final p = Uri.tryParse(u);
  if (p == null || !p.host.contains('.') || p.host.startsWith('.') || p.host.endsWith('.')) return null;
  return u;
}

String hostOf(String url) => (Uri.tryParse(url)?.host ?? 'link').replaceFirst(RegExp(r'^www\.'), '');

/// Reports never delete anything: a claim with this many moves below the others,
/// a voice with [voiceReportLimit] drops to the bottom and fades.
const claimReportLimit = 10, voiceReportLimit = 3;

/// Voices per person per claim every 30 minutes; other claims count separately.
const voiceLimit = 5;

/* ---------------- claims ---------------- */

/// What happened on a claim in the last hour.
class Activity {
  const Activity(this.votes, this.voices, this.links);
  static const none = Activity(0, 0, 0);
  final int votes, voices, links;
}

final _eyeWords = RegExp(r'scene|footage|walkout|live thread|eyewitness', caseSensitive: false);

class LinkNode {
  LinkNode.root(Story s)
    : id = s.id,
      storyId = s.id,
      parent = null,
      kind = Kind.news,
      side = Side.support,
      outlet = '',
      title = s.title,
      url = '',
      from = s.cc,
      base = const {},
      byBase = 0,
      mine = false,
      sample = false;

  LinkNode({
    required this.id,
    required this.storyId,
    required LinkNode this.parent,
    required this.kind,
    required this.side,
    required this.outlet,
    required this.title,
    required this.url,
    required this.from,
    required this.base,
    this.byBase = 1,
    this.mine = false,
    this.sample = false,
  });

  final String id;
  final String storyId;
  final LinkNode? parent;
  final Kind kind;
  final Side side;
  final String outlet;
  final String title;
  final String url;

  /// Country the source was published in.
  final String from;

  /// Other people's marks (sample counts until the API stores them).
  final Map<Mark, int> base;

  /// People who linked it, before this reader's +1s.
  final int byBase;

  /// Linked by this reader.
  final bool mine;

  /// Its counts are generated samples.
  final bool sample;

  final List<LinkNode> kids = [];

  /// This reader's mark, and how many times they linked it again (+1 each).
  Mark? my;
  int plus = 0;

  /// Emotions of every voice ever recorded on it, kept after each voice is deleted (sample).
  Map<String, int> emoBase = const {};

  /// Votes, voices and claims in the last hour (sample).
  Activity hour = Activity.none;

  /// Climbing the trending list (sample).
  bool rising = false;

  /// Other people's reports (sample), and whether this reader reported it.
  int repBase = 0;
  bool myRep = false;

  bool get root => parent == null;
  int get by => byBase + plus;
  int get depth => parent == null ? 0 : parent!.depth + 1;

  int votes(Mark m) => (base[m] ?? 0) + (my == m ? 1 : 0);
  int get total => Mark.values.fold(0, (a, m) => a + votes(m));

  /// Votes saying it holds up (Λ) and votes saying it falls (V).
  int get upVotes => Mark.ups.fold(0, (a, m) => a + votes(m));
  int get downVotes => Mark.downs.fold(0, (a, m) => a + votes(m));

  Mark? get top {
    if (total == 0) return null;
    return Mark.values.reduce((a, b) => votes(b) > votes(a) ? b : a);
  }

  Color get color => top?.color ?? noVoteColor;

  /// Share of votes for [m] (default: the top mark), 0..100.
  int pct([Mark? m]) {
    final k = m ?? top;
    return total == 0 || k == null ? 0 : (votes(k) / total * 100).round();
  }

  int get topPct => pct();

  /// Marks from most to fewest votes.
  List<Mark> get ranked => [...Mark.values]..sort((a, b) => votes(b).compareTo(votes(a)));

  int get reports => repBase + (myRep ? 1 : 0);

  /// Reported too often or marked off-topic: it sinks below the other claims.
  bool get sunk => reports >= claimReportLimit || top == Mark.unrel;

  /// How hot it is right now, for the trending list.
  int get hot => hour.votes + hour.voices * 3 + hour.links * 8;

  bool get eye => !root && _eyeWords.hasMatch('$title $outlet');

  /// Video, post, article or eyewitness clip.
  String get media => eye
      ? 'Eyewitness'
      : kind.video
      ? 'Video'
      : kind == Kind.news
      ? 'Article'
      : 'Post';

  /// The big text on its thumbnail: the first words of its title.
  String get thumbText => title.replaceAll(RegExp(r'[“”".:]'), '').split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(4).join(' ');

  /// How much attention it has: votes, its own links and how many people linked it.
  double get weight => total + kids.length * 15.0 + by * 8.0;

  /// Bigger with votes and links; bias and misinformation shrink a card, a lie shrinks it most.
  double get scale {
    var k = 0.86 + math.min(0.3, math.log(weight + 1) / math.ln10 * 0.11);
    final t = top;
    if (t == Mark.misinfo || t == Mark.bias) k -= 0.08;
    if (t == Mark.lie) k -= 0.12;
    if (t == Mark.rec) k += 0.04;
    return k.clamp(0.78, 1.18);
  }

  Iterable<LinkNode> get all sync* {
    yield this;
    for (final k in kids) {
      yield* k.all;
    }
  }

  LinkNode? find(String id) {
    for (final n in all) {
      if (n.id == id) return n;
    }
    return null;
  }

  /// From the headline down to this link.
  List<LinkNode> get path {
    final out = <LinkNode>[];
    for (LinkNode? n = this; n != null; n = n.parent) {
      out.insert(0, n);
    }
    return out;
  }
}

class SideCount {
  SideCount(this.support, this.against);
  final int support, against;
  int get all => support + against;
}

SideCount sideCount(LinkNode root) {
  var f = 0, a = 0;
  for (final n in root.all) {
    if (n.root) continue;
    n.side == Side.support ? f++ : a++;
  }
  return SideCount(f, a);
}

/// One page of a claim's claims on one side: 3 at a time, the reader's own first, then
/// most-voted; reported and off-topic claims sink to the end.
class SidePage {
  SidePage(this.all, this.items, this.page, this.pages);
  final List<LinkNode> all;
  final List<LinkNode> items;
  final int page, pages;
}

const perSide = 3;

int pagesOf(LinkNode f) {
  final a = f.kids.where((k) => k.side == Side.against).length;
  final s = f.kids.length - a;
  return math.max(1, (math.max(a, s) / perSide).ceil());
}

SidePage sidePage(LinkNode f, Side side, int page) {
  final all = f.kids.where((k) => k.side == side).toList()
    ..sort((a, b) {
      if (a.mine != b.mine) return a.mine ? -1 : 1;
      if (a.sunk != b.sunk) return a.sunk ? 1 : -1;
      return b.weight.compareTo(a.weight);
    });
  final pages = pagesOf(f);
  final p = page.clamp(0, pages - 1);
  return SidePage(all, all.skip(p * perSide).take(perSide).toList(), p, pages);
}

/// Every claim under the headline, hottest first.
List<LinkNode> trendList(LinkNode root) => root.all.where((n) => !n.root).toList()..sort((a, b) => b.hot.compareTo(a.hot));

/// Live activity on the whole headline in the last hour.
Activity hourOf(LinkNode root) {
  var v = 0, c = 0, l = 0;
  for (final n in root.all) {
    v += n.hour.votes;
    c += n.hour.voices;
    l += n.hour.links;
  }
  return Activity(v, c, l);
}

/* ---------------- building the tree ---------------- */

Map<Mark, int> _sampleMarks(double Function() r, double t) => {
  Mark.trust: (r() * t).round(),
  Mark.accurate: (r() * t * 0.7).round(),
  Mark.rec: (r() * t * 0.3).round(),
  Mark.misinfo: (r() * t * 0.5).round(),
  Mark.bias: (r() * t * 0.6).round(),
  Mark.lie: (r() * t * 0.22).round(),
  Mark.unrel: (r() * t * 0.08).round(),
};

/// Sample emotions, hourly activity and reports for a claim the reader didn't add.
void _sampleExtras(LinkNode n) {
  final e = seeded('${n.id}e');
  final t = n.top;
  final w = (t?.doubt ?? false)
      ? const [4, 1.5, 3, 2, 0.6, 0.4]
      : n.side == Side.against
      ? const [5, 3, 3, 2, 0.8, 0.4]
      : const [0.8, 0.8, 1, 0.8, 4, 3];
  final sw = w.fold<double>(0, (a, b) => a + b);
  final tot = (n.weight * (0.9 + e() * 1.4)).round() + 15;
  final keys = emotions.keys.toList();
  n.emoBase = {for (var q = 0; q < keys.length; q++) keys[q]: (tot * w[q] / sw * (0.6 + e() * 0.8)).round()};
  final h = seeded('${n.id}h');
  n.hour = Activity((n.total * (0.03 + h() * 0.12)).round(), (h() * 14).round(), (h() * 3).floor());
  n.rising = h() > 0.45;
  final r = seeded('${n.id}rep')();
  n.repBase = r < 0.15 ? 1 + (r * 26).floor() : 0;
}

/// The headline's mind map: real articles as Support claims, then the reader's own claims,
/// marks, reports and +1s from [store].
LinkNode buildTree(Story s, LinkStore store) {
  final root = LinkNode.root(s);
  final r = seeded('${s.id}t');
  for (final a in s.articles) {
    if (a.sourceUrl.isEmpty) continue;
    root.kids.add(
      LinkNode(
        id: 'a:${a.id}',
        storyId: s.id,
        parent: root,
        kind: kindOf(a.sourceUrl),
        side: Side.support,
        outlet: a.publisher.isEmpty ? hostOf(a.sourceUrl) : a.publisher,
        title: a.title,
        url: a.sourceUrl,
        from: s.cc,
        base: _sampleMarks(r, 30 + r() * 70),
        byBase: 1 + (r() * 3).floor(),
        sample: true,
      ),
    );
  }
  // Parents before children: a claim added under another of the reader's claims needs it in place.
  final added = store.added.where((a) => a.story == s.id).toList()..sort((a, b) => a.at.compareTo(b.at));
  for (final a in added) {
    final parent = root.find(a.parent);
    if (parent == null || root.find(a.id) != null) continue;
    parent.kids.add(
      LinkNode(
        id: a.id,
        storyId: s.id,
        parent: parent,
        kind: kindOf(a.url),
        side: a.side,
        outlet: hostOf(a.url),
        title: 'Your claim, waiting for votes',
        url: a.url,
        from: a.from,
        base: const {},
        mine: true,
      ),
    );
  }
  for (final n in root.all) {
    if (!n.root && !n.mine) _sampleExtras(n);
    n.my = store.votes[n.id];
    n.plus = store.plus[n.id] ?? 0;
    n.myRep = store.reps.contains(n.id);
  }
  return root;
}

/* ---------------- what this reader did, kept on the phone ---------------- */

class AddedLink {
  AddedLink({
    required this.id,
    required this.story,
    required this.parent,
    required this.side,
    required this.url,
    required this.from,
    required this.at,
  });

  final String id, story, parent, url, from;
  final Side side;
  final DateTime at;

  Map<String, Object> toJson() => {
    'id': id,
    'story': story,
    'parent': parent,
    'side': side.name,
    'url': url,
    'from': from,
    'at': at.millisecondsSinceEpoch,
  };

  static AddedLink? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], story = j['story'], parent = j['parent'], url = j['url'], at = j['at'];
    if (id is! String || story is! String || parent is! String || url is! String || at is! int) return null;
    return AddedLink(
      id: id,
      story: story,
      parent: parent,
      side: j['side'] == 'against' ? Side.against : Side.support,
      url: url,
      from: (j['from'] as String?) ?? '',
      at: DateTime.fromMillisecondsSinceEpoch(at),
    );
  }
}

class LinkStore {
  final List<AddedLink> added = [];
  final Map<String, Mark> votes = {};
  final Map<String, int> plus = {};

  /// Claims and voices this reader reported.
  final Set<String> reps = {};

  /// Stories last a 12-hour cycle; anything older than two days is dropped.
  static const keep = Duration(hours: 48);

  String encode() => jsonEncode({
    'added': [for (final a in added) a.toJson()],
    'votes': {for (final e in votes.entries) e.key: e.value.name},
    'plus': plus,
    'reps': reps.toList(),
  });

  static LinkStore decode(String? s, DateTime now) {
    final st = LinkStore();
    if (s == null) return st;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      for (final a in (j['added'] as List? ?? const [])) {
        final l = AddedLink.fromJson(a);
        if (l != null && now.difference(l.at) < keep) st.added.add(l);
      }
      (j['votes'] as Map? ?? const {}).forEach((k, v) {
        final m = Mark.values.where((x) => x.name == v);
        if (k is String && m.isNotEmpty) st.votes[k] = m.first;
      });
      (j['plus'] as Map? ?? const {}).forEach((k, v) {
        if (k is String && v is int) st.plus[k] = v;
      });
      st.reps.addAll((j['reps'] as List? ?? const []).whereType<String>());
    } catch (_) {
      // a corrupt store starts over rather than blocking the app
    }
    return st;
  }
}

/* ---------------- voices on claims ---------------- */

enum ClipState { live, uploading, failed, expired }

class LinkVoice {
  LinkVoice({
    required this.id,
    required this.storyId,
    required this.linkId,
    required this.cc,
    required this.emo,
    required this.dur,
    required this.exp,
    this.st,
    this.cap = '',
    this.path,
    this.url,
    this.mine = false,
    this.sample = false,
    this.repBase = 0,
    this.state = ClipState.live,
  });

  String id;
  final String storyId;
  final String linkId;
  final String cc;
  final String emo;

  /// The status the speaker gave the claim before recording.
  final Mark? st;

  /// seconds
  final int dur;
  DateTime exp;
  String cap;

  /// The reader's own recording on this phone.
  final String? path;

  /// Streamable audio for a public clip.
  String? url;
  final bool mine;
  final bool sample;
  ClipState state;

  /// Other people's reports (sample), and whether this reader reported it.
  final int repBase;
  bool myRep = false;

  /// Upload progress, 0..1.
  double prog = 0;

  int get reports => repBase + (myRep ? 1 : 0);
  bool get sunk => reports >= voiceReportLimit;

  Color get color => state == ClipState.failed ? const Color(0xFFE8553A) : (emotions[emo] ?? noVoteColor);
}

const _capAgainst = [
  'This source gets it right. Nobody asked the people affected.',
  'I was there. It was bigger than they say.',
  'Share this before it gets buried.',
  'My family is hit directly by this.',
  'The official story leaves out too much.',
  'We need answers, not press releases.',
];
const _capSupport = [
  'Finally someone shows the numbers.',
  'Jobs matter too. Read the whole thing.',
  'Fair reporting, both sides were heard.',
  'I changed my mind after reading this.',
  'Good explainer, saved it for my parents.',
  'Measured and clear. More of this please.',
];
const _capDoubt = [
  'Who paid for this?',
  'Half of this is opinion, not fact.',
  'Check the date, this is old footage.',
  'The headline says one thing, the article another.',
  'Where are the sources for these numbers?',
];

/// A status picked in proportion to a claim's votes.
Mark _pickMark(LinkNode n, double Function() r) {
  final t = n.total * r();
  var a = 0;
  for (final m in Mark.voice) {
    a += n.votes(m);
    if (a >= t) return m;
  }
  return Mark.trust;
}

/// Sample voices on every claim: more on busier claims, doubtful ones on claims marked as
/// doubtful. They refresh every 10 minutes, like the clips they stand in for.
List<LinkVoice> sampleClips(LinkNode root, DateTime now) {
  final slot = now.millisecondsSinceEpoch ~/ 600000;
  final base = DateTime.fromMillisecondsSinceEpoch(slot * 600000);
  final ccs = countries.keys.toList();
  final out = <LinkVoice>[];
  for (final n in root.all) {
    if (n.root || n.mine) continue;
    final r = seeded('${n.id}v$slot');
    final k = 1 + (r() * math.min(5, 1 + math.log(n.weight + 1) / math.ln10 * 1.6)).floor();
    final doubt = n.top?.doubt ?? false;
    for (var i = 0; i < k; i++) {
      final pool = doubt && r() < 0.6 ? _capDoubt : (n.side == Side.against ? _capAgainst : _capSupport);
      final e = r();
      final emotion = pool == _capDoubt
          ? (e < 0.5 ? 'Angry' : 'Overwhelmed')
          : pool == _capAgainst
          ? (e < 0.45 ? 'Angry' : (e < 0.75 ? 'Frustrated' : 'Sad'))
          : (e < 0.6 ? 'Hopeful' : 'Happy');
      final rep = r();
      out.add(
        LinkVoice(
          id: '${n.id}~s$slot.$i',
          storyId: n.storyId,
          linkId: n.id,
          cc: r() < 0.6 ? root.from : ccs[(r() * ccs.length).floor()],
          emo: emotion,
          st: _pickMark(n, r),
          dur: 6 + (r() * 15).floor(),
          exp: base.add(Duration(minutes: 5 + (r() * 25).floor())),
          cap: pool[(r() * pool.length).floor()],
          sample: true,
          repBase: rep < 0.06 ? 3 + (rep * 60).floor() : (rep < 0.22 ? 1 : 0),
        ),
      );
    }
  }
  return out;
}

/// The feeling a voice carries. There's no emotion detection yet, so it follows the status
/// the speaker picked (and the claim's side when they picked none).
String emotionFor(Mark? st, Side side) => switch (st) {
  Mark.lie => 'Angry',
  Mark.misinfo => 'Overwhelmed',
  Mark.bias => 'Frustrated',
  Mark.trust || Mark.accurate => 'Hopeful',
  Mark.rec => 'Happy',
  Mark.unrel || null => side == Side.against ? 'Sad' : 'Hopeful',
};

/* ---------------- history: one entry per 12-hour cycle ---------------- */

/// Cycles kept in history: the last 7 days.
const cycles = 14;

/// Days the issue has been running (counted from its first article), 1..30.
int daysRunning(Story s, DateTime now) => (now.difference(s.firstAt).inHours ~/ 24 + 1).clamp(1, 30);

class CycleNode {
  CycleNode(this.n, this.votes, this.emo);
  final LinkNode n;
  final Map<Mark, int> votes;
  final Map<String, int> emo;
}

/// One 12-hour cycle of a headline. The tree is wiped when a cycle ends; its numbers are kept.
class CycleStat {
  CycleStat(this.nodes);
  final List<CycleNode> nodes;

  late final Map<Mark, int> votes = {for (final m in Mark.values) m: nodes.fold(0, (a, x) => a + (x.votes[m] ?? 0))};
  late final Map<String, int> emo = {for (final e in emotions.keys) e: nodes.fold(0, (a, x) => a + (x.emo[e] ?? 0))};
  late final int against = nodes.where((x) => x.n.side == Side.against).length;
  late final int support = nodes.length - against;
  int get voteTotal => votes.values.fold(0, (a, b) => a + b);
  int get emoTotal => emo.values.fold(0, (a, b) => a + b);
}

/// Cycle [c] (0 oldest, [cycles]−1 now): the claims that were up then and their counts.
/// Earlier cycles are sample data scaled down from today's until the API keeps them.
CycleStat cycleStat(LinkNode root, int c, Map<String, int> Function(LinkNode) emo) {
  final cur = c == cycles - 1;
  final g = 0.35 + 0.65 * c / (cycles - 1);
  final out = <CycleNode>[];
  for (final n in root.all) {
    if (n.root) continue;
    final r = seeded('${n.id}cy$c');
    if (!cur && r() > 0.3 + 0.7 * c / (cycles - 1)) continue;
    final f = cur ? 1.0 : g * (0.35 + r() * 0.9);
    double k() => cur ? 1 : 0.55 + r() * 0.9;
    final e0 = emo(n);
    out.add(
      CycleNode(
        n,
        {for (final m in Mark.values) m: (n.votes(m) * f * k()).round()},
        {for (final e in emotions.keys) e: ((e0[e] ?? 0) * f * k()).round()},
      ),
    );
  }
  return CycleStat(out);
}

/// Where the people on a headline are from: the home country first, then others by their
/// voices. Shares add up to 1. Sample until the API counts verified participants.
List<(String, double)> partsOf(Story s, Iterable<LinkVoice> clips) {
  final r = seeded('${s.id}p');
  final home = 0.84 + r() * 0.12;
  final cl = <String, int>{};
  for (final v in clips) {
    if (v.cc != s.cc && countries.containsKey(v.cc)) cl[v.cc] = (cl[v.cc] ?? 0) + 1;
  }
  var ks = cl.keys.toList()..sort((a, b) => cl[b]!.compareTo(cl[a]!));
  if (ks.isEmpty) ks = ['US', 'JP'].where((k) => k != s.cc).toList();
  final tot = ks.fold<int>(0, (a, k) => a + (cl[k] ?? 1));
  return [(s.cc, home), for (final k in ks) (k, (1 - home) * (cl[k] ?? 1) / tot)];
}

/// One headline on a country's month view.
class MonthRow {
  MonthRow(this.id, this.title, this.start, this.len, this.live, this.joined, this.votes);
  final String id, title;

  /// Day of the month it started, and how many days it ran.
  final int start, len;
  final bool live;
  final int joined;
  final Map<Mark, int> votes;
}

/// Sample votes for an earlier headline, leaning the way its mood did.
Map<Mark, int> pastVotes(String seed, double sent) {
  final r = seeded(seed);
  final p = 1 + sent, q = 1 - sent;
  return {
    Mark.trust: (p * (20 + r() * 30)).round(),
    Mark.accurate: (p * (15 + r() * 25)).round(),
    Mark.rec: (p * (5 + r() * 12)).round(),
    Mark.misinfo: (q * (10 + r() * 20)).round(),
    Mark.bias: (q * (12 + r() * 22)).round(),
    Mark.lie: (q * (4 + r() * 15)).round(),
  };
}
