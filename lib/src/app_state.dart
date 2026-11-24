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
import 'icons.dart';
import 'links.dart';
import 'models.dart';
import 'recorder.dart';
import 'sfx.dart';

enum Appearance { auto, light, dark }

/// What the globe shows for an open headline: its mind map of links, or its history.
enum Lens { map, history }

/// What the dock shows for a link: its six marks, or its voices.
enum DockTab { vote, voices }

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

  /// Zooms in on a spot (a group of countries).
  void zoomIn(double lat, double lng);
}

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState() {
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  /// For widget tests: no storage, network, audio or timers; feed stories with [debugSeed].
  @visibleForTesting
  AppState.test() {
    rater = '00000000-0000-4000-8000-000000000000';
    loading = false;
    welcome = false;
  }

  final _api = Api();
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

  /// The link whose own links are showing (null: the headline's).
  String? nsel;

  /// A link tapped once: its marks show in the dock; a second tap opens its links.
  String? lsel;
  DockTab ntab = DockTab.vote;
  bool attaching = false;
  Side side = Side.against;

  /// Page of links shown around each link.
  final Map<String, int> pg = {};
  bool picker = false;
  bool zout = false;

  /// Day picked on the history scrubber, 0..6 (6 is today).
  int hday = histDays - 1;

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
  final Map<String, (int, List<LinkVoice>)> _samples = {};
  String? playing;
  late final Recorder rec = Recorder(_recorded);
  final _sfx = Sounds();

  Timer? _tick, _poll, _voicePoll, _toastT, _playT, _flashT;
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
    store = LinkStore.decode(sp.getString(_linksKey), DateTime.now());
    notifyListeners();

    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => load());
    _voicePoll = Timer.periodic(const Duration(seconds: 30), (_) => loadVoices());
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
      final r = await _api.voices();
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
    final root = buildTree(s, store);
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

  /// The link the dock is about: the one tapped once, else the open one (not the headline).
  LinkNode? get selected {
    final r = root;
    if (r == null) return null;
    final id = lsel ?? nsel;
    return id == null ? null : r.find(id);
  }

  Geo? get geo {
    final s = story, r = root, f = focus;
    if (s == null || r == null || f == null) return null;
    return buildGeo(s, r, f, pg, (n) => clipsOn(n).length);
  }

  /* ---- voices on links ---- */

  List<LinkVoice> _sampleFor(LinkNode root) {
    final slot = now.millisecondsSinceEpoch ~/ 600000;
    final c = _samples[root.id];
    if (c != null && c.$1 == slot) return c.$2;
    final L = sampleClips(root, now);
    _samples[root.id] = (slot, L);
    return L;
  }

  /// Voices on a link: the reader's own first (expired ones stay, marked), then public
  /// clips, then sample clips still alive.
  List<LinkVoice> clipsOn(LinkNode n) {
    if (n.root) return const [];
    final r = tree(n.storyId);
    final mine = _mine.where((c) => c.linkId == n.id);
    final ids = {for (final c in mine) c.id};
    return [
      ...mine,
      ..._pub.where((c) => c.linkId == n.id && !ids.contains(c.id) && c.exp.isAfter(now)),
      if (r != null) ..._sampleFor(r).where((c) => c.linkId == n.id && c.exp.isAfter(now)),
    ];
  }

  int voicesOnStory(LinkNode root) => root.all.fold(0, (a, n) => a + clipsOn(n).length);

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
    lens = Lens.map;
    picker = false;
    zout = false;
    pg.clear();
    hday = histDays - 1;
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
    lens = l;
    notifyListeners();
    _frame();
  }

  void setHday(int d) {
    hday = d;
    notifyListeners();
  }

  /// A tap on the globe itself: closes a selected link, or picks the nearest country with issues.
  void tapGlobe(double lat, double lng) {
    if (welcome) return;
    if (open) {
      if (lsel != null) {
        lsel = null;
        ntab = DockTab.vote;
        stopPlayback();
        notifyListeners();
      }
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

  void zoomCluster(double lat, double lng) {
    _click(Sfx.tap);
    globe?.zoomIn(lat, lng);
  }

  /* ---- links ---- */

  /// First tap on a link selects it (its marks show); a second tap opens its own links.
  void tapLink(String id) {
    final r = root;
    final n = r?.find(id);
    if (r == null || n == null) return;
    attaching = false;
    flash = null;
    if (n.root) {
      goNode(null);
      return;
    }
    if (id == nsel) {
      if (lsel != null) {
        lsel = null;
        ntab = DockTab.vote;
        notifyListeners();
      }
      return;
    }
    if (lsel != id) {
      _click(Sfx.tap);
      lsel = id;
      ntab = DockTab.vote;
      notifyListeners();
      return;
    }
    goNode(id);
  }

  /// Opens a link's own links (null: the headline's) and zooms the map to it.
  void goNode(String? id) {
    _click(Sfx.open);
    stopPlayback();
    nsel = id;
    lsel = null;
    ntab = DockTab.vote;
    attaching = false;
    notifyListeners();
    _frame();
  }

  /// Opens the selected link's own links.
  void deeper() {
    if (lsel != null) goNode(lsel);
  }

  /// Closes the selected link, or goes up one level.
  void up() {
    if (lsel != null) {
      lsel = null;
      ntab = DockTab.vote;
      notifyListeners();
      return;
    }
    final n = focus;
    final p = n?.parent;
    goNode(p == null || p.root ? null : p.id);
  }

  void setNtab(DockTab t) {
    ntab = t;
    stopPlayback();
    notifyListeners();
  }

  /// Opens the voices on a link.
  void showVoices(String id) {
    if (id != nsel) lsel = id;
    ntab = DockTab.voices;
    attaching = false;
    notifyListeners();
  }

  void nextPage(String id, int delta) {
    final n = root?.find(id);
    if (n == null) return;
    final pages = pagesOf(n);
    final p = (pg[id] ?? 0).clamp(0, pages - 1);
    pg[id] = (p + delta + pages) % pages;
    notifyListeners();
  }

  /// One mark per link; the same mark again takes it back.
  void vote(String id, Mark m) {
    final n = root?.find(id);
    if (n == null) return;
    _click(Sfx.vote);
    n.my = n.my == m ? null : m;
    if (n.my == null) {
      store.votes.remove(id);
    } else {
      store.votes[id] = n.my!;
    }
    _saveLinks();
    notifyListeners();
  }

  void attachOpen([Side? s]) {
    if (s != null) side = s;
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
    final key = normUrl(url);
    final hit = r.all.where((x) => !x.root && normUrl(x.url) == key).firstOrNull;
    attaching = false;
    if (hit != null) {
      hit.plus++;
      store.plus[hit.id] = hit.plus;
      _saveLinks();
      final parent = hit.parent!;
      nsel = parent.root ? null : parent.id;
      lsel = null;
      ntab = DockTab.vote;
      pg[parent.id] = sidePage(parent, hit.side, 0).all.indexOf(hit) ~/ perSide;
      _flash(hit.id);
      toast('Already on the map. Counted as +1 there.', Ic.link);
    } else {
      final id = '${to.id}${to.root ? '-u' : '.u'}${DateTime.now().millisecondsSinceEpoch}';
      store.added.add(AddedLink(id: id, story: st.id, parent: to.id, side: side, url: url, from: home, at: DateTime.now()));
      _saveLinks();
      _trees.remove(st.id);
      nsel = to.root ? null : to.id;
      lsel = null;
      ntab = DockTab.vote;
      pg[to.id] = 0;
      _flash(id);
      toast('Linked. Tap it to vote or add a voice.', Ic.link);
    }
    notifyListeners();
    _frame();
    return true;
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
    lsel = null;
    ntab = DockTab.vote;
    attaching = false;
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

  /// Records a 20-second voice on the selected link.
  void recStart() {
    final n = selected;
    if (n == null || rec.recording) return;
    stopPlayback();
    _recOn = n.id;
    attaching = false;
    notifyListeners();
    // The start beep plays first, so the recording doesn't pick it up.
    _sfx.play(Sfx.recStart);
    Future.delayed(Duration(milliseconds: Sounds.enabled ? Sounds.startMs + 60 : 0), rec.start);
  }

  void recStop() => rec.stop();

  void _recorded(Recording r) {
    final n = _recOn == null ? null : root?.find(_recOn!);
    _recOn = null;
    final st = story;
    _sfx.play(Sfx.recStop);
    if (n == null || st == null) return;
    final c = LinkVoice(
      id: 'me-${DateTime.now().millisecondsSinceEpoch}',
      storyId: st.id,
      linkId: n.id,
      cc: home,
      emo: emotionFor(n),
      dur: math.max(1, (r.ms / 1000).round()),
      exp: DateTime.now().add(const Duration(minutes: 30)),
      cap: r.path == null ? 'Simulated clip: no microphone was available.' : '',
      path: r.path,
      mine: true,
    );
    _mine.insert(0, c);
    if (n.id != nsel) lsel = n.id;
    ntab = DockTab.voices;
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
    toast('LinkVoice deleted.', Ic.x);
    notifyListeners();
  }

  bool _playerUsed = false;

  void stopPlayback() {
    _playT?.cancel();
    if (_playerUsed) _player.stop();
    if (playing != null) {
      playing = null;
      notifyListeners();
    }
  }

  Future<void> play(LinkVoice c) async {
    final was = playing;
    stopPlayback();
    if (was == c.id || c.state != ClipState.live) return;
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
    } else {
      // Sample clips have no audio; the waveform plays for the clip's length.
      _playT = Timer(Duration(seconds: c.dur), () {
        if (playing == c.id) {
          playing = null;
          notifyListeners();
        }
      });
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

  void _saveLinks() => _sp?.setString(_linksKey, store.encode());

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _poll?.cancel();
    _voicePoll?.cancel();
    _toastT?.cancel();
    _playT?.cancel();
    _flashT?.cancel();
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
