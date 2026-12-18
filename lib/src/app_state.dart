// App state: stories from mapvot-api, where the reader is on the one screen (country,
// headline, the open link), the links, marks and voices they added, and the camera.
// One ChangeNotifier, read by every widget through AppScope.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';
import 'geo.dart';
import 'history_data.dart';
import 'icons.dart';
import 'links.dart';
import 'models.dart';
import 'recorder.dart';
import 'sfx.dart';

enum Appearance { auto, light, dark }

/// What the globe shows for an open headline: its mind map of claims, or its history.
enum Lens { map, history }

/// What an open claim's card shows: its votes, its full post, or its voices.
enum ClaimTab { vote, post, voices }

/// History: this headline's last 7 days, or every headline in its country this month.
enum HistView { story, month }

/// What colours the history map: votes on claims, claims by side, or voices by feeling.
enum HLayer { votes, claims, voices }

class ToastMsg {
  ToastMsg(this.msg, this.icon) : key = DateTime.now().microsecondsSinceEpoch;
  final String msg;
  final Ic icon;
  final int key;
}

/// The globe widget registers itself here so the app can move the camera.
abstract class GlobeHandle {
  /// Moves the camera to frame what the app is showing now.
  void frame();

  /// Zooms in on a spot (a group of countries), by [by] zoom levels if given.
  void zoomIn(double lat, double lng, [double? by]);
}

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState() : _api = Api() {
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  /// For widget tests: no storage, network, audio or timers; feed stories with [debugSeed].
  @visibleForTesting
  AppState.test({Api? api}) : _api = api ?? Api() {
    _test = true;
    rater = '00000000-0000-4000-8000-000000000000';
    loading = false;
    welcome = false;
  }

  bool _test = false;
  final Api _api;
  bool _disposed = false;
  final Map<String, HeadlineMetrics> headlineMetrics = {};
  final Set<String> headlineLoading = {};
  final Set<String> headlineErrors = {};
  final Map<String, List<Map<String, dynamic>>> trendingData = {};
  final Set<String> trendingErrors = {};
  final Set<String> _trendingLoading = {};

  Future<void> loadTrending(String id) async {
    if (_disposed || !_trendingLoading.add(id)) return;
    try {
      final data = await _api.trending(id);
      if (_disposed) return;
      trendingData[id] = data;
      trendingErrors.remove(id);
      _trees.remove(id);
    } catch (_) {
      if (_disposed) return;
      trendingData.remove(id);
      trendingErrors.add(id);
      _trees.remove(id);
    } finally {
      if (!_disposed) {
        _trendingLoading.remove(id);
        notifyListeners();
      }
    }
  }

  final Map<String, List<CycleStat>> histories = {};
  final Map<String, List<MonthRow>> months = {};
  final Set<String> historyLoading = {};
  final Set<String> historyErrors = {};
  int get historyCount => histories[storyId]?.length ?? 0;

  Future<void> loadHistory(String id, String country) async {
    if (_disposed || !historyLoading.add(id)) return;
    historyErrors.remove(id);
    notifyListeners();
    try {
      final results = await Future.wait<Object>([_api.history(id), _api.month(country)]);
      if (_disposed) return;
      histories[id] = results[0] as List<CycleStat>;
      months[country] = results[1] as List<MonthRow>;
      if (storyId == id) hcyc = math.max(0, historyCount - 1);
    } catch (_) {
      if (_disposed) return;
      historyErrors.add(id);
    } finally {
      if (!_disposed) {
        historyLoading.remove(id);
        notifyListeners();
      }
    }
  }

  /// Headlines to load again once their current load ends (a write landed during it).
  final Set<String> _metricsStale = {};

  Future<void> loadHeadlineMetrics(String id) async {
    if (_disposed) return;
    if (!headlineLoading.add(id)) {
      _metricsStale.add(id);
      return;
    }
    headlineErrors.remove(id);
    notifyListeners();
    try {
      final metrics = await _api.headlineMetrics(id, rater: rater);
      if (_disposed) return;
      headlineMetrics[id] = metrics;
      _trees.remove(id);
      if (!_test) unawaited(loadTrending(id));
    } catch (_) {
      if (_disposed) return;
      headlineErrors.add(id);
    } finally {
      if (!_disposed) {
        headlineLoading.remove(id);
        notifyListeners();
        if (_metricsStale.remove(id)) unawaited(loadHeadlineMetrics(id));
      }
    }
  }

  // Created on first use, so tests never touch the audio plugin.
  late final _player = AudioPlayer();
  SharedPreferences? _sp;
  GlobeHandle? globe;

  /* ---- data ---- */
  List<Story> stories = const [];
  Map<String, Story> byId = const {};
  Cycle? cycle;
  bool loading = true;
  String? error;
  DateTime now = DateTime.now();

  /* ---- preferences ---- */
  String home = 'PH';
  bool welcomed = false;
  final Appearance themeMode = Appearance.auto;

  /// This device's random id, sent with voice uploads (the API keeps only a salted hash).
  String rater = '';

  /* ---- where the reader is ---- */
  bool welcome = true;
  String cc = 'PH';
  String? storyId;
  Lens lens = Lens.map;

  /// The claim whose own claims are showing (null: the headline's).
  String? nsel;

  /// The claim whose card is open on the map.
  String? lsel;

  /// The open claim's expanded panel; v4 claims open folded (null) until a tab is tapped.
  ClaimTab? otab;

  /// The open claim's card folded down to a pill.
  bool lmin = false;

  /// The headline's card is open on the map.
  bool hopen = false;
  bool attaching = false;
  Side side = Side.against;

  /// Statuses whose claims are hidden (faded) on the map; "Not related" starts hidden.
  final Set<Mark> hidden = {Mark.unrel};

  /// The vote just cast, so its button can send a Λ up or a V down.
  ({String id, Mark m, int t})? vfx;

  /// Just the map: every claim and panel hidden.
  bool mapOnly = false;

  /// Picking the status to tag a voice with, before recording.
  bool recPick = false;
  Mark? recSt;

  /// Voices filter on the open claim: one feeling, one status, or both.
  String? vfE;
  Mark? vfS;

  /// What's trending: null off, 0 the topic, 1.. the hottest claims.
  int? trend;

  /// Page of claims shown around each claim.
  final Map<String, int> pg = {};
  bool picker = false;
  bool zout = false;

  /* ---- history ---- */
  HistView hview = HistView.story;
  HLayer hlayer = HLayer.votes;

  /// Index in the API's recorded cycles, oldest first.
  int hcyc = 0;

  /// Country tapped on the history map.
  String? hcc;

  /// Where the open card sits on screen, set by the globe (null: centre of the free band).
  final anchor = ValueNotifier<Offset?>(null);

  /// A link to highlight briefly (just linked, or +1).
  String? flash;

  /// Screen band between the top card and the bottom dock, where the globe shows.
  double bandTop = 120, bandBottom = 700;

  ToastMsg? toastMsg;

  Story? get story => storyId == null ? null : byId[storyId];
  bool get open => story != null;

  /* ---- links and voices ---- */
  LinkStore store = LinkStore();
  final Map<String, (Story, LinkNode)> _trees = {};
  final List<LinkVoice> _mine = [];
  List<LinkVoice> _pub = const [];
  String? playing;
  late final Recorder rec = Recorder(_recorded);
  final _sfx = Sounds();

  Timer? _tick, _poll, _voicePoll, _toastT, _flashT, _trendT;
  StreamSubscription<PlayerState>? _playSub;

  static const _prefsKey = 'mapvot:prefs';
  static const _raterKey = 'mapvot:rater';
  static const _linksKey = 'mapvot:links';

  Future<void> _init() async {
    final sp = _sp = await SharedPreferences.getInstance();
    Map<String, dynamic> saved = {};
    try {
      saved = jsonDecode(sp.getString(_prefsKey) ?? '{}') as Map<String, dynamic>;
    } catch (_) {}
    // First run: guess the home country from the phone's locale (en-PH → PH).
    final region = PlatformDispatcher.instance.locale.countryCode?.toUpperCase();
    final h = saved['home'] as String?;
    home = h != null && h.length == 2 ? h : (region != null && countries.containsKey(region) ? region : 'PH');
    cc = home;
    welcomed = saved['welcomed'] == true;
    welcome = !welcomed;
    rater = sp.getString(_raterKey) ?? const Uuid().v4();
    await sp.setString(_raterKey, rater);
    // Claims, marks and reports are saved by mapvot-api now; drop what older versions kept here.
    await sp.remove(_linksKey);
    notifyListeners();

    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => load());
    _voicePoll = Timer.periodic(const Duration(seconds: 30), (_) {
      loadVoices();
      if (storyId != null) loadHeadlineMetrics(storyId!);
    });
    _playSub = _player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed) {
        playing = null;
        notifyListeners();
      }
    });
    await Future.wait([load(), loadVoices()]);
    _frame();
  }

  void _onTick() {
    now = DateTime.now();
    for (final c in _mine) {
      if (c.state == ClipState.live && c.exp.isBefore(now)) c.state = ClipState.expired;
    }
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      load();
      loadVoices();
      if (storyId != null) loadHeadlineMetrics(storyId!);
    }
  }

  Future<void> load() async {
    try {
      final r = await _api.clusters();
      _setStories(r.stories);
      cycle = r.cycle;
      error = null;
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    }
    loading = false;
    notifyListeners();
  }

  /// Public voices. Only clips that name the link they were recorded on are shown, since
  /// voices live on links; the API doesn't record that link yet.
  Future<void> loadVoices() async {
    try {
      final r = await _api.voices(rater: rater);
      _pub = r.supported ? r.voices.where((c) => c.linkId.isNotEmpty).toList() : const [];
      notifyListeners();
    } catch (_) {
      // offline or a blip: keep the last list
    }
  }

  @visibleForTesting
  void debugSeed(List<Story> s, Cycle? c) {
    _setStories(s);
    cycle = c;
    notifyListeners();
  }

  void _setStories(List<Story> s) {
    stories = [...s]..sort(byHeat);
    byId = {for (final x in stories) x.id: x};
    // Keep a tree while its story is unchanged, so its pages and selection stay put.
    _trees.removeWhere((id, t) => !identical(byId[id], t.$1));
    if (storyId != null && !byId.containsKey(storyId)) {
      storyId = null;
      _clearLink();
    }
  }

  /* ---- countries ---- */

  List<Story> ofCountry(String c) => [
    for (final s in stories)
      if (s.cc == c) s,
  ];

  /// Every country the app knows, plus any a story comes from.
  List<String> get countryCodes => {...countries.keys, for (final s in stories) s.cc}.toList();

  (double, double) centreOf(String c) {
    final known = countries[c];
    if (known != null) return (known.$2, known.$3);
    final L = ofCountry(c);
    if (L.isEmpty) return (12.9, 121.8);
    return (L.map((s) => s.lat).reduce((a, b) => a + b) / L.length, L.map((s) => s.lng).reduce((a, b) => a + b) / L.length);
  }

  String nameOf(String c) => countryName(c);

  /* ---- the mind map ---- */

  LinkNode? tree(String id) {
    final s = byId[id];
    if (s == null) return null;
    final t = _trees[id];
    if (t != null && identical(t.$1, s)) return t.$2;
    final root = buildTree(s, store, links: headlineMetrics[id]?.links);
    for (final row in trendingData[id] ?? <Map<String, dynamic>>[]) {
      final n = root.find((row['link'] as Map)['id'] as String);
      if (n == null) continue;
      final hour = row['hour'] as Map;
      n.hour = Activity((hour['votes'] as num).toInt(), (hour['voices'] as num).toInt(), (hour['links'] as num).toInt());
      n.rising = row['rising'] as bool;
    }
    _trees[id] = (s, root);
    return root;
  }

  LinkNode? get root => storyId == null ? null : tree(storyId!);

  /// The link whose links are showing, or the headline.
  LinkNode? get focus {
    final r = root;
    if (r == null) return null;
    return (nsel == null ? null : r.find(nsel!)) ?? r;
  }

  /// The claim whose card is open.
  LinkNode? get selected {
    final r = root;
    if (r == null || lsel == null) return null;
    return r.find(lsel!);
  }

  /// A card is open over the map: a claim's, or the headline's.
  bool get cardOpen => open && lens == Lens.map && trend == null && !mapOnly && (selected != null || hopen);

  Geo? get geo {
    final s = story, r = root, f = focus;
    if (s == null || r == null || f == null) return null;
    return buildGeo(s, r, f, pg, (n) => clipsOn(n).length);
  }

  /* ---- voices on links ---- */

  /// Voices on a link: the reader's recordings, then actual public clips.
  List<LinkVoice> clipsOn(LinkNode n) {
    if (n.root) return const [];
    final mine = _mine.where((c) => c.linkId == n.id);
    final ids = {for (final c in mine) c.id};
    return [...mine, ..._pub.where((c) => c.linkId == n.id && !ids.contains(c.id) && c.exp.isAfter(now))];
  }

  int voicesOnStory(LinkNode root) => root.all.fold(0, (a, n) => a + clipsOn(n).length);

  /// Live voices on a claim through the open filter; reported ones drop to the bottom.
  List<LinkVoice> filteredVoices(LinkNode n) {
    final L = [
      for (final c in clipsOn(n))
        if (c.state != ClipState.expired && (vfE == null || c.emo == vfE) && (vfS == null || c.st == vfS)) c,
    ];
    for (final c in L) {
      if (!_remoteVoice(c)) c.myRep = store.reps.contains(c.id);
    }
    return [...L.where((c) => !c.sunk), ...L.where((c) => c.sunk)];
  }

  /// Feelings of every voice recorded on a claim (all claims for the headline), kept after
  /// each voice is deleted.
  Map<String, int> emoOf(LinkNode n) {
    final out = {for (final e in emotions.keys) e: 0};
    for (final x in n.root ? n.all.where((q) => !q.root) : [n]) {
      x.emoBase.forEach((e, v) => out[e] = (out[e] ?? 0) + v);
      if (x.persisted) continue; // Saved cumulative totals already include public clips.
      for (final c in clipsOn(x)) {
        if (c.state == ClipState.live && out.containsKey(c.emo)) out[c.emo] = out[c.emo]! + 1;
      }
    }
    return out;
  }

  List<LinkVoice> _myLive(LinkNode n) => [
    for (final c in _mine)
      if (c.linkId == n.id && c.state != ClipState.failed && (c.state == ClipState.uploading || c.exp.isAfter(now))) c,
  ];

  /// Voices this reader can still add to a claim in this 30-minute window.
  int voicesLeft(LinkNode n) => math.max(0, voiceLimit - _myLive(n).length);

  /// Until the next free voice slot on a claim, in ms.
  int nextVoiceIn(LinkNode n) {
    final L = _myLive(n).map((c) => c.state == ClipState.uploading ? 30 * 60000 : c.exp.difference(now).inMilliseconds);
    return L.isEmpty ? 0 : L.reduce(math.min);
  }

  /// One cycle of a headline's history.
  CycleStat? cycleOf(LinkNode root, int c) {
    final saved = histories[root.storyId];
    return saved == null || c < 0 || c >= saved.length ? null : saved[c];
  }

  /// Plays a tap sound, except while recording (the mic would pick it up).
  void _click(Sfx s) {
    if (!rec.recording && _recOn == null) _sfx.play(s);
  }

  /* ---- navigation ---- */

  void start() {
    welcome = false;
    welcomed = true;
    _savePrefs();
    pickCountry(home);
    toast('Starting with ${nameOf(home)}. Tap the country button to change.', Ic.home);
  }

  void setHome(String c) {
    home = cc = c;
    _savePrefs();
    notifyListeners();
    _frame();
  }

  void pickCountry(String c) {
    _click(Sfx.tap);
    stopMedia();
    cc = c;
    storyId = null;
    picker = false;
    notifyListeners();
    _frame();
  }

  void openStory(String id) {
    final s = byId[id];
    if (s == null) return;
    _click(Sfx.open);
    stopMedia();
    welcome = false;
    cc = s.cc;
    storyId = id;
    if (!_test) unawaited(loadHeadlineMetrics(id));
    lens = Lens.map;
    picker = false;
    zout = false;
    mapOnly = false;
    trend = null;
    pg.clear();
    hcyc = math.max(0, historyCount - 1);
    hcc = null;
    hview = HistView.story;
    notifyListeners();
    _frame();
  }

  /// Back from a headline to its country.
  void toList() => pickCountry(cc);

  void togglePicker() {
    picker = !picker;
    notifyListeners();
  }

  void toggleZout() {
    zout = !zout;
    notifyListeners();
    _frame();
  }

  void goHome() {
    picker = false;
    if (cc != home || storyId != null) {
      pickCountry(home);
    } else {
      _frame();
    }
    toast('Back to ${nameOf(home)}', Ic.home);
  }

  void setLens(Lens l) {
    stopMedia();
    closeTrend();
    lens = l;
    hcc = null;
    if (l == Lens.history && story != null && !_test) unawaited(loadHistory(story!.id, story!.cc));
    notifyListeners();
    _frame();
  }

  void setHview(HistView v) {
    hview = v;
    hcc = null;
    notifyListeners();
  }

  void setHlayer(HLayer l) {
    hlayer = l;
    notifyListeners();
  }

  void setHcyc(int c) {
    hcyc = c.clamp(0, math.max(0, historyCount - 1));
    notifyListeners();
  }

  /// Tapping a country on the history map shows its numbers; tapping it again hides them.
  void pickHcc(String? c) {
    hcc = hcc == c ? null : c;
    notifyListeners();
  }

  /// From the month view to another live headline's history.
  void openHistoryOf(String id) {
    openStory(id);
    lens = Lens.history;
    if (story != null && !_test) unawaited(loadHistory(story!.id, story!.cc));
    hview = HistView.story;
    notifyListeners();
    _frame();
  }

  /// Hides every claim and panel, or brings them back.
  void toggleMapOnly() {
    mapOnly = !mapOnly;
    if (mapOnly) {
      attaching = false;
      recPick = false;
    }
    notifyListeners();
  }

  /// Shows or hides claims with a status; "Not related" starts hidden.
  void toggleStatus(Mark m) {
    hidden.contains(m) ? hidden.remove(m) : hidden.add(m);
    _click(Sfx.tap);
    notifyListeners();
  }

  /// Shows or hides a whole side of the verdict: Λ (holds up) or V (falls).
  void toggleGroup(bool up) {
    final ks = up ? Mark.ups : Mark.downs;
    final on = ks.any((m) => !hidden.contains(m));
    on ? hidden.addAll(ks) : hidden.removeAll(ks);
    _click(Sfx.tap);
    notifyListeners();
  }

  /* ---- what's trending ---- */

  static const trendMs = 5200;

  /// Story-style slides: the topic, then the five hottest claims. Each one advances by itself.
  void openTrend() {
    if (root == null) return;
    if (!_test && storyId != null) unawaited(loadTrending(storyId!));
    stopMedia();
    hopen = false;
    mapOnly = false;
    trend = 0;
    _trendFocus();
  }

  void trendStep(int d) {
    final r = root;
    if (trend == null || r == null) return;
    final n = math.min(5, trendList(r).length) + 1;
    final t = trend! + d;
    if (t >= n) {
      closeTrend();
      return;
    }
    trend = math.max(0, t);
    _trendFocus();
  }

  void closeTrend() {
    _trendT?.cancel();
    if (trend == null) return;
    trend = null;
    notifyListeners();
  }

  /// Leaves the slides and opens a trending claim on the map.
  void trendGo(String id) {
    closeTrend();
    tapLink(id);
  }

  void _trendFocus() {
    final r = root;
    if (r == null || trend == null) return;
    final L = trendList(r);
    nsel = trend == 0 || L.isEmpty ? null : L[math.min(trend!, L.length) - 1].id;
    lsel = null;
    notifyListeners();
    _frame();
    _trendT?.cancel();
    if (!_test) _trendT = Timer(const Duration(milliseconds: trendMs), () => trendStep(1));
  }

  /// A tap on the globe itself: closes a selected link, or picks the nearest country with issues.
  void tapGlobe(double lat, double lng) {
    if (welcome) return;
    if (open) {
      if (cardOpen && !rec.recording) closeCard();
      return;
    }
    String? best;
    var bd = 1e9;
    for (final c in countryCodes) {
      final L = ofCountry(c);
      if (L.isEmpty) continue;
      final (clat, clng) = centreOf(c);
      final d = [angDist(lat, lng, clat, clng), for (final s in L) angDist(lat, lng, s.lat, s.lng)].reduce(math.min);
      if (d < bd) {
        bd = d;
        best = c;
      }
    }
    if (best != null && bd < 14) {
      if (best != cc || storyId != null) pickCountry(best);
      final n = ofCountry(best).length;
      toast('${nameOf(best)}: $n issue${n == 1 ? '' : 's'} today', Ic.pin);
    }
  }

  /// Zooms in on a numbered bubble, [by] levels: just enough to split it.
  void zoomCluster(double lat, double lng, [double? by]) {
    _click(Sfx.tap);
    globe?.zoomIn(lat, lng, by);
  }

  /* ---- links ---- */

  /// Tapping a claim zooms into it, shows its own claims and opens its card on the map.
  /// Tapping the headline opens its card.
  void tapLink(String id) {
    final r = root;
    final n = r?.find(id);
    if (r == null || n == null) return;
    flash = null;
    if (n.root) {
      if (nsel != null) {
        goNode(null);
      } else {
        _click(Sfx.tap);
        stopPlayback();
        _resetCard();
        hopen = !hopen;
        notifyListeners();
      }
      return;
    }
    if (id == lsel) {
      if (lmin) {
        lmin = false;
        notifyListeners();
      }
      return;
    }
    goNode(id);
    lsel = id;
    notifyListeners();
  }

  /// Shows a claim's own claims (null: the headline's) and zooms the map to it.
  void goNode(String? id) {
    _click(Sfx.open);
    stopPlayback();
    nsel = id;
    _resetCard();
    hopen = false;
    notifyListeners();
    _frame();
  }

  void _resetCard() {
    lsel = null;
    lmin = false;
    otab = null;
    attaching = false;
    recPick = false;
    recSt = null;
    vfE = null;
    vfS = null;
    lieAsk = null;
  }

  /// Closes the open card; the claim's own claims stay around it.
  void closeCard() {
    if (rec.recording) rec.cancel();
    stopPlayback();
    _resetCard();
    hopen = false;
    notifyListeners();
  }

  /// One step back: a form, the open card, then up one level.
  void up() {
    if (recPick) {
      recPick = false;
      notifyListeners();
      return;
    }
    if (attaching) {
      attachClose();
      return;
    }
    if (lsel != null || hopen) {
      closeCard();
      return;
    }
    final n = focus;
    final p = n?.parent;
    goNode(p == null || p.root ? null : p.id);
  }

  /// Expands a panel of the open claim; tapping the open one again folds it.
  /// Back a level (v4's red back button and double-tap): one step up, and from the
  /// headline itself back to its country.
  void back() {
    if (!open) return;
    if (recPick || attaching || lsel != null || hopen || nsel != null) {
      up();
    } else {
      toList();
    }
  }

  void setOtab(ClaimTab t) {
    otab = otab == t ? null : t;
    stopPlayback();
    notifyListeners();
  }

  void setLmin(bool v) {
    lmin = v;
    if (v) stopPlayback();
    notifyListeners();
  }

  /// Opens the voices on a claim.
  void showVoices(String id) {
    if (lsel != id) {
      if (nsel != id) {
        goNode(id);
      } else {
        _resetCard();
      }
      lsel = id;
    }
    otab = ClaimTab.voices;
    lmin = false;
    attaching = false;
    notifyListeners();
  }

  /// Only voices with this feeling (or status); the same one again clears it.
  void setVfE(String? e) {
    vfE = e == null || vfE == e ? null : e;
    notifyListeners();
  }

  void setVfS(Mark? m) {
    vfS = m == null || vfS == m ? null : m;
    notifyListeners();
  }

  /* ---- saving what the reader does ---- */

  /// A saved claim's marks and reports go to mapvot-api. Before a headline's claims load, its
  /// article claims exist only on this phone; outside tests, nothing is done on them.
  bool _canSave(LinkNode n) {
    if (n.persisted || _test) return true;
    toast(_offlineMsg, Ic.alert);
    return false;
  }

  static const _offlineMsg = "This headline's claims haven't loaded yet. Check your connection and try again.";

  bool _remoteVoice(LinkVoice c) => !_test && isServerId(c.id);

  /// Sends a change already shown on screen; on failure takes it back and says why.
  Future<void> _save(String storyId, Future<void> Function() send, VoidCallback undo, String failed) async {
    try {
      await send();
      if (!_disposed) unawaited(loadHeadlineMetrics(storyId));
    } catch (e) {
      if (_disposed) return;
      undo();
      _trees.remove(storyId);
      toast(_why(e, failed), Ic.alert);
      notifyListeners();
    }
  }

  String _why(Object e, String fallback) => switch (e) {
    ApiError(code: 'too_deep') => 'Claims can only go $_maxDepth levels deep.',
    ApiError(code: 'story_full') => 'This headline has as many claims as it can hold.',
    ApiError(code: 'invalid_url') => "That doesn't look like a link. Paste a full web address.",
    ApiError(code: 'parent_not_found') || ApiError(status: 404) => 'That claim is gone. Pull the map to refresh.',
    ApiError(status: 409) => 'This cycle has closed. Claims reopen with the next one.',
    ApiError(status: 429) => "You're going fast. Try again in a few minutes.",
    _ => fallback,
  };

  static const _maxDepth = 4;

  /// Reports a claim, or takes the report back. Nothing is deleted: enough reports sink it.
  void reportClaim(String id) {
    final n = root?.find(id);
    if (n == null || n.root || !_canSave(n)) return;
    n.myRep = !n.myRep;
    final on = n.myRep;
    toast(on ? 'Reported. At $claimReportLimit reports it moves below the other claims.' : 'Report taken back.', Ic.alert);
    if (!n.persisted) {
      on ? store.reps.add(id) : store.reps.remove(id);
      return;
    }
    unawaited(
      _save(n.storyId, () => _api.reportLink(id, on, country: home, rater: rater), () => n.myRep = !on, "Couldn't save your report. Try again."),
    );
  }

  void reportVoice(LinkVoice c) {
    if (!_test && !isServerId(c.id)) {
      toast('This voice is still uploading.', Ic.alert);
      return;
    }
    c.myRep = !c.myRep;
    final on = c.myRep;
    toast(on ? 'Reported. At $voiceReportLimit reports a voice drops to the bottom.' : 'Report taken back.', Ic.alert);
    if (!_remoteVoice(c)) {
      on ? store.reps.add(c.id) : store.reps.remove(c.id);
      return;
    }
    unawaited(
      _save(c.storyId, () => _api.reportVoice(c.id, on, country: home, rater: rater), () => c.myRep = !on, "Couldn't save your report. Try again."),
    );
  }

  void nextPage(String id, int delta) {
    final n = root?.find(id);
    if (n == null) return;
    final pages = pagesOf(n);
    final p = (pg[id] ?? 0).clamp(0, pages - 1);
    pg[id] = (p + delta + pages) % pages;
    notifyListeners();
  }

  /// The claim asking for the source that shows it lies, before a Lie mark is saved.
  String? lieAsk;

  void lieCancel() {
    lieAsk = null;
    notifyListeners();
  }

  /// One mark per link; the same mark again takes it back. A Lie mark on a saved claim needs
  /// [lieUrl], the source that shows it; without one this asks for it first.
  void vote(String id, Mark m, {String? lieUrl}) {
    final n = root?.find(id);
    if (n == null || !_canSave(n)) return;
    final was = n.my;
    final next = was == m ? null : m;
    if (n.persisted && next == Mark.lie && lieUrl == null) {
      lieAsk = id;
      notifyListeners();
      return;
    }
    lieAsk = null;
    _click(Sfx.vote);
    n.my = next;
    vfx = next == null || next == Mark.unrel ? null : (id: id, m: next, t: DateTime.now().millisecondsSinceEpoch);
    notifyListeners();
    if (!n.persisted) {
      if (next == null) {
        store.votes.remove(id);
      } else {
        store.votes[id] = next;
      }
      return;
    }
    unawaited(
      _save(n.storyId, () => _api.mark(id, next == null ? null : markKey(next), lieUrl: lieUrl, country: home, rater: rater), () {
        n.my = was;
        vfx = null;
      }, "Couldn't save your vote. Try again."),
    );
  }

  /// Opens the form to add a claim to the open claim, else to the claim whose claims are
  /// showing, else to the headline. It opens inside that card.
  void attachOpen([Side? s]) {
    if (s != null) side = s;
    if (lsel == null) {
      if (nsel != null) {
        lsel = nsel;
      } else {
        hopen = true;
      }
    }
    lmin = false;
    recPick = false;
    mapOnly = false;
    attaching = true;
    notifyListeners();
  }

  void attachClose() {
    attaching = false;
    notifyListeners();
  }

  void setSide(Side s) {
    side = s;
    notifyListeners();
  }

  /// Links a source to the selected link (or the headline). A link already on the map
  /// counts as +1 there instead of a copy. Returns false (after a toast) for a bad link.
  bool attach(String raw) {
    final st = story, r = root;
    if (st == null || r == null) return false;
    final url = cleanUrl(raw);
    if (url == null) {
      toast('That doesn\'t look like a link. Paste a full web address.', Ic.alert);
      return false;
    }
    final to = selected ?? r;
    // The API keeps every claim; on the phone only until the headline's claims load (tests).
    if (!_test) {
      if (!to.root && !to.persisted) {
        toast(_offlineMsg, Ic.alert);
        return false;
      }
      attaching = false;
      notifyListeners();
      unawaited(_attachSaved(st.id, to.root ? null : to.id, side, url));
      return true;
    }
    final key = normUrl(url);
    final hit = r.all.where((x) => !x.root && normUrl(x.url) == key).firstOrNull;
    attaching = false;
    if (hit != null) {
      hit.plus++;
      store.plus[hit.id] = hit.plus;
      _showClaim(hit, false);
    } else {
      final id = '${to.id}${to.root ? '-u' : '.u'}${DateTime.now().millisecondsSinceEpoch}';
      store.added.add(AddedLink(id: id, story: st.id, parent: to.id, side: side, url: url, from: home, at: DateTime.now()));
      _trees.remove(st.id);
      final n = tree(st.id)?.find(id);
      if (n != null) _showClaim(n, true);
    }
    notifyListeners();
    _frame();
    return true;
  }

  Future<void> _attachSaved(String storyId, String? parentId, Side sd, String url) async {
    try {
      final (id, created) = await _api.addLink(storyId, url: url, against: sd == Side.against, parentId: parentId, country: home, rater: rater);
      if (_disposed) return;
      // Wait for the claims to come back with it, then show it where it landed.
      await loadHeadlineMetrics(storyId);
      while (!_disposed && headlineLoading.contains(storyId)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (_disposed || storyId != this.storyId) return;
      final n = root?.find(id);
      if (n == null) {
        toast(created ? 'Claim added.' : 'Already on the map. Counted as +1 there.', Ic.link);
      } else {
        _showClaim(n, created);
      }
      notifyListeners();
      _frame();
    } catch (e) {
      if (_disposed) return;
      toast(_why(e, "Couldn't add your claim. Try again."), Ic.alert);
    }
  }

  /// Moves to a claim just added (or counted +1) and flashes it.
  void _showClaim(LinkNode n, bool created) {
    final parent = n.parent!;
    nsel = parent.root ? null : parent.id;
    _resetCard();
    hopen = false;
    pg[parent.id] = math.max(0, sidePage(parent, n.side, 0).all.indexOf(n)) ~/ perSide;
    _flash(n.id);
    toast(created ? 'Claim added. Tap it to vote or add a voice.' : 'Already on the map. Counted as +1 there.', Ic.link);
  }

  void _flash(String id) {
    flash = id;
    _flashT?.cancel();
    _flashT = Timer(const Duration(milliseconds: 2400), () {
      flash = null;
      notifyListeners();
    });
  }

  void _clearLink() {
    nsel = null;
    _resetCard();
    hopen = false;
    flash = null;
  }

  /// Stops recording and playback and closes any open link.
  void stopMedia() {
    if (rec.recording) rec.cancel();
    stopPlayback();
    _clearLink();
  }

  /* ---- recording and playback ---- */

  String? _recOn;
  Mark? _recSt;

  /// Before recording: pick the status to tag the voice with.
  void recPickOpen() {
    final n = selected;
    if (n == null) return;
    if (voicesLeft(n) == 0) {
      toast('$voiceLimit voices on this claim in 30 minutes. Next one in ${mmss(nextVoiceIn(n))}.', Ic.clock);
      return;
    }
    stopPlayback();
    attaching = false;
    recPick = true;
    recSt = null;
    notifyListeners();
  }

  void setRecSt(Mark m) {
    recSt = m;
    notifyListeners();
  }

  /// Records a 20-second voice on the open claim, tagged with the picked status.
  void recStart() {
    final n = selected;
    if (n == null || rec.recording) return;
    if (voicesLeft(n) == 0) {
      recPickOpen();
      return;
    }
    stopPlayback();
    _recOn = n.id;
    _recSt = recSt;
    recPick = false;
    attaching = false;
    notifyListeners();
    // The start beep plays first, so the recording doesn't pick it up.
    _sfx.play(Sfx.recStart);
    Future.delayed(Duration(milliseconds: Sounds.enabled ? Sounds.startMs + 60 : 0), () async {
      if (_disposed || _recOn != n.id) return;
      try {
        await rec.start();
      } catch (_) {
        if (_disposed) return;
        _recOn = null;
        toast('Could not record. Allow microphone access and try again.', Ic.mic);
      }
    });
  }

  void recStop() => rec.stop();

  void _recorded(Recording r) {
    final n = _recOn == null ? null : root?.find(_recOn!);
    _recOn = null;
    final st = story;
    _sfx.play(Sfx.recStop);
    if (n == null || st == null) return;
    if (r.path == null && !_test) {
      toast('No audio was recorded. Please try again.', Ic.mic);
      return;
    }
    final c = LinkVoice(
      id: 'me-${DateTime.now().millisecondsSinceEpoch}',
      storyId: st.id,
      linkId: n.id,
      cc: home,
      emo: emotionFor(_recSt, n.side),
      st: _recSt,
      dur: math.max(1, (r.ms / 1000).round()),
      exp: DateTime.now().add(const Duration(minutes: 30)),
      cap: r.path == null ? 'Simulated clip: no microphone was available.' : '',
      path: r.path,
      mine: true,
    );
    _mine.insert(0, c);
    lsel = n.id;
    otab = ClaimTab.voices;
    vfE = null;
    vfS = null;
    notifyListeners();
    if (r.path != null) _upload(c);
  }

  Future<void> _upload(LinkVoice c) async {
    c.state = ClipState.uploading;
    c.prog = 0;
    notifyListeners();
    // The request reports no progress; ease towards 90% until it answers.
    final t = Timer.periodic(const Duration(milliseconds: 120), (_) {
      c.prog += (0.9 - c.prog) * 0.08;
      notifyListeners();
    });
    PublishResult? res;
    try {
      final bytes = await File(c.path!).readAsBytes();
      final n = root?.find(c.linkId);
      res = await _api.publishVoice(
        c.storyId,
        bytes,
        mime: 'audio/mp4',
        ms: c.dur * 1000,
        emotion: c.emo,
        country: c.cc,
        picks: const [],
        rater: rater,
        status: c.st == null ? null : markKey(c.st!),
        linkId: c.linkId,
        linkUrl: n?.url,
      );
    } catch (_) {}
    t.cancel();
    final v = res?.voice;
    if (v != null) {
      c
        ..id = v.id
        ..exp = v.exp
        ..url = v.url
        ..state = ClipState.live
        ..prog = 1;
      _sfx.play(Sfx.posted);
      toast('Posted. It disappears in 30 minutes.', Ic.mic);
      unawaited(loadHeadlineMetrics(c.storyId));
    } else {
      c.state = ClipState.failed;
      _sfx.play(Sfx.failed);
      toast(switch (res?.status) {
        429 => "You've shared a lot of clips. Try again in a few minutes.",
        409 => 'This cycle has closed. Voices reopen with the next one.',
        _ => "Upload failed. It's saved on this phone: tap Retry.",
      }, Ic.alert);
    }
    notifyListeners();
  }

  void retry(LinkVoice c) {
    if (c.path != null) _upload(c);
  }

  void drop(LinkVoice c) {
    if (playing == c.id) stopPlayback();
    _mine.remove(c);
    try {
      if (c.path != null) File(c.path!).deleteSync();
    } catch (_) {}
    toast('Voice deleted.', Ic.x);
    notifyListeners();
  }

  bool _playerUsed = false;

  void stopPlayback() {
    if (_playerUsed) _player.stop();
    if (playing != null) {
      playing = null;
      notifyListeners();
    }
  }

  Future<void> play(LinkVoice c) async {
    final was = playing;
    stopPlayback();
    if (was == c.id || c.state != ClipState.live || (c.path == null && c.url == null)) return;
    playing = c.id;
    notifyListeners();
    if (c.path != null || c.url != null) {
      _playerUsed = true;
      try {
        // Our own clip plays from the phone rather than re-downloading it.
        if (c.path != null) {
          await _player.setFilePath(c.path!);
        } else {
          await _player.setUrl(c.url!);
        }
        if (playing != c.id) return; // stopped while loading
        await _player.play();
      } catch (_) {
        if (playing == c.id) {
          playing = null;
          notifyListeners();
        }
      }
    }
  }

  /* ---- layout and camera ---- */

  void setBand(double top, double bottom) {
    if ((top - bandTop).abs() < 2 && (bottom - bandBottom).abs() < 2) return;
    bandTop = top;
    bandBottom = bottom;
    notifyListeners();
    _frame();
  }

  void _frame() => WidgetsBinding.instance.addPostFrameCallback((_) => globe?.frame());

  void toast(String msg, [Ic icon = Ic.check]) {
    _toastT?.cancel();
    toastMsg = ToastMsg(msg, icon);
    notifyListeners();
    _toastT = Timer(const Duration(milliseconds: 2600), () {
      toastMsg = null;
      notifyListeners();
    });
  }

  void retryLoad() {
    loading = true;
    error = null;
    notifyListeners();
    load();
  }

  void _savePrefs() => _sp?.setString(_prefsKey, jsonEncode({'home': home, 'welcomed': welcomed}));

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _poll?.cancel();
    _voicePoll?.cancel();
    _toastT?.cancel();
    _flashT?.cancel();
    _trendT?.cancel();
    anchor.dispose();
    _playSub?.cancel();
    rec.dispose();
    _sfx.dispose();
    if (_playerUsed || _playSub != null) _player.dispose();
    super.dispose();
  }
}

/// Angle between two points on the globe, in degrees.
double angDist(double a, double b, double c, double d) {
  const r = math.pi / 180;
  return math.acos(math.min(1.0, math.sin(a * r) * math.sin(c * r) + math.cos(a * r) * math.cos(c * r) * math.cos((b - d) * r))) / r;
}

/// Gives every widget below it access to [AppState] and rebuilds them when it changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
