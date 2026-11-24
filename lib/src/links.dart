// The mind map behind a headline: links (sources) hang off the headline or off another
// link, each on the Against or Support side. People give each link one of six marks and
// can hang 20-second voices on it. Headlines themselves take no votes or voices.
//
// mapvot-api has no links yet. A story's real articles become its first Support links;
// links the reader adds, their marks and +1s are kept on this phone (LinkStore). Other
// people's counts and voices are generated per link from a seeded hash, tagged "Sample".

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'models.dart';
import 'sample.dart' show seeded, emo;

/// Colour for each feeling a voice can carry.
const emoColors = emo;

/* ---------------- marks ---------------- */

enum Mark {
  trust('Trustworthy', 'Trust', Color(0xFF3E8EF7)),
  accurate('Accurate', 'Accurate', Color(0xFF1FA97C)),
  rec('Recommended', 'Recomm.', Color(0xFF8B6CF0)),
  misinfo('Misinformation', 'Misinfo', Color(0xFFC99A10)),
  bias('Bias', 'Bias', Color(0xFFE9792F)),
  lie('Lie', 'Lie', Color(0xFFE8553A));

  const Mark(this.word, this.short, this.color);
  final String word;
  final String short;
  final Color color;

  bool get doubt => this == misinfo || this == bias || this == lie;
}

const noVoteColor = Color(0xFF8C969E);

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
  fb('Facebook'),
  x('X');

  const Kind(this.word);
  final String word;
}

Kind kindOf(String url) {
  final u = url.toLowerCase();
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

/* ---------------- links ---------------- */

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

  bool get root => parent == null;
  int get by => byBase + plus;
  int get depth => parent == null ? 0 : parent!.depth + 1;

  int votes(Mark m) => (base[m] ?? 0) + (my == m ? 1 : 0);
  int get total => Mark.values.fold(0, (a, m) => a + votes(m));

  Mark? get top {
    if (total == 0) return null;
    return Mark.values.reduce((a, b) => votes(b) > votes(a) ? b : a);
  }

  Color get color => top?.color ?? noVoteColor;

  /// Share of votes for the top mark, 0..100.
  int get topPct => total == 0 ? 0 : (votes(top!) / total * 100).round();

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

/// One page of a link's links on one side: 3 at a time, the reader's own first, then most-voted.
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
      return b.weight.compareTo(a.weight);
    });
  final pages = pagesOf(f);
  final p = page.clamp(0, pages - 1);
  return SidePage(all, all.skip(p * perSide).take(perSide).toList(), p, pages);
}

/* ---------------- building the tree ---------------- */

Map<Mark, int> _sampleMarks(double Function() r, double t) => {
  Mark.trust: (r() * t).round(),
  Mark.accurate: (r() * t * 0.7).round(),
  Mark.rec: (r() * t * 0.3).round(),
  Mark.misinfo: (r() * t * 0.5).round(),
  Mark.bias: (r() * t * 0.6).round(),
  Mark.lie: (r() * t * 0.22).round(),
};

/// The headline's mind map: real articles as Support links, then the reader's own links,
/// marks and +1s from [store].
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
  // Parents before children: a link added under another of the reader's links needs it in place.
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
        title: 'Your link, waiting for votes',
        url: a.url,
        from: a.from,
        base: const {},
        mine: true,
      ),
    );
  }
  for (final n in root.all) {
    n.my = store.votes[n.id];
    n.plus = store.plus[n.id] ?? 0;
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

  /// Stories last a 12-hour cycle; anything older than two days is dropped.
  static const keep = Duration(hours: 48);

  String encode() => jsonEncode({
    'added': [for (final a in added) a.toJson()],
    'votes': {for (final e in votes.entries) e.key: e.value.name},
    'plus': plus,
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
    } catch (_) {
      // a corrupt store starts over rather than blocking the app
    }
    return st;
  }
}

/* ---------------- voices on links ---------------- */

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
    this.cap = '',
    this.path,
    this.url,
    this.mine = false,
    this.sample = false,
    this.state = ClipState.live,
  });

  String id;
  final String storyId;
  final String linkId;
  final String cc;
  final String emo;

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

  /// Upload progress, 0..1.
  double prog = 0;

  Color get color => state == ClipState.failed ? const Color(0xFFE8553A) : (emoColors[emo] ?? noVoteColor);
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

/// Sample voices on every link: more on busier links, doubtful ones on links marked as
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
      final emotion = pool == _capDoubt
          ? (r() < 0.5 ? 'Worried' : 'Angry')
          : pool == _capAgainst
          ? (r() < 0.6 ? 'Angry' : 'Worried')
          : (r() < 0.65 ? 'Hopeful' : 'Relieved');
      out.add(
        LinkVoice(
          id: '${n.id}~s$slot.$i',
          storyId: n.storyId,
          linkId: n.id,
          cc: r() < 0.6 ? root.from : ccs[(r() * ccs.length).floor()],
          emo: emotion,
          dur: 6 + (r() * 15).floor(),
          exp: base.add(Duration(minutes: 5 + (r() * 25).floor())),
          cap: pool[(r() * pool.length).floor()],
          sample: true,
        ),
      );
    }
  }
  return out;
}

/// The feeling a voice carries, from the mark the reader gave the link.
String emotionFor(LinkNode n) => switch (n.my) {
  Mark.lie => 'Angry',
  Mark.misinfo || Mark.bias => 'Worried',
  Mark.trust || Mark.accurate || Mark.rec => 'Hopeful',
  null => n.side == Side.against ? 'Frustrated' : 'Hopeful',
};

/* ---------------- history ---------------- */

class HistDay {
  HistDay(this.pos, this.vol);

  /// Share of positive votes, 0..1.
  final double pos;
  final int vol;
  double get neg => 1 - pos;
}

const histDays = 7;

/// Days the issue has been running (counted from its first article), 1..7.
int daysRunning(Story s, DateTime now) => (now.difference(s.firstAt).inHours ~/ 24 + 1).clamp(1, histDays);

/// The last week of an issue's mood, one entry per day (null before it started). Today
/// ends on the story's real mood; earlier days are sample data until the API keeps them.
List<HistDay?> history(Story s, DateTime now) {
  final r = seeded('${s.id}h');
  final run = daysRunning(s, now);
  final today = ((s.sent + 1) / 2).clamp(0.08, 0.92);
  var p = 0.5 + s.sent * 0.15;
  final out = <HistDay?>[];
  for (var d = 0; d < histDays; d++) {
    if (d < histDays - run) {
      out.add(null);
      continue;
    }
    final last = d == histDays - 1;
    p = last ? today : (p + (r() - 0.5) * 0.18).clamp(0.08, 0.92);
    out.add(HistDay(p, math.max(1, (s.n * 12 * (0.4 + r() * 0.9) * (last ? 1.3 : 1)).round())));
  }
  return out;
}
