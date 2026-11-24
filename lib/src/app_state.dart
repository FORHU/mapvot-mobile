// App state: stories from mapvot-api, navigation, preferences and the viewer's own
// clips, picks and evidence. One ChangeNotifier, read by every screen.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';
import 'icons.dart';
import 'models.dart';
import 'sample.dart';

enum Screen { boot, welcome, globe, search, voices, voice, pulse, replay, evidence }

enum Sheet { story, settings }

enum EvType { refute, modify, support }

enum Appearance { light, dark, auto }

enum GlobeMode { boot, welcome, globe, story, settings, replay, voice, solid }

enum ZoomKind { focus, home, overview }

class Layers {
  const Layers({this.heat = true, this.pop = true, this.arcs = true, this.cib = true});
  final bool heat, pop, arcs, cib;

  Layers copyWith({bool? heat, bool? pop, bool? arcs, bool? cib}) =>
      Layers(heat: heat ?? this.heat, pop: pop ?? this.pop, arcs: arcs ?? this.arcs, cib: cib ?? this.cib);

  Map<String, bool> toJson() => {'heat': heat, 'pop': pop, 'arcs': arcs, 'cib': cib};

  factory Layers.fromJson(Object? j) {
    final m = j is Map ? j : const {};
    bool b(String k) => m[k] is bool ? m[k] as bool : true;
    return Layers(heat: b('heat'), pop: b('pop'), arcs: b('arcs'), cib: b('cib'));
  }
}

class Evidence {
  Evidence(this.type, this.url);
  final EvType type;
  final String url;
}

class ToastMsg {
  ToastMsg(this.msg, this.icon) : key = DateTime.now().microsecondsSinceEpoch;
  final String msg;
  final Ic icon;
  final int key;
}

/// Implemented by the globe widget.
abstract class GlobeHandle {
  void fly(double lat, double lng, ZoomKind kind);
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
  // Totals returned right after the reader rates, shown until the next poll includes them.
  final Map<String, (DateTime, RatingSummary)> _fresh = {};
  DateTime? _loadedAt;
  List<Story> _raw = const [];

  List<Story> get deck => stories.take(20).toList();

  /* ---- navigation ---- */
  Screen screen = Screen.boot;
  Sheet? sheet;
  String? _storyId;
  String? replayStory;
  double freeTop = 300;

  Story? get story => (_storyId != null ? byId[_storyId] : null) ?? (stories.isEmpty ? null : stories.first);

  /* ---- preferences ---- */
  String home = 'PH';
  String mapStyle = 'day';
  Layers layers = const Layers();
  bool welcomed = false;
  Appearance themeMode = Appearance.auto;

  /// This device's random id for ratings (rating again replaces the earlier picks).
  String rater = '';

  /* ---- filters, voices, picks ---- */
  String cat = 'All';
  String q = '';
  String vf = 'all';
  final List<Voice> _myVoices = [];
  List<Voice> _sample = const [];
  // Public clips from mapvot-api; null until the first answer.
  List<Voice>? _pub;

  /// True while other people's clips are generated samples (API without voice support).
  bool voicesAreSample = false;
  int _sampleSlot = -1;
  String? playing;
  final Map<String, List<String>> myPicks = {};
  final Map<String, List<Evidence>> evidence = {};
  ToastMsg? toastMsg;

  Timer? _tick, _poll, _voicePoll, _toastT, _playT;
  StreamSubscription<PlayerState>? _playSub;

  static const _prefsKey = 'mapvot:prefs';
  static const _raterKey = 'mapvot:rater';

