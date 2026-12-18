// The Mapbox globe and everything pinned to it (MapVot v4):
// - satellite for the world view; two-tone (navy sea, pale-blue land, light relief) once a
//   country or headline is picked
// - one round flag per country with news; close neighbours merge into a numbered bubble that
//   zooms in just enough to split them
// - a news card on every country in view, cycling through its issues every 4 seconds
// - the chosen country's headlines popped out around its flag
// - an open headline's mind map: claims in a ring (2 Against left, 2 Support right) around
//   the city; cards grow and shrink with the map (up to 1.5×) and turn into dots when zoomed
//   out; an open card blurs and pushes back everything else
// - on the History page, each country's glow blending its votes, claims or feelings.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, PictureRecorder;

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Visibility, Size;

import '../api.dart';
import '../app_state.dart';
import '../geo.dart';
import '../glyphs.dart';
import '../history.dart';
import '../icons.dart';
import '../links.dart';
import '../models.dart';
import '../visual_utils.dart' show visualRandom;
import '../theme.dart';
import 'claim_card.dart';
import 'parts.dart';

// NASA Black Marble (VIIRS city lights) via GIBS: free, no key. Shown in dark mode, since
// Standard Satellite's own night preset only restyles labels, not the imagery.
const _nightTiles =
    'https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/VIIRS_Black_Marble/default/2016-01-01/GoogleMapsCompatible_Level8/{z}/{y}/{x}.png';
const _nightSrc = 'night';
const _lNight = 'night-lights';

// v4 two-tone globe: once a country or headline is picked, the satellite globe fades to navy
// sea and pale-blue land with light relief, so the cards stand out.
const _ttWorld = 'tt-world', _ttLand = 'tt-land', _ttDem = 'tt-dem';
const _lSea = 'tt-sea', _lLand = 'tt-land-fill', _lRelief = 'tt-relief';
const _ttWorldJson =
    '{"type":"FeatureCollection","features":['
    '{"type":"Feature","properties":{},"geometry":{"type":"Polygon","coordinates":[[[-180,-85],[0,-85],[0,85],[-180,85],[-180,-85]]]}},'
    '{"type":"Feature","properties":{},"geometry":{"type":"Polygon","coordinates":[[[0,-85],[180,-85],[180,85],[0,85],[0,-85]]]}}]}';
const _reliefOn = 0.35;

/// Mapbox globe diameter is worldSize / π, with worldSize = 512 · 2^zoom.
double _zoomForDiameter(double px) => math.log(px * math.pi / 512) / math.ln2;

const _cardFull = Size(200, 113), _cardSm = Size(168, 52);
const _tcW = 150.0, _tcH = 62.0;

/// Neighbouring pins closer than this merge into one bubble.
const _groupPx = 34.0;

class GlobeView extends StatefulWidget {
  const GlobeView({super.key});

  @override
  State<GlobeView> createState() => _GlobeViewState();
}

class _GlobeViewState extends State<GlobeView> implements GlobeHandle {
  MapboxMap? _map;
  bool _ready = false;
  bool _interacted = false;
  Size _size = Size.zero;
  late AppState _app;
  Timer? _spin, _tapT;
  ViewportState? _viewport;
  StreamSubscription<Object?>? _panSub;

  // Camera, kept from the last camera event.
  double _zoom = 1;
  (double, double) _centre = (22, 125);
  DateTime _camAt = DateTime(0);

  // Screen positions of everything pinned to the map, from the last projection.
  Map<String, Offset> _px = {};
  bool _busy = false, _again = false;

  /// What was last projected, so a rebuild only re-projects when the pinned points change.
  String _sig = '';
  bool? _sDark;

