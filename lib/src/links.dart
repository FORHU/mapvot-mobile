// Claims and recorded activity. Engagement comes from saved data and this reader's actions.

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'models.dart';

/* ---------------- tones ---------------- */

/// Text and icons that sit on a filled [Tone] chip.
const onFillLight = Color(0xFFF7FBFB);
const onFillDark = Color(0xFF06111B);

/// One data colour in three strengths.
///
/// [base] is for graphics: bars, dots, map markers and faint tints.
/// [deep] is for text and filled chips in the light theme (at least 4.6:1 on the light surfaces and under [onFillLight]).
/// [lite] is for text and filled chips in the dark theme (at least 4.8:1 on the dark surfaces and under [onFillDark]).
class Tone {
  const Tone(this.base, this.deep, this.lite);
  final Color base, deep, lite;

  /// Coloured text or icon on the page surface.
  Color ink(bool dark) => dark ? lite : deep;

  /// Background of a selected or filled chip.
  Color fill(bool dark) => dark ? lite : deep;

  /// Text or icon placed on [fill].
  Color on(bool dark) => dark ? onFillDark : onFillLight;
}

/* ---------------- emotions ---------------- */

const _neutralTone = Tone(Color(0xFF8C969E), Color(0xFF68727C), Color(0xFF9AA3AA));

/// The six feelings a voice can carry, in display order.
/// v4 keeps to five colours (navy, teal, red, off-white, light blue) and shades of them.
const emotionTones = <String, Tone>{
  'Angry': Tone(Color(0xFFE63946), Color(0xFFCE3542), Color(0xFFEF828A)),
  'Sad': Tone(Color(0xFF6F8FB8), Color(0xFF577194), Color(0xFF8AA4C5)),
  'Frustrated': Tone(Color(0xFFF4A3A9), Color(0xFF8D646E), Color(0xFFF4A3A9)),
  'Overwhelmed': Tone(Color(0xFFA8DADC), Color(0xFF57757E), Color(0xFFA8DADC)),
  'Hopeful': Tone(Color(0xFF2A9D9F), Color(0xFF227B80), Color(0xFF52B0B1)),
  'Happy': Tone(Color(0xFFF1FAEE), Color(0xFF667074), Color(0xFFF1FAEE)),
};

/// Graphic colour of each feeling.
final emotions = <String, Color>{for (final e in emotionTones.entries) e.key: e.value.base};

Tone emotionTone(String? e) => emotionTones[e] ?? _neutralTone;

/// The API accepts all six feelings without changing their meaning.
String toApiEmotion(String e) => e;

String fromApiEmotion(String e) => switch (e) {
  'Worried' => 'Overwhelmed',
  'Relieved' => 'Happy',
  _ => emotions.containsKey(e) ? e : 'Sad',
};

/* ---------------- statuses ---------------- */

String markKey(Mark mark) => switch (mark) {
  Mark.accurate => 'acc',
  Mark.misinfo => 'mis',
  _ => mark.name,
};

/// The mark mapvot-api calls [key], or null.
Mark? markFromKey(Object? key) => key is String ? Mark.values.where((m) => markKey(m) == key).firstOrNull : null;

Map<Mark, int> savedMarks(Map<String, dynamic> json) => {for (final mark in Mark.values) mark: (json[markKey(mark)] as num? ?? 0).toInt()};

Map<String, int> savedFeelings(Map<String, dynamic> json) => {for (final e in emotions.keys) e: (json[e] as num? ?? 0).toInt()};

enum Mark {
  // v4: the three that hold up are teal shades, the three that fall are red shades.
  trust('Trust', 'Trust', Tone(Color(0xFF0F8B8D), Color(0xFF0E7D80), Color(0xFF59AFB0))),
  accurate('Accurate', 'Accurate', Tone(Color(0xFF2A9D9F), Color(0xFF227B80), Color(0xFF52B0B1))),
  rec('Recommended', 'Recomm.', Tone(Color(0xFF5BB5B6), Color(0xFF3D7980), Color(0xFF5BB5B6))),
  misinfo('Misinformed', 'Misinf.', Tone(Color(0xFFF07A83), Color(0xFFA65964), Color(0xFFF18189))),
  bias('Bias', 'Bias', Tone(Color(0xFFEB5A65), Color(0xFFBA4B56), Color(0xFFF0828A))),
  lie('Lie', 'Lie', Tone(Color(0xFFE63946), Color(0xFFCE3542), Color(0xFFEF828A))),

  /// Off-topic: the claim sinks below the others instead of being deleted.
  unrel('Not related', 'Not rel.', Tone(Color(0xFF8D99A6), Color(0xFF66717F), Color(0xFF98A3AF)));

  const Mark(this.word, this.short, this.tone);
  final String word;
  final String short;
  final Tone tone;

  /// Graphic colour; use [tone] for text and filled chips.
  Color get color => tone.base;

  bool get doubt => this == misinfo || this == bias || this == lie;

  /// Λ: the claim holds up.
  bool get up => ups.contains(this);

  /// The six a voice can be tagged with (not "Not related").
  static const voice = [trust, accurate, rec, misinfo, bias, lie];