  Future<void> _init() async {
    final sp = _sp = await SharedPreferences.getInstance();
    Map<String, dynamic> saved = {};
    try {
      saved = jsonDecode(sp.getString(_prefsKey) ?? '{}') as Map<String, dynamic>;
    } catch (_) {}
    // First run: guess the home country from the phone's locale (en-PH → PH).
    final region = PlatformDispatcher.instance.locale.countryCode?.toUpperCase();
    final h = saved['home'] as String?;
    home = h != null && countries.containsKey(h) ? h : (region != null && countries.containsKey(region) ? region : 'PH');
    themeMode = Appearance.values.firstWhere((m) => m.name == saved['theme'], orElse: () => Appearance.auto);
    final darkNow =
        themeMode == Appearance.dark || (themeMode == Appearance.auto && PlatformDispatcher.instance.platformBrightness == Brightness.dark);
    mapStyle = (saved['mapStyle'] as String?) ?? (darkNow ? 'night' : 'day');
    layers = Layers.fromJson(saved['layers']);
    welcomed = saved['welcomed'] == true;
    rater = sp.getString(_raterKey) ?? const Uuid().v4();
    await sp.setString(_raterKey, rater);

    screen = welcomed ? Screen.globe : Screen.welcome;
    notifyListeners();

    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      now = DateTime.now();
      _rebuildVoices();
      notifyListeners();
    });
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => load());
    _voicePoll = Timer.periodic(const Duration(seconds: 30), (_) => loadVoices());
    _playSub = _player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed) {
        playing = null;
        notifyListeners();
      }
    });
    await Future.wait([load(), loadVoices()]);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      load();
      loadVoices();
    }
  }

  /// Polls the public clips. Until the API serves them (older deploys), others' clips
  /// are generated samples, which the UI tags "Sample".
  Future<void> loadVoices() async {
    try {
      final r = await _api.voices();
      voicesAreSample = !r.supported;
      _pub = r.supported ? r.voices : null;
      notifyListeners();
    } catch (_) {
      // offline or a blip: keep the last list
    }
  }

  Future<void> load() async {
    try {
      final r = await _api.clusters();
      _raw = r.stories;
      cycle = r.cycle;
      error = null;
      _loadedAt = DateTime.now();
      _fresh.removeWhere((_, v) => v.$1.isBefore(_loadedAt!));
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    }
    loading = false;
    _applyStories();
    final first = _framed == false && screen == Screen.globe && stories.isNotEmpty;
    notifyListeners();
    if (first) frameFirst();
  }

  @visibleForTesting
  void debugSeed(List<Story> s, Cycle? c, {Screen screen = Screen.globe}) {
    _raw = s;
    cycle = c;
    this.screen = screen;
    _applyStories();
    notifyListeners();
  }

  void _applyStories() {
    stories = [for (final s in _raw) _fresh.containsKey(s.id) ? s.withRatings(_fresh[s.id]!.$2) : s]..sort(byHeat);
    byId = {for (final s in stories) s.id: s};
    _sampleSlot = -1;
    _rebuildVoices();
  }

  void _rebuildVoices() {
    // Sample clips refresh every 10 minutes.
    final slot = now.millisecondsSinceEpoch ~/ 600000;
    if (slot != _sampleSlot) {
      _sampleSlot = slot;
      _sample = sampleVoices(stories, DateTime.fromMillisecondsSinceEpoch(slot * 600000));
    }
  }

  /// Live clips: the viewer's own first, then everyone else's (public, or samples when the
  /// API has no voices yet); expired clips drop out.
  List<Voice> get voices {
    final mine = {for (final v in _myVoices) v.id};
    final others = voicesAreSample ? _sample : (_pub ?? const <Voice>[]);
    return [..._myVoices, ...others.where((v) => !mine.contains(v.id))].where((v) => v.exp.isAfter(now)).toList();
  }

  /* ---- preferences ---- */

  void setPrefs({String? home, String? mapStyle, Layers? layers, bool? welcomed, Appearance? theme}) {
    if (home != null) this.home = home;
    if (mapStyle != null) this.mapStyle = mapStyle;
    if (layers != null) this.layers = layers;
    if (welcomed != null) this.welcomed = welcomed;
    if (theme != null) themeMode = theme;
    _sp?.setString(
      _prefsKey,
      jsonEncode({'home': this.home, 'mapStyle': this.mapStyle, 'layers': this.layers.toJson(), 'welcomed': this.welcomed, 'theme': themeMode.name}),
    );
    notifyListeners();
  }

  /* ---- navigation ---- */

  bool _framed = false;

  void go(Screen s) {
    stopPlayback();
    screen = s;
    sheet = null;
    notifyListeners();
    final st = story;
    if (s == Screen.globe && st != null) _later(() => focusStory(st));
    if (s == Screen.globe) frameFirst();
  }

  void setSheet(Sheet? s) {
    sheet = s;
    notifyListeners();
  }

  void selectStory(String id, {bool expand = false, bool fly = true}) {
    stopPlayback();
    _storyId = id;
    screen = Screen.globe;
    sheet = expand ? Sheet.story : null;
    notifyListeners();
    final s = byId[id];
    if (s != null && fly) _later(() => focusStory(s));
  }

  /// A tap on a globe dot or headline card: first tap selects, second opens the story.
  void onPin(String id) {
    if (screen == Screen.globe && sheet == null && story?.id == id) {
      setSheet(Sheet.story);
    } else {
      selectStory(id);
    }
  }

  /// First data load: frame the top story once the user is on the globe.
  void frameFirst() {
    if (_framed || screen != Screen.globe || stories.isEmpty) return;
    _framed = true;
    final s = stories.first;
    Timer(const Duration(milliseconds: 300), () => focusStory(s));
  }

  void focusStory(Story s) => globe?.fly(s.lat, s.lng, ZoomKind.focus);

  void flyHome() {
    final c = countries[home];
    if (c != null) globe?.fly(c.$2, c.$3, ZoomKind.home);
  }

  void flyOverview() => globe?.fly(20, 115, ZoomKind.overview);

  void setFreeTop(double v) {
    if ((v - freeTop).abs() < 1) return;
    freeTop = v;
    notifyListeners();
  }

  void setReplayStory(String? id) {
    replayStory = id;
    notifyListeners();
  }

  void setCat(String c) {
    cat = c;
    notifyListeners();
  }

  void setQ(String v) {
    q = v;
    notifyListeners();
  }

  void setVf(String v) {
    vf = v;
    notifyListeners();
  }

  void toast(String msg, [Ic icon = Ic.check]) {
    _toastT?.cancel();
    toastMsg = ToastMsg(msg, icon);
    notifyListeners();
    _toastT = Timer(const Duration(milliseconds: 2400), () {
      toastMsg = null;
      notifyListeners();
    });
  }

  GlobeMode get globeMode => switch (screen) {
    Screen.boot => GlobeMode.boot,
    Screen.globe => switch (sheet) {
      Sheet.story => GlobeMode.story,
      Sheet.settings => GlobeMode.settings,
      null => GlobeMode.globe,
    },
    Screen.welcome => GlobeMode.welcome,
    Screen.replay => GlobeMode.replay,
    Screen.voice => GlobeMode.voice,
    _ => GlobeMode.solid,
  };

  /* ---- voices ---- */

  void addVoice(Voice v) {
    _myVoices.insert(0, v);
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

  Future<void> play(Voice v) async {
    final was = playing;
    stopPlayback();
    if (was == v.id) return;
    playing = v.id;
    notifyListeners();
    if (v.path != null || v.url != null) {
      _playerUsed = true;
      try {
        // Our own clip plays from the device rather than re-downloading it.
        if (v.path != null) {
          await _player.setFilePath(v.path!);
        } else {
          await _player.setUrl(v.url!);
        }
        if (playing != v.id) return; // stopped while loading
        await _player.play();
      } catch (_) {
        if (playing == v.id) {
          playing = null;
          notifyListeners();
        }
      }
    } else {
      // Sample clips have no audio; the waveform plays for the clip's length.
      _playT = Timer(Duration(seconds: v.dur), () {
        if (playing == v.id) {
          playing = null;
          notifyListeners();
        }
      });
    }
  }

  /// Uploads a recorded clip so everyone can hear it for 30 minutes.
  /// Returns null (after a toast) if it wasn't shared.
  Future<Voice?> publishVoice(String storyId, String path, int ms, String emotion, List<String> picks) async {
    try {
      final bytes = await File(path).readAsBytes();
      final r = await _api.publishVoice(storyId, bytes, mime: 'audio/mp4', ms: ms, emotion: emotion, country: home, picks: picks, rater: rater);
      switch (r.status) {
        case 404:
          toast("Voice sharing isn't live on the server yet. Only you can hear this clip.", Ic.alert);
          return null;
        case 429:
          toast("You've shared a lot of clips. Try again in a few minutes.", Ic.alert);
          return null;
        case 409:
          toast('This cycle has closed. Voices reopen with the next one.', Ic.clock);
          return null;
      }
      final v = r.voice;
      if (v == null) throw Exception('HTTP ${r.status}');
      loadVoices();
      return v;
    } catch (_) {
      toast("Couldn't share your clip. Only you can hear it.", Ic.alert);
      return null;
    }
  }

  /* ---- ratings and evidence ---- */

  /// Saves the reader's two picks to mapvot-api. Returns false (after a toast) if it didn't save.
  Future<bool> rate(String storyId, List<String> picks, String lieUrl) async {
    try {
      final r = await _api.rate(storyId, picks, rater, lieUrl: lieUrl);
      if (r.status == 409) {
        toast('This cycle has closed. Ratings reopen with the next one.', Ic.clock);
        return false;
      }
      if (r.status == 429) {
        toast('Too many ratings from here. Try again in a few minutes.', Ic.alert);
        return false;
      }
      if (!r.ok) throw Exception('HTTP ${r.status}');
      myPicks[storyId] = picks;
      if (r.ratings != null) {
        _fresh[storyId] = (DateTime.now(), r.ratings!);
        _applyStories();
      }
      notifyListeners();
      return true;
    } catch (_) {
      toast("Couldn't save your rating. Check your connection and try again.", Ic.alert);
      return false;
    }
  }

  void addEvidence(String storyId, Evidence e) {
    evidence[storyId] = [e, ...?evidence[storyId]].take(4).toList();
    notifyListeners();
  }

  void _later(VoidCallback f) => WidgetsBinding.instance.addPostFrameCallback((_) => f());

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _poll?.cancel();
    _voicePoll?.cancel();
    _toastT?.cancel();
    _playT?.cancel();
    _playSub?.cancel();
    if (_playerUsed || _playSub != null) _player.dispose();
    super.dispose();
  }
}

/// Gives every widget below it access to [AppState] and rebuilds them when it changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