  /// Card size each country's card had last frame, so cards don't flip size mid-move.
  final Map<String, Size?> _mode = {};
  DateTime? _lastTap;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = AppScope.of(context);
    _app.globe = this;
  }

  @override
  void dispose() {
    _spin?.cancel();
    _tapT?.cancel();
    _panSub?.cancel();
    if (_app.globe == this) _app.globe = null;
    super.dispose();
  }

  /* ---------------- camera ---------------- */

  MbxEdgeInsets get _pad {
    final h = _size.height;
    final top = _app.bandTop.clamp(0.0, h * 0.7);
    final bottom = (h - _app.bandBottom).clamp(0.0, h * 0.7);
    return MbxEdgeInsets(top: top, left: 0, bottom: bottom, right: 0);
  }

  double get _baseZoom => _zoomForDiameter(math.min(_size.width, _size.height));

  @override
  void frame() {
    final map = _map;
    if (map == null || _size.isEmpty) return;
    final app = _app;
    double lat, lng, zoom;
    if (app.welcome) {
      _interacted = false;
      (lat, lng) = app.centreOf(app.home);
      zoom = _baseZoom + math.log(0.95) / math.ln2;
    } else if (app.story case final s?) {
      final g = app.lens == Lens.map ? app.geo : null;
      if (app.lens == Lens.history) {
        (lat, lng, zoom) = (s.lat, s.lng, _baseZoom + 0.3);
      } else if (app.zout) {
        (lat, lng, zoom) = (s.lat, s.lng, _baseZoom);
      } else if (g != null) {
        (lat, lng, zoom) = (g.focusItem.lat, g.focusItem.lng, g.zoom);
      } else {
        (lat, lng, zoom) = (s.lat, s.lng, 5.0);
      }
    } else {
      (lat, lng) = app.centreOf(app.cc);
      zoom = _baseZoom + (app.zout ? 0 : math.log(1.7) / math.ln2);
    }
    _interacted = true;
    map.flyTo(
      CameraOptions(
        center: Point(coordinates: Position(lng, lat)),
        zoom: zoom,
        padding: _pad,
      ),
      MapAnimationOptions(duration: 1400),
    );
  }

  @override
  void zoomIn(double lat, double lng, [double? by]) {
    _interacted = true;
    _map?.flyTo(
      CameraOptions(
        center: Point(coordinates: Position(lng, lat)),
        zoom: by != null ? _zoom + by : math.max(_zoom + 1.2, _baseZoom + 1.6),
        padding: _pad,
      ),
      MapAnimationOptions(duration: 1000),
    );
  }

  Future<void> _onCreated(MapboxMap map) async {
    _map = map;
    await map.gestures.updateSettings(GesturesSettings(pitchEnabled: false, rotateEnabled: false));
    await map.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
    await map.compass.updateSettings(CompassSettings(enabled: false));
    _panSub = map.gestures.pan.gestureEvents.listen((_) => _interacted = true);
    map.addInteraction(TapInteraction.onMap(_onTap));
    // Slow spin on the welcome screen until someone touches the globe.
    _spin = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (_interacted || !_app.welcome || !_ready) return;
      map.easeTo(CameraOptions(center: Point(coordinates: Position(_centre.$2 - 6, _centre.$1))), MapAnimationOptions(duration: 2000));
    });
  }

  /// A tap on the map itself. Waits briefly so a double-tap isn't also a tap. On the world and
  /// country views a double-tap zooms in; inside a headline it goes back a level (v4).
  void _onTap(MapContentGestureContext c) {
    _interacted = true;
    final now = DateTime.now();
    final double = _lastTap != null && now.difference(_lastTap!).inMilliseconds < 320;
    _lastTap = double ? null : now;
    _tapT?.cancel();
    if (double) {
      if (_app.open) _app.back();
      return;
    }
    final p = c.point.coordinates;
    _tapT = Timer(const Duration(milliseconds: 320), () => _app.tapGlobe(p.lat.toDouble(), p.lng.toDouble()));
  }

  Future<void> _onStyle(StyleLoadedEventData _) async {
    final map = _map;
    if (map == null) return;
    final dark = context.p.dark;
    try {
      await map.setStyleImportConfigProperties('basemap', {
        'lightPreset': dark ? 'night' : 'day',
        'showPlaceLabels': false,
        'showRoadLabels': false,
        'showPointOfInterestLabels': false,
        'showTransitLabels': false,
        'showAdminBoundaries': false,
      });
    } catch (_) {
      // A custom MAPBOX_GLOBE_STYLE without the Standard config keeps its own look.
    }
    await map.setProjection(StyleProjection(name: StyleProjectionName.globe));
    await map.addSource(RasterSource(id: _nightSrc, tiles: [_nightTiles], tileSize: 256, maxzoom: 8));
    await map.addStyleLayer(
      '{"id":"$_lNight","type":"raster","source":"$_nightSrc","slot":"bottom","layout":{"visibility":"${dark ? 'visible' : 'none'}"},'
      '"paint":{"raster-emissive-strength":1,"raster-fade-duration":200}}',
      null,
    );
    final tt = _twoTone;
    try {
      await map.addSource(GeoJsonSource(id: _ttWorld, data: _ttWorldJson));
      await map.addSource(VectorSource(id: _ttLand, url: 'mapbox://mapbox.country-boundaries-v1'));
      await map.addSource(RasterDemSource(id: _ttDem, url: 'mapbox://mapbox.mapbox-terrain-dem-v1', tileSize: 512, maxzoom: 14));
      const fade = '{"duration":900,"delay":0}';
      await map.addStyleLayer(
        '{"id":"$_lSea","type":"fill","source":"$_ttWorld","slot":"top",'
        '"paint":{"fill-color":"#1D3557","fill-opacity":${tt ? 1 : 0},"fill-opacity-transition":$fade,"fill-emissive-strength":1,"fill-antialias":false}}',
        null,
      );
      // one shape per country; disputed areas are drawn once, from the "all"/US worldview
      await map.addStyleLayer(
        '{"id":"$_lLand","type":"fill","source":"$_ttLand","source-layer":"country_boundaries","slot":"top",'
        '"filter":["any",["==",["get","worldview"],"all"],["in","US",["get","worldview"]]],'
        '"paint":{"fill-color":"#CFE7E8","fill-opacity":${tt ? 1 : 0},"fill-opacity-transition":$fade,"fill-emissive-strength":1}}',
        null,
      );
      await map.addStyleLayer(
        '{"id":"$_lRelief","type":"hillshade","source":"$_ttDem","slot":"top",'
        '"paint":{"hillshade-exaggeration":${tt ? _reliefOn : 0},"hillshade-exaggeration-transition":$fade,'
        '"hillshade-shadow-color":"rgba(29,53,87,0.45)","hillshade-highlight-color":"rgba(255,255,255,0.35)",'
        '"hillshade-accent-color":"rgba(29,53,87,0.2)","hillshade-emissive-strength":1}}',
        null,
      );
      _sTwo = tt;
    } catch (_) {
      // Without the Mapbox tilesets the satellite globe stays as it is.
    }
    _sDark = dark;
    _ready = true;
    _app.globe = this;
    frame();
    _schedule();
  }

  /// Two-tone once a country or headline is picked; the satellite globe for the world view.
  bool get _twoTone => !_app.welcome && !_app.zout;
  bool? _sTwo;
  bool? _sDbl;

  Future<void> _syncStyle() async {
    final map = _map;
    if (!_ready || map == null || !mounted) return;
    final dark = context.p.dark;
    // Inside a headline a double-tap goes back a level, so the map mustn't zoom on it too.
    final dbl = !_app.open;
    if (dbl != _sDbl) {
      _sDbl = dbl;
      unawaited(map.gestures.updateSettings(GesturesSettings(doubleTapToZoomInEnabled: dbl)));
    }
    final tt = _twoTone;
    if (_sTwo != null && tt != _sTwo) {
      _sTwo = tt;
      try {
        await map.setStyleLayerProperty(_lSea, 'fill-opacity', tt ? 1 : 0);
        await map.setStyleLayerProperty(_lLand, 'fill-opacity', tt ? 1 : 0);
        await map.setStyleLayerProperty(_lRelief, 'hillshade-exaggeration', tt ? _reliefOn : 0);
      } catch (_) {}
    }
    if (dark == _sDark) return;
    _sDark = dark;
    await map.setStyleLayerProperty(_lNight, 'visibility', dark ? 'visible' : 'none');
    try {
      await map.setStyleImportConfigProperty('basemap', 'lightPreset', dark ? 'night' : 'day');
    } catch (_) {}
  }

  void _onCamera(CameraChangedEventData d) {
    final c = d.cameraState.center.coordinates;
    _centre = (c.lat.toDouble(), c.lng.toDouble());
    _zoom = d.cameraState.zoom;
    _camAt = DateTime.now();
    _schedule();
  }

  /* ---------------- projection ---------------- */

  /// Everything that needs a screen position, by key.
  Map<String, (double, double)> _points() {
    final app = _app;
    final out = <String, (double, double)>{};
    if (app.story case final s?) {
      out['city'] = (s.lat, s.lng);
      if (app.lens == Lens.map) {
        for (final it in app.geo?.items ?? const <GeoItem>[]) {
          out['g:${it.key}'] = (it.lat, it.lng);
        }
      } else {
        for (final c in _histAgg(app).keys) {
          out['h:$c'] = app.centreOf(c);
        }
      }
    } else {
      for (final c in app.countryCodes) {
        if (app.ofCountry(c).isNotEmpty) out['cc:$c'] = app.centreOf(c);
      }
    }
    return out;
  }

  String _signature() {
    final b = StringBuffer();
    _points().forEach(
      (k, v) => b
        ..write(k)
        ..write(v.$1.toStringAsFixed(4))
        ..write(v.$2.toStringAsFixed(4)),
    );
    return b.toString();
  }

  /// Projects the points; at most one projection round-trip in flight at a time.
  void _schedule() {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    _project().whenComplete(() {
      _busy = false;
      if (_again) {
        _again = false;
        _schedule();
      }
    });
  }

  Future<void> _project() async {
    final map = _map;
    if (map == null || !_ready || !mounted) return;
    final pts = _points();
    _sig = _signature();
    if (pts.isEmpty) {
      if (_px.isNotEmpty) setState(() => _px = {});
      return;
    }
    final keys = pts.keys.toList();
    final res = await map.pixelsForCoordinates([for (final k in keys) Point(coordinates: Position(pts[k]!.$2, pts[k]!.$1))]);
    if (!mounted) return;
    const r = math.pi / 180;
    final (clat, clng) = _centre;
    final cv = [math.cos(clat * r) * math.cos(clng * r), math.cos(clat * r) * math.sin(clng * r), math.sin(clat * r)];
    final out = <String, Offset>{};
    for (var i = 0; i < keys.length && i < res.length; i++) {
      final (lat, lng) = pts[keys[i]]!;
      // How directly the point faces the viewer (1 = centre of the globe, <0 = far side).
      final f = math.cos(lat * r) * math.cos(lng * r) * cv[0] + math.cos(lat * r) * math.sin(lng * r) * cv[1] + math.sin(lat * r) * cv[2];
      if (f < 0.12) continue;
      out[keys[i]] = Offset(res[i].x, res[i].y);
    }
    // Redraw only if something moved by at least half a pixel, or appeared or vanished.
    final moved = out.length != _px.length || out.entries.any((e) => _px[e.key] == null || (_px[e.key]! - e.value).distanceSquared > 0.25);
    if (moved) setState(() => _px = out);
  }

  /* ---------------- build ---------------- */

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    // Rebuilds on every app change; re-project whatever moved after this frame.
    // A rebuild re-projects only when what's pinned to the map changed (a new country,
    // headline, page or link); camera moves re-project from _onCamera. Re-projecting on every
    // rebuild made a loop: projection → setState → rebuild → projection.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncStyle();
      if (_signature() != _sig) _schedule();
    });

    if (mapboxToken.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Mapbox token missing.\nRun with --dart-define=MAPBOX_TOKEN=pk.… (a public Mapbox token).',
            textAlign: TextAlign.center,
            style: body(Fs.body, c: context.p.muted),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        _size = box.biggest;
        final lines = <_Line>[];
        final marks = <(int, Widget)>[];
        if (app.open) {
          _buildLinks(app, lines, marks);
        } else {
          _buildCountries(app, lines, marks);
        }
        marks.sort((a, b) => a.$1.compareTo(b.$1));
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: MapWidget(
                key: const ValueKey('globe'),
                styleUri: globeStyle,
                textureView: true,
                // Kept in a field: a new viewport on rebuild would move the camera.
                viewport: _viewport ??= CameraViewportState(
                  center: Point(coordinates: Position(125, 22)),
                  zoom: _zoomForDiameter(math.min(_size.width, _size.height) * 0.95),
                ),
                onMapCreated: _onCreated,
                onStyleLoadedListener: _onStyle,
                onCameraChangeListener: _onCamera,
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _LinesPainter(lines))),
            ),
            for (final m in marks) m.$2,
          ],
        );
      },
    );
  }

  /// Country pins, groups, country cards and the chosen country's headlines.
  void _buildCountries(AppState app, List<_Line> lines, List<(int, Widget)> marks) {
    final w = _size.width;
    final top = app.bandTop, bottom = app.bandBottom;
    final sel = app.welcome ? null : app.cc;

    // Pins in view, the chosen country first, then the busiest.
    final list = <(String, Offset, double)>[];
    for (final c in app.countryCodes) {
      final o = _px['cc:$c'];
      if (o == null || o.dx < -20 || o.dx > w + 20 || o.dy < top - 6 || o.dy > bottom + 6) continue;
      list.add((c, o, app.ofCountry(c).fold(0.0, (a, s) => a + s.heat)));
    }
    list.sort((a, b) => ((b.$1 == sel ? 1e9 : 0) + b.$3).compareTo((a.$1 == sel ? 1e9 : 0) + a.$3));
    if (list.isEmpty) return;
    final hs = list.map((e) => e.$3);
    final lo = hs.reduce(math.min), hi = hs.reduce(math.max);

    // Greedy grouping: the busiest country leads, neighbours within reach join it; the chosen country stands alone.
    final groups = <(Offset, List<(String, Offset, double)>)>[];
    for (final it in list) {
      final g = it.$1 == sel ? null : groups.where((g) => g.$2.first.$1 != sel && (g.$1 - it.$2).distance < _groupPx).firstOrNull;
      if (g != null) {
        g.$2.add(it);
      } else {
        groups.add((it.$2, [it]));
      }
    }

    final singles = <(String, Offset)>[];
    for (final (at, m) in groups) {
      if (m.length == 1) {
        final c = m.first.$1;
        // v4: every country is a round flag, a touch bigger the busier it is
        final size = 18 + 4 * (m.first.$3 - lo) / ((hi - lo) == 0 ? 1 : hi - lo);
        marks.add((
          c == sel ? 300 : 200,
          _at(
            at,
            _Pin(
              cc: c,
              size: c == sel ? 28 : size,
              selected: c == sel,
              label: '${app.nameOf(c)}: ${app.ofCountry(c).length} issues. Show them',
              onTap: () => app.pickCountry(c),
            ),
          ),
        ));
        singles.add((c, at));
      } else {
        var la = 0.0, ln = 0.0;
        // the closest two members: zoom in just enough to pull them apart
        var near = _groupPx;
        for (var i = 0; i < m.length; i++) {
          final (a, b) = app.centreOf(m[i].$1);
          la += a;
          ln += b;
          for (var j = i + 1; j < m.length; j++) {
            near = math.min(near, (m[i].$2 - m[j].$2).distance);
          }
        }
        final by = (math.log(_groupPx * 1.3 / math.max(near, 2)) / math.ln2).clamp(0.5, 4.0);
        marks.add((
          250,
          _at(
            at,
            _Cluster(
              n: m.length,
              label: '${m.length} countries here: ${m.map((x) => app.nameOf(x.$1)).join(', ')}. Zoom in',
              onTap: () => app.zoomCluster(la / m.length, ln / m.length, by),
            ),
          ),
        ));
      }
    }

    // v4: cards grow and shrink with the map (up to 1.5×) and give way to the flags when
    // zoomed far out. Whole map: normal size at the default zoom, easing to 85% as you zoom in.
    final world = app.zout || app.welcome;
    final ref = world ? _baseZoom : _baseZoom + math.log(1.7) / math.ln2;
    final zr = math.pow(2, _zoom - ref).toDouble();
    final cz = world ? (zr <= 1 ? zr : math.max(0.85, 1 / math.sqrt(zr))) : math.min(1.5, zr);
    if (cz < 0.45) {
      _mode.clear();
      return;
    }

    // The chosen country's headlines pop out around its pin.
    final placed = <Rect>[Rect.fromLTWH(w - 72, bottom - 150, 72, 150)]; // clear of the round buttons
    final selAt = sel == null ? null : _px['cc:$sel'];
    if (sel != null && selAt != null && !app.picker && !app.loading && selAt.dy > top && selAt.dy < bottom) {
      final L = app.ofCountry(sel).take(4).toList();
      final tw = _tcW * cz, th = _tcH * cz;
      for (var i = 0; i < L.length; i++) {
        final s = L[i];
        final right = i % 2 == 1, low = i >= 2, mid = L.length == 3 && i == 2;
        var x = mid ? selAt.dx - tw / 2 : (right ? selAt.dx + 16 * cz : selAt.dx - 16 * cz - tw);
        var y = low ? selAt.dy + (mid ? 26 : 20) * cz : selAt.dy - 20 * cz - th;
        // pinned to the map: when zoomed in they slide off the edges instead of piling up
        y = y.clamp(top + 6, math.max(top + 6, bottom - 6 - th));
        final r = Rect.fromLTWH(x, y, tw, th);
        placed.add(r);
        lines.add(_Line.straight(selAt, Offset(selAt.dx.clamp(x + 10, x + tw - 10), selAt.dy.clamp(y, y + th)), offWhite, 1.4));
        marks.add((
          320 + i,
          Positioned(
            left: x,
            top: y,
            child: _PopIn(
              key: ValueKey('tc${s.id}'),
              delay: i * 60,
              child: Transform.scale(
                scale: cz,
                alignment: Alignment.topLeft,
                child: _HeadlineCard(s: s, onTap: () => app.openStory(s.id)),
              ),
            ),
          ),
        ));
      }
    }

    // Every other country in view shows its news card. Where cards would collide they
    // shrink, then fall back to the pin; while the camera moves no card changes size.
    final moving = DateTime.now().difference(_camAt).inMilliseconds < 300;
    final seen = <String>{};
    singles.sort((a, b) => (_mode[b.$1] != null ? 1 : 0) - (_mode[a.$1] != null ? 1 : 0));
    for (final (c, at) in singles) {
      if (app.picker || c == sel) continue;
      final f = _facing(app.centreOf(c));
      Size? mode;
      var dx = 0.0;
      if (f > 0.3) {
        final was = _mode[c];
        final tries = moving ? [?was] : (was == _cardSm ? [_cardSm, _cardFull] : [_cardFull, _cardSm]);
        for (final m in tries) {
          final mw = m.width * cz, mh = m.height * cz;
          final x0 = at.dx - 16 * cz;
          dx = 0;
          if (x0 + mw > w - 6) dx = w - 6 - (x0 + mw);
          if (x0 + dx < 6) dx = 6 - x0;
          final r = Rect.fromLTWH(x0 + dx, at.dy - 20 * cz - mh, mw, mh);
          if (r.top < top + 4 || at.dy > bottom - 4) continue;
          if (!moving && placed.any((q) => q.inflate(6).overlaps(r))) continue;
          placed.add(r);
          mode = m;
          break;
        }
      }
      _mode[c] = mode;
      seen.add(c);
      if (mode == null) continue;
      final L = app.ofCountry(c).take(4).toList();
      final stagger = (visualRandom(c)() * 1800).round();
      final idx = ((app.now.millisecondsSinceEpoch + stagger) ~/ 4000) % L.length;
      marks.add((
        100,
        Positioned(
          left: at.dx - 16 * cz + dx,
          top: at.dy - (20 + mode.height) * cz,
          child: Opacity(
            // Once a country is chosen, the others' cards step back.
            opacity: sel == null ? 1 : 0.4,
            child: Transform.scale(
              scale: cz,
              alignment: Alignment.topLeft,
              child: _CountryCard(
                cc: c,
                name: app.nameOf(c),
                stories: L,
                idx: idx,
                full: mode == _cardFull,
                stem: 16 - dx / cz,
                onTap: () => app.openStory(L[idx].id),
              ),
            ),
          ),
        ),
      ));
    }
    _mode.removeWhere((k, _) => !seen.contains(k));
  }

  double _facing((double, double) p) {
    const r = math.pi / 180;
    final (lat, lng) = p;
    final (clat, clng) = _centre;
    return math.cos(lat * r) * math.cos(clat * r) * math.cos((lng - clng) * r) + math.sin(lat * r) * math.sin(clat * r);
  }

  /// Each country's share of the picked cycle on the History page.
  Map<String, Map<Object, double>> _histAgg(AppState app) {
    final s = app.story, root = app.root;
    if (s == null || root == null || app.hview != HistView.story) return const {};
    return countryAgg(app, s, root, app.hcyc, app.hlayer);
  }

  /// Tells the open card where its claim (or the headline) is on screen.
  void _setAnchor(Offset? o) {
    final a = _app.anchor;
    if (a.value == o || (o != null && a.value != null && (a.value! - o).distanceSquared < 1)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) a.value = o;
    });
  }

  /// The open headline: its city, and (on the mind map) its claims placed on the map.
  void _buildLinks(AppState app, List<_Line> lines, List<(int, Widget)> marks) {
    final s = app.story!;
    final city = _px['city'];
    final sc = sentColor(s.sent);
    if (city != null) {
      marks.add((150, _at(city, _Pin(cc: s.cc, size: 22, selected: true, label: s.city, onTap: null))));
    }
    if (app.lens != Lens.map) {
      _setAnchor(null);
      _buildHistory(app, marks);
      return;
    }
    final g = app.geo;
    if (g == null || app.mapOnly) {
      _setAnchor(null);
      return;
    }
    final w = _size.width, h = _size.height;
    // Card scale: 2× per zoom level above the reference zoom, times the item's own size.
    final kz = math.pow(2, _zoom - refZoom).toDouble();
    final f = g.focus;
    final lsel = app.lsel;
    final open = app.cardOpen;
    // The open card replaces its claim's pin card (or the headline's).
    final openId = !open ? null : (lsel ?? s.id);
    final hot = app.trend == null ? {for (final n in trendList(app.root!).take(4)) n.id} : const <String>{};
    bool fam(GeoItem it) {
      final n = it.n;
      if (lsel != null && it.kind == GeoKind.card) return n.id == lsel || n == f;
      return n == f || n.parent == f || it.kind != GeoKind.card;
    }

    final at = <String, (Offset, double)>{};
    for (final it in g.items) {
      final p = _px['g:${it.key}'];
      if (p == null || p.dx < -260 || p.dx > w + 260 || p.dy < -260 || p.dy > h + 260) continue;
      final k = math.min(1.5, it.u * kz);
      at[it.key] = (p, k);
    }
    // stem from the city to the headline card
    final rp = at[g.items.first.key];
    if (city != null && rp != null) lines.add(_Line.straight(city, rp.$1, offWhite, 1.6));
    Offset? anchor;
    // v4 focus: an open card blurs and pushes back everything else on the map.
    final back = open;

    for (final it in g.items) {
      final pk = at[it.key];
      if (pk == null) continue;
      final (p, k) = pk;
      final dot = k < 0.6;
      final n = it.n;
      final on = fam(it);
      final faded = !n.root && n.id != lsel && n.top != null && app.hidden.contains(n.top);
      if (it.kind == GeoKind.card && it.parent != null) {
        final a = at[it.parent!.key];
        if (a != null) {
          lines.add(
            _Line.curve(
              a.$1,
              p,
              it.side!.color,
              1.2 + math.min(1.4, math.log(n.weight + 1) / math.ln10 * 0.45),
              faded || back ? 0.15 : (on ? 0.95 : 0.35),
            ),
          );
        }
      }
      if (it.kind == GeoKind.card && n.id == openId) {
        anchor = p;
        continue;
      }
      if (dot && it.kind != GeoKind.card) continue;
      final z = switch (it.kind) {
        GeoKind.pager => 450,
        GeoKind.card when n == f => 400,
        GeoKind.card => on ? 300 : 200,
        _ => 280,
      };
      final scale = it.kind == GeoKind.card && !n.root ? k * n.scale.clamp(0.9, 1.06) : k;
      final Widget child = switch (it.kind) {
        GeoKind.card when dot => _LinkDot(n: n, root: n.root, color: n.root ? sc : n.color, onTap: () => app.tapLink(n.id)),
        GeoKind.card => _LinkCard(
          n: n,
          s: s,
          app: app,
          voices: n.root ? 0 : app.clipsOn(n).length,
          focus: n == f,
          flash: n.id == app.flash,
          hot: hot.contains(n.id),
          onTap: () => app.tapLink(n.id),
        ),
        GeoKind.label => _Chip.label(it.side!, it.count),
        GeoKind.empty => _EmptyLink(side: it.side!, more: it.more, onTap: () => app.attachOpen(it.side)),
        GeoKind.pager => _Pager(page: it.page, pages: it.pages, onPrev: () => app.nextPage(n.id, -1), onNext: () => app.nextPage(n.id, 1)),
        GeoKind.voices => _Chip.voices(it.count, () => app.showVoices(n.id)),
      };
      // Painted once and reused while the map moves; only its position changes.
      Widget mark = RepaintBoundary(
        child: dot ? child : Transform.scale(scale: back ? scale * 0.88 : scale, child: child),
      );
      if (back) {
        mark = IgnorePointer(
          child: ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5), child: mark),
        );
      }
      marks.add((
        z,
        Positioned(
          key: ValueKey(it.key),
          left: p.dx,
          top: p.dy,
          child: FractionalTranslation(
            translation: const Offset(-0.5, -0.5),
            child: Opacity(opacity: faded ? 0.22 : (back ? 0.5 : (on || dot ? 1 : 0.4)), child: mark),
          ),
        ),
      ));
    }
    _setAnchor(anchor);
  }

  /// History: each country glows in the colours of its categories, sized by its activity,
  /// with a tag naming its top one.
  void _buildHistory(AppState app, List<(int, Widget)> marks) {
    final agg = _histAgg(app);
    if (agg.isEmpty) return;
    var mx = 1.0;
    for (final o in agg.values) {
      for (final v in o.values) {
        mx = math.max(mx, v);
      }
    }
    for (final e in agg.entries) {
      final c = e.key, o = e.value;
      final p = _px['h:$c'];
      if (p == null) continue;
      final ks = o.keys.toList()..sort((a, b) => o[b]!.compareTo(o[a]!));
      for (var i = 0; i < ks.length; i++) {
        final sz = 30 + math.sqrt(o[ks[i]]! / mx) * 120;
        final a = i * 2.4, j = i == 0 ? 0.0 : math.min(26.0, sz * 0.2);
        marks.add((
          90 - i,
          Positioned(
            left: p.dx + math.cos(a) * j - sz / 2,
            top: p.dy + math.sin(a) * j - sz / 2,
            child: IgnorePointer(
              child: _Glow(color: layerColor(ks[i]), size: sz),
            ),
          ),
        ));
      }
      final t = o.values.fold<double>(0, (a, b) => a + b);
      final top = ks.first;
      marks.add((
        app.hcc == c ? 330 : 320,
        _at(
          p,
          _HistTag(
            cc: c,
            text: '${layerName(top)} ${(o[top]! / t * 100).round()}%',
            color: layerColor(top),
            count: t,
            on: app.hcc == c,
            onTap: () => app.pickHcc(c),
          ),
        ),
      ));
    }
  }

  Widget _at(Offset o, Widget child) => Positioned(
    left: o.dx,
    top: o.dy,
    child: FractionalTranslation(
      translation: const Offset(-0.5, -0.5),
      child: RepaintBoundary(child: child),
    ),
  );
}