  /// v3.1 verdict: Λ holds up, V falls. "Not related" is in neither.
  static const ups = [trust, accurate, rec];
  static const downs = [misinfo, bias, lie];
}

const noVoteTone = _neutralTone;
const noVoteColor = Color(0xFF8C969E);

/// Verdict colours: teal for Λ holds up, red for V falls (v4's five-colour palette).
/// Both are dark enough to carry [onFillLight] in either theme.
const holdsUpColor = Color(0xFF0E7D80);
const fallsColor = Color(0xFFCE3542);

enum Side {
  against('Against', Tone(Color(0xFFE63946), Color(0xFFCE3542), Color(0xFFEF828A))),
  support('Support', Tone(Color(0xFF0F8B8D), Color(0xFF0E7D80), Color(0xFF59AFB0)));

  const Side(this.word, this.tone);
  final String word;
  final Tone tone;

  /// Graphic colour; use [tone] for text.
  Color get color => tone.base;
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
      persisted = false;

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
    this.persisted = false,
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

  /// Saved marks from other readers.
  final Map<Mark, int> base;

  /// People who linked it, before this reader's +1s.
  final int byBase;

  /// Linked by this reader.
  final bool mine;
  final bool persisted;

  final List<LinkNode> kids = [];

  /// This reader's mark, and how many times they linked it again (+1 each).
  Mark? my;
  int plus = 0;

  /// Emotions of every voice ever recorded on it, kept after each voice is deleted from saved activity.
  Map<String, int> emoBase = const {};

  /// Votes, voices and claims in the last hour from saved activity.
  Activity hour = Activity.none;

  /// Climbing the trending list from saved activity.
  bool rising = false;

  /// Saved reports, and whether this reader reported it.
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

  Color get color => tone.base;
  Tone get tone => top?.tone ?? noVoteTone;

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

/// One page of a claim's claims on one side: 2 at a time, the reader's own first, then
/// most-voted; reported and off-topic claims sink to the end.
class SidePage {
  SidePage(this.all, this.items, this.page, this.pages);
  final List<LinkNode> all;
  final List<LinkNode> items;
  final int page, pages;
}

const perSide = 2;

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

/// Claims with recorded activity in the last hour, hottest first.
List<LinkNode> trendList(LinkNode root) => root.all.where((n) => !n.root && n.hot > 0).toList()..sort((a, b) => b.hot.compareTo(a.hot));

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

/// The headline's mind map. With [links] from mapvot-api: the saved claims, with this reader's
/// own adds, marks and reports as the API recorded them. Without (not loaded yet, or offline):
/// the headline's articles as Support claims, plus what [store] holds on this phone.
LinkNode buildTree(Story s, LinkStore store, {List<Map<String, dynamic>>? links}) {
  final root = LinkNode.root(s);
  if (links != null) {
    final pending = [...links];
    while (pending.isNotEmpty) {
      final before = pending.length;
      pending.removeWhere((row) {
        final parent = row['parentId'] == null ? root : root.find(row['parentId'] as String);
        if (parent == null) return false;
        final url = row['url'] as String;
        final me = row['mine'] is Map ? row['mine'] as Map : const {};
        final my = markFromKey(me['mark']);
        final reported = me['reported'] == true;
        // Saved counts include this reader; [LinkNode.my] and [LinkNode.myRep] add them back.
        final marks = savedMarks(row['marks'] as Map<String, dynamic>);
        if (my != null && marks[my]! > 0) marks[my] = marks[my]! - 1;
        final reports = (row['reports'] as num).toInt();
        final node =
            LinkNode(
                id: row['id'] as String,
                storyId: s.id,
                parent: parent,
                kind: kindOf(url),
                side: row['stance'] == 'against' ? Side.against : Side.support,
                outlet: row['host'] as String? ?? hostOf(url),
                title: row['title'] as String? ?? hostOf(url),
                url: url,
                from: '',
                base: marks,
                byBase: (row['adds'] as num).toInt(),
                mine: me['added'] == true,
                persisted: true,
              )
              ..my = my
              ..myRep = reported
              ..emoBase = savedFeelings(row['feelings'] as Map<String, dynamic>)
              ..repBase = reported && reports > 0 ? reports - 1 : reports;
        parent.kids.add(node);
        return true;
      });
      if (pending.length == before) break;
    }
  }
  for (final a in links == null ? s.articles : <Article>[]) {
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
        base: const {},
        byBase: 0,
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
    if (n.persisted) continue;
    n.my = store.votes[n.id];
    n.plus = store.plus[n.id] ?? 0;
    n.myRep = store.reps.contains(n.id);
  }
  return root;
}

/* ---------- what this reader did before the headline's claims loaded (not saved) ---------- */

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
  ClipState state;

  /// Saved reports, and whether this reader reported it.
  final int repBase;
  bool myRep = false;

  /// Upload progress, 0..1.
  double prog = 0;

  int get reports => repBase + (myRep ? 1 : 0);
  bool get sunk => reports >= voiceReportLimit;

  Tone get tone => state == ClipState.failed ? emotionTones['Angry']! : emotionTone(emo);
  Color get color => tone.base;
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