/* ---------------- lines ---------------- */

class _Line {
  _Line.straight(this.a, this.b, this.color, this.width) : curve = false, opacity = 1;
  _Line.curve(this.a, this.b, this.color, this.width, this.opacity) : curve = true;
  final Offset a, b;
  final Color color;
  final double width, opacity;
  final bool curve;
}

class _LinesPainter extends CustomPainter {
  _LinesPainter(this.lines);
  final List<_Line> lines;

  @override
  void paint(Canvas canvas, Size size) {
    for (final l in lines) {
      final paint = Paint()
        ..color = l.color.withValues(alpha: l.opacity)
        ..strokeWidth = l.width
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final path = Path()..moveTo(l.a.dx, l.a.dy);
      if (l.curve) {
        final m = (l.a.dx + l.b.dx) / 2;
        path.cubicTo(m, l.a.dy, m, l.b.dy, l.b.dx, l.b.dy);
      } else {
        path.lineTo(l.b.dx, l.b.dy);
      }
      // a dark halo keeps the line readable over bright imagery
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0x5506111B)
          ..strokeWidth = l.width + 3
          ..style = PaintingStyle.stroke,
      );
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_LinesPainter o) => true;
}

/* ---------------- pins ---------------- */

/// v4: every country is a round flag; the chosen one is bigger, with a navy ring.
class _Pin extends StatelessWidget {
  const _Pin({required this.cc, required this.size, required this.selected, required this.label, required this.onTap});
  final String cc;
  final double size;
  final bool selected;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: selected ? 3 : 2.5),
              boxShadow: [
                if (selected) const BoxShadow(color: navy, spreadRadius: 5),
                BoxShadow(color: const Color(0x66000000), blurRadius: selected ? 14 : 10, offset: Offset(0, selected ? 6 : 4)),
              ],
            ),
            child: RoundFlag(cc, size: size),
          ),
        ),
      ),
    ),
  );
}

/// Close neighbours merged into a numbered bubble; tapping it zooms in just enough to split them.
class _Cluster extends StatelessWidget {
  const _Cluster({required this.n, required this.label, required this.onTap});
  final int n;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: offWhite,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 4))],
            ),
            child: Text(
              '$n',
              style: mono(Fs.meta, w: FontWeight.w800, c: navy, ls: 0),
            ),
          ),
        ),
      ),
    ),
  );
}

/* ---------------- country cards ---------------- */

class _CountryCard extends StatelessWidget {
  const _CountryCard({
    required this.cc,
    required this.name,
    required this.stories,
    required this.idx,
    required this.full,
    required this.stem,
    required this.onTap,
  });
  final String cc, name;
  final List<Story> stories;
  final int idx;
  final bool full;
  final double stem;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = stories[idx];
    final c = sentColor(s.sent);
    final size = full ? _cardFull : _cardSm;
    final card = Semantics(
      button: true,
      label: '$name, ${idx + 1} of ${stories.length}: ${s.title}. Open story',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: size.width,
          height: size.height + 13,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: stem,
                top: size.height,
                child: Container(
                  width: 2,
                  height: 13,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [offWhite, offWhite.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
              Container(
                width: size.width,
                height: size.height,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: full ? null : const Color(0xE6132640),
                  gradient: full
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color.lerp(c, onFillLight, 0.3)!, Color.lerp(c, const Color(0xFF1D3557), 0.25)!],
                        )
                      : null,
                  boxShadow: const [BoxShadow(color: Color(0x8C000000), blurRadius: 30, offset: Offset(0, 14), spreadRadius: -10)],
                  border: Border.all(color: onFillLight.withValues(alpha: 0.14)),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  child: KeyedSubtree(key: ValueKey('${s.id}$full'), child: full ? _full(s, c) : _small(s)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // Painted once and reused while the map moves.
    return RepaintBoundary(child: card);
  }

  Widget _full(Story s, Color c) => Stack(
    fit: StackFit.expand,
    children: [
      if (s.imageUrl != null) _Photo(s.imageUrl!),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x80000000), Color(0x00000000), Color(0x1A000000), Color(0xE605080C)],
            stops: [0, 0.36, 0.48, 1],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xCC1D3557), borderRadius: BorderRadius.circular(4)),
                  child: Text(
                    s.cat.toUpperCase(),
                    style: mono(Fs.meta, w: FontWeight.w700, c: onFillLight, ls: 0.1),
                  ),
                ),
                const Spacer(),
                if (stories.length > 1) _dots(),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0x73000000), borderRadius: BorderRadius.circular(4)),
                  child: Text(
                    fmtS(s.sent),
                    style: mono(Fs.meta, w: FontWeight.w700, c: onFillLight, ls: 0),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              '${s.city}, ${s.cc}'.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mono(Fs.meta, c: onFillLight.withValues(alpha: 0.75), ls: 0.1),
            ),
            const SizedBox(height: 2),
            Text(
              s.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: display(Fs.body, c: onFillLight, h: 1.18).copyWith(shadows: const [Shadow(color: Color(0x99000000), blurRadius: 8)]),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _small(Story s) => Padding(
    padding: const EdgeInsets.fromLTRB(5, 5, 9, 5),
    child: Row(
      children: [
        _Thumb(s, 42),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${name.toUpperCase()} · ${idx + 1}/${stories.length}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono(Fs.meta, c: onFillLight.withValues(alpha: 0.75), ls: 0.1),
              ),
              const SizedBox(height: 2),
              Text(
                s.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: display(Fs.meta, c: onFillLight, h: 1.18),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _dots() => Row(
    children: [
      for (var i = 0; i < stories.length; i++)
        Container(
          margin: const EdgeInsets.only(left: 3),
          width: i == idx ? 12 : 5,
          height: 5,
          decoration: BoxDecoration(color: i == idx ? onFillLight : onFillLight.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(3)),
        ),
    ],
  );
}

class _Photo extends StatelessWidget {
  const _Photo(this.url);
  final String url;
  @override
  Widget build(BuildContext context) => Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink());
}

/// Story thumbnail: its lead image, or a mood-coloured tile.
class _Thumb extends StatelessWidget {
  const _Thumb(this.s, this.d);
  final Story s;
  final double d;

  @override
  Widget build(BuildContext context) {
    final c = sentColor(s.sent);
    return Container(
      width: d,
      height: d,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(c, onFillLight, 0.3)!, Color.lerp(c, const Color(0xFF1D3557), 0.3)!],
        ),
      ),
      child: s.imageUrl == null ? null : _Photo(s.imageUrl!),
    );
  }
}

/// A headline popped out around its country's pin.
class _HeadlineCard extends StatelessWidget {
  const _HeadlineCard({required this.s, required this.onTap});
  final Story s;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final c = sentColor(s.sent);
    return RepaintBoundary(
      child: Semantics(
        button: true,
        label: 'Open headline: ${s.title}',
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: _tcW,
            height: _tcH,
            padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
            decoration: BoxDecoration(
              color: p.dark ? const Color(0xF0132640) : const Color(0xF5FFFFFF),
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 26, offset: Offset(0, 12), spreadRadius: -12)],
            ),
            child: Row(
              children: [
                _Thumb(s, 32),
                const SizedBox(width: 7),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: body(Fs.meta, w: FontWeight.w700, h: 1.22),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Dot(c, size: 7),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${moodWord(s.sent)} ${fmtS(s.sent)} · ${s.city}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: body(Fs.meta, c: p.muted),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades and lifts a mark in when it first appears.
class _PopIn extends StatelessWidget {
  const _PopIn({super.key, required this.child, this.delay = 0});
  final Widget child;
  final int delay;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(milliseconds: 350 + delay),
    curve: Interval(delay / (350 + delay), 1, curve: Curves.easeOutBack),
    builder: (_, v, c) => Opacity(
      opacity: v.clamp(0, 1),
      child: Transform.translate(
        offset: Offset(0, 6 * (1 - v)),
        child: Transform.scale(scale: 0.9 + 0.1 * v, child: c),
      ),
    ),
    child: child,
  );
}

/* ---------------- links on the map ---------------- */

class _LinkCard extends StatelessWidget {
  const _LinkCard({
    required this.n,
    required this.s,
    required this.app,
    required this.voices,
    required this.focus,
    required this.flash,
    required this.hot,
    required this.onTap,
  });
  final LinkNode n;
  final Story s;
  final AppState app;
  final int voices;
  final bool focus, flash, hot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final k = n.root ? sentColor(s.sent) : n.color;
    final lie = !n.root && n.top == Mark.lie;
    // v4: plain cards, no coloured bars or borders, so the headlines carry the screen.
    final bg = p.dark ? const Color(0xF2132640) : const Color(0xF7FFFFFF);
    final glow = focus || flash;
    final card = Container(
      width: n.root ? 140 : cardW,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          if (glow) BoxShadow(color: p.dark ? offWhite : navy, spreadRadius: 2),
          // the busiest claims glow light blue
          if (hot && !glow) const BoxShadow(color: Color(0xCCA8DADC), blurRadius: 22, spreadRadius: 3),
          const BoxShadow(color: Color(0xA6000000), blurRadius: 26, offset: Offset(0, 12), spreadRadius: -12),
        ],
      ),
      foregroundDecoration: lie
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              image: const DecorationImage(image: _HatchImage(), repeat: ImageRepeat.repeat),
            )
          : null,
      child: n.root ? _root(p, k) : ClaimPreview(n: n, s: s, voices: voices, w: cardW - 14),
    );
    return Semantics(
      button: true,
      label: n.root
          ? 'Headline: ${s.title}. Open'
          : '${n.media} on ${n.kind.word}, ${n.outlet}, ${n.side == Side.support ? 'supports' : 'against'}: ${n.title}. Open',
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            card,
            // v4: the platform it came from, top left
            if (!n.root)
              Positioned(
                left: -8,
                top: -8,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 2))],
                  ),
                  child: Center(child: PlatIcon(n.kind, s: 16)),
                ),
              ),
            if (hot)
              Positioned(
                right: -6,
                top: -8,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(color: neg, shape: BoxShape.circle),
                  child: Center(child: Icn(Ic.flame, s: 12, w: 2.2, color: onFillLight)),
                ),
              ),
            // v4: a badge counts the claim's own claims
            if (!n.root && n.kids.isNotEmpty)
              Positioned(
                right: -8,
                bottom: -9,
                child: Container(
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  decoration: BoxDecoration(
                    color: Side.support.tone.deep, // teal, dark enough for white text
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: Center(
                    child: Text(
                      '${n.kids.length} claim${n.kids.length == 1 ? '' : 's'}',
                      style: body(Fs.meta, w: FontWeight.w800, c: Colors.white, h: 1),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _root(Pal p, Color k) {
    final e = app.emoOf(n);
    final t = sumOf(e), top = topEmo(e);
    final hr = hourOf(n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (s.imageUrl != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(height: 52, width: double.infinity, child: _Photo(s.imageUrl!)),
          ),
          const SizedBox(height: 4),
        ],
        Text(
          'HEADLINE · ${s.city.toUpperCase()}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: mono(Fs.meta, c: p.acc, ls: 0.06),
        ),
        const SizedBox(height: 2),
        Text(
          s.title,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: body(Fs.meta, w: FontWeight.w700, h: 1.22),
        ),
        const SizedBox(height: 4),
        EmoBar(e, h: 4),
        const SizedBox(height: 3),
        Row(
          children: [
            Dot(emotions[top]!, size: 7),
            const SizedBox(width: 4),
            Flexible(
              child: Text('Feeling ${top.toLowerCase()} ${t == 0 ? 0 : (e[top]! / t * 100).round()}%', style: body(Fs.meta, c: p.muted)),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(color: neg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                '+${hr.voices} voices · +${hr.votes} votes · 1 h',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: body(Fs.meta, w: FontWeight.w700),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A soft coloured glow over a country on the History page.
class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        colors: [color.withValues(alpha: 0.75), color.withValues(alpha: 0.3), color.withValues(alpha: 0)],
        stops: const [0, 0.45, 1],
      ),
    ),
  );
}

/// A country's tag on the History page: its code, top category and how much happened there.
class _HistTag extends StatelessWidget {
  const _HistTag({required this.cc, required this.text, required this.color, required this.count, required this.on, required this.onTap});
  final String cc, text;
  final Color color;
  final double count;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Semantics(
      button: true,
      selected: on,
      label: '${countryName(cc)}: $text. Show its numbers',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(5, 3, 7, 3),
          decoration: BoxDecoration(
            color: p.dark ? const Color(0xF0132640) : const Color(0xF5FFFFFF),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: on ? color : color.withValues(alpha: 0.5), width: on ? 2 : 1.2),
            boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 14, offset: Offset(0, 6), spreadRadius: -6)],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CcPill(cc),
              const SizedBox(width: 4),
              Text(
                text,
                style: body(Fs.meta, w: FontWeight.w800, c: color),
              ),
              const SizedBox(width: 4),
              Text(count >= 1000 ? '${(count / 1000).toStringAsFixed(1)}k' : '${count.round()}', style: body(Fs.meta, c: p.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Diagonal red hatching on a link most people marked as a lie.
class _HatchImage extends ImageProvider<_HatchImage> {
  const _HatchImage();
  @override
  Future<_HatchImage> obtainKey(ImageConfiguration configuration) => Future.value(this);
  @override
  ImageStreamCompleter loadImage(_HatchImage key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(_draw());

  static Future<ImageInfo> _draw() async {
    final rec = PictureRecorder();
    final c = Canvas(rec);
    final paint = Paint()
      ..color = const Color(0x21E63946)
      ..strokeWidth = 6;
    for (var i = -12.0; i < 24; i += 12) {
      c.drawLine(Offset(i, 12), Offset(i + 12, 0), paint);
    }
    final img = await rec.endRecording().toImage(12, 12);
    return ImageInfo(image: img);
  }

  @override
  bool operator ==(Object other) => other is _HatchImage;
  @override
  int get hashCode => 7;
}

class _LinkDot extends StatelessWidget {
  const _LinkDot({required this.n, required this.root, required this.color, required this.onTap});
  final LinkNode n;
  final bool root;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: root ? 'Headline' : '${n.outlet}, ${n.top?.word ?? 'no votes yet'}: ${n.title}',
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: onFillLight, width: 2),
            boxShadow: [BoxShadow(color: color, blurRadius: 12, spreadRadius: 2)],
          ),
        ),
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip.label(Side this.side, this.count) : onTap = null, voices = false;
  const _Chip.voices(this.count, this.onTap) : side = null, voices = true;
  final Side? side;
  final int count;
  final bool voices;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = voices ? const Color(0xFF1D3557) : side!.tone.deep;
    final against = side == Side.against;
    final chip = Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -8)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: voices
            ? [
                Icn(Ic.mic, s: 12, w: 2.2, color: onFillLight),
                const SizedBox(width: 4),
                Text(
                  '$count voice${count == 1 ? '' : 's'}',
                  style: body(Fs.meta, w: FontWeight.w800, c: onFillLight),
                ),
              ]
            : [
                if (against) ...[Icn(Ic.back, s: 12, w: 2.6, color: onFillLight), const SizedBox(width: 3)],
                AvGlyph(!against, s: 11, w: 3.2, color: onFillLight),
                const SizedBox(width: 3),
                Text(
                  '${side!.word.toUpperCase()} · $count',
                  style: mono(Fs.meta, w: FontWeight.w700, c: onFillLight, ls: 0.06),
                ),
                if (!against) ...[const SizedBox(width: 3), Icn(Ic.chev, s: 12, w: 2.6, color: onFillLight)],
              ],
      ),
    );
    if (onTap == null) return chip;
    return Semantics(
      button: true,
      label: '$count voices on this claim',
      child: GestureDetector(onTap: onTap, child: chip),
    );
  }
}

class _EmptyLink extends StatelessWidget {
  const _EmptyLink({required this.side, required this.more, required this.onTap});
  final Side side;
  final bool more;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final word = side == Side.support ? 'supports' : 'is against';
    final text = more ? 'No more ${side.word.toLowerCase()} claims here. Add one' : 'Add a claim that $word this';
    return Semantics(
      button: true,
      label: text,
      child: GestureDetector(
        onTap: onTap,
        child: CustomPaint(
          painter: DashedBorder(p.muted.withValues(alpha: 0.7), 12),
          child: Container(
            width: cardW,
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: p.dark ? const Color(0xCC132640) : const Color(0xCCFFFFFF), borderRadius: BorderRadius.circular(12)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icn(Ic.plus, s: 15, w: 2.2, color: p.acc),
                const SizedBox(height: 2),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: body(Fs.meta, w: FontWeight.w700, h: 1.25),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Pager extends StatelessWidget {
  const _Pager({required this.page, required this.pages, required this.onPrev, required this.onNext});
  final int page, pages;
  final VoidCallback onPrev, onNext;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    Widget btn(String t, String label, VoidCallback f) => Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: f,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 26,
          height: 26,
          child: Center(
            child: Text(t, style: body(Fs.body, w: FontWeight.w800)),
          ),
        ),
      ),
    );
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: p.dark ? const Color(0xF2132640) : const Color(0xF7FFFFFF),
        borderRadius: BorderRadius.circular(15),
        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -8)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn('‹', 'Previous batch of links', onPrev),
          if (pages <= 6)
            for (var i = 0; i < pages; i++)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                width: i == page ? 12 : 5,
                height: 5,
                decoration: BoxDecoration(color: i == page ? p.fg : p.soft2, borderRadius: BorderRadius.circular(3)),
              ),
          const SizedBox(width: 4),
          Text('${page + 1}/$pages', style: mono(Fs.meta, w: FontWeight.w700, ls: 0)),
          btn('›', 'Next batch of links', onNext),
        ],
      ),
    );
  }
}
