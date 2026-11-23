// Mapbox satellite globe: mood-coloured story dots, selection ring, vote-origin arcs,
// NASA night lights, and headline cards that follow the dots on screen.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Visibility, Size;

import '../api.dart';
import '../app_state.dart';
import '../models.dart';
import '../sample.dart';
import '../theme.dart';

// NASA Black Marble (VIIRS city lights) via GIBS: free, no key. Backs the "Night lights" map
// style, since Standard Satellite's own night preset only restyles labels, not the imagery.
const _nightTiles =
    'https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/VIIRS_Black_Marble/default/2016-01-01/GoogleMapsCompatible_Level8/{z}/{y}/{x}.png';
const _src = 'stories';
const _arcSrc = 'arcs';
const _nightSrc = 'night';
const _lNight = 'night-lights', _lGlow = 'st-glow', _lCore = 'st-core', _lSel = 'st-sel', _lArcs = 'st-arcs';

const _popW = 158.0;
const _popH = 66.0;

/// Mapbox globe diameter is worldSize / π, with worldSize = 512 · 2^zoom.
double _zoomForDiameter(double px) => math.log(px * math.pi / 512) / math.ln2;

double _zoomFor(String kind, Size s) {
  final base = math.min(s.width, s.height);
  final k = const {'focus': 1.35, 'home': 1.25, 'overview': 1.0, 'welcome': 0.95}[kind]!;
  return _zoomForDiameter(base * k);
}

MbxEdgeInsets _padding(GlobeMode mode, double h, double freeTop) {
  var top = 0.0, bottom = 0.0;
  if (mode == GlobeMode.globe || mode == GlobeMode.story || mode == GlobeMode.settings) {
    // Centre the globe low enough that its top edge clears the story deck.
    top = math.min(freeTop + 120, h * 0.6);
    bottom = math.min(110, h * 0.15);
  } else if (mode == GlobeMode.welcome) {
    bottom = h * 0.42;
  } else if (mode == GlobeMode.replay) {
    top = 80;
    bottom = math.min(280, h * 0.35);
  }
  return MbxEdgeInsets(top: top, left: 0, bottom: bottom, right: 0);
}

/// Several stories often share a city's coordinates; fan them out so each stays tappable.
Map<String, (double, double)> _spread(List<Story> stories) {
  final seen = <String, int>{};
  final out = <String, (double, double)>{};
  for (final s in stories) {
    final key = '${s.lat.toStringAsFixed(3)},${s.lng.toStringAsFixed(3)}';
    final i = seen[key] ?? 0;
    seen[key] = i + 1;
    final r = i == 0 ? 0.0 : 0.035 * math.sqrt(i);
    final a = i * 2.39996;
    out[s.id] = (s.lng + r * math.cos(a), s.lat + r * math.sin(a));
  }
  return out;
}

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Great-circle points between two (lng, lat) pairs, so arcs follow the globe.
List<List<double>> _greatCircle((double, double) p1, (double, double) p2, [int steps = 64]) {
  const r = math.pi / 180;
  List<double> v(double lng, double lat) => [math.cos(lat * r) * math.cos(lng * r), math.cos(lat * r) * math.sin(lng * r), math.sin(lat * r)];
  final a = v(p1.$1, p1.$2), b = v(p2.$1, p2.$2);
  final d = math.acos((a[0] * b[0] + a[1] * b[1] + a[2] * b[2]).clamp(-1.0, 1.0));
  if (d < 1e-6) {
    return [
      [p1.$1, p1.$2],
      [p2.$1, p2.$2],
    ];
  }
  final pts = <List<double>>[];
  for (var i = 0; i <= steps; i++) {
    final t = i / steps;
    final aa = math.sin((1 - t) * d) / math.sin(d), bb = math.sin(t * d) / math.sin(d);
    final x = aa * a[0] + bb * b[0], y = aa * a[1] + bb * b[1], z = aa * a[2] + bb * b[2];
    var lng = math.atan2(y, x) / r;
    // Keep each step within 180° of the last so the line doesn't wrap the whole globe at the antimeridian.
    if (pts.isNotEmpty) {
      final prev = pts.last[0];
      while (lng - prev > 180) {
        lng -= 360;
      }
      while (lng - prev < -180) {
        lng += 360;
      }
    }
    pts.add([lng, math.atan2(z, math.sqrt(x * x + y * y)) / r]);
  }
  return pts;
}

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
  Timer? _spin;
  ViewportState? _viewport;
  StreamSubscription<Object?>? _panSub;

  // Last values pushed to the map, so each sync only sends what changed.
  List<Story>? _sStories;
  String? _sSel;
  String? _sCat;
  Layers? _sLayers;
  String? _sArcs;
  String? _sStyle;
  bool? _sDark;
  GlobeMode? _sMode;
  double? _sFreeTop;

  Map<String, (double, double)> _pos = {};
  Map<String, Offset> _pops = {};
  Point? _center;
  bool _popBusy = false, _popAgain = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = AppScope.of(context);
    _app.globe = this;
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    _spin?.cancel();
    _panSub?.cancel();
    if (_app.globe == this) _app.globe = null;
    super.dispose();
  }

  @override
  void fly(double lat, double lng, ZoomKind kind) {
    final map = _map;
    if (map == null) return;
    _interacted = true;
    _flyTo = (Point(coordinates: Position(lng, lat)), _zoomFor(kind.name, _size), DateTime.now());
    map.flyTo(
      CameraOptions(center: _flyTo!.$1, zoom: _flyTo!.$2, padding: _padding(_app.globeMode, _size.height, _app.freeTop)),
      MapAnimationOptions(duration: 1600),
    );
  }

  /// Target of the last fly, so a re-frame right after it keeps going there instead of cancelling it.
  (Point, double, DateTime)? _flyTo;

  Future<void> _onCreated(MapboxMap map) async {
    _map = map;
    await map.gestures.updateSettings(GesturesSettings(pitchEnabled: false));
    await map.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
    await map.compass.updateSettings(CompassSettings(enabled: false));
    _panSub = map.gestures.pan.gestureEvents.listen((_) => _interacted = true);
    // Slow spin on the welcome screen until someone touches the globe.
    _spin = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (_interacted || _app.globeMode != GlobeMode.welcome || !_ready) return;
      final c = (await map.getCameraState()).center.coordinates;
      map.easeTo(CameraOptions(center: Point(coordinates: Position(c.lng - 6, c.lat))), MapAnimationOptions(duration: 2000));
    });
  }

  Future<void> _onStyle(StyleLoadedEventData _) async {
    final map = _map;
    if (map == null) return;
    final st = map;
    try {
      await st.setStyleImportConfigProperties('basemap', {
        'lightPreset': _app.mapStyle == 'night' ? 'night' : 'day',
        'showPlaceLabels': false,
        'showRoadLabels': false,
        'showPointOfInterestLabels': false,
        'showTransitLabels': false,
        'showAdminBoundaries': false,
      });
    } catch (_) {
      // A custom MAPBOX_GLOBE_STYLE without the Standard config keeps its own look.
    }
    await st.setProjection(StyleProjection(name: StyleProjectionName.globe));
    await st.addSource(RasterSource(id: _nightSrc, tiles: [_nightTiles], tileSize: 256, maxzoom: 8));
    await st.addSource(GeoJsonSource(id: _src, data: '{"type":"FeatureCollection","features":[]}'));
    await st.addSource(GeoJsonSource(id: _arcSrc, data: '{"type":"FeatureCollection","features":[]}'));

    List<Object> size(num a, num b, num c) => [
      'interpolate',
      ['linear'],
      ['get', 'n'],
      1,
      a,
      5,
      b,
      20,
      c,
    ];
    Future<void> layer(Map<String, Object> l) => st.addStyleLayer(jsonEncode(l), null);
    await layer({
      'id': _lNight,
      'type': 'raster',
      'source': _nightSrc,
      'slot': 'bottom',
      'layout': {'visibility': _app.mapStyle == 'night' ? 'visible' : 'none'},
      'paint': {'raster-emissive-strength': 1, 'raster-fade-duration': 200},
    });
    await layer({
      'id': _lArcs,
      'type': 'line',
      'source': _arcSrc,
      'slot': 'top',
      'layout': {'line-cap': 'round'},
      'paint': {
        'line-color': '#ffffff',
        'line-width': 2,
        'line-opacity': 0.9,
        'line-dasharray': [2, 1.5],
        'line-emissive-strength': 1,
      },
    });
    await layer({
      'id': _lGlow,
      'type': 'circle',
      'source': _src,
      'slot': 'top',
      'paint': {
        'circle-color': ['get', 'c'],
        'circle-radius': size(16, 26, 40),
        'circle-blur': 0.85,
        'circle-opacity': 0.75,
        'circle-pitch-alignment': 'map',
        'circle-emissive-strength': 1,
      },
    });
    await layer({
      'id': _lCore,
      'type': 'circle',
      'source': _src,
      'slot': 'top',
      'paint': {
        'circle-color': ['get', 'c'],
        'circle-radius': size(5, 8, 13),
        'circle-stroke-color': 'rgba(255,255,255,0.9)',
        'circle-stroke-width': 2.5,
        'circle-pitch-alignment': 'map',
        'circle-emissive-strength': 1,
      },
    });
    await layer({
      'id': _lSel,
      'type': 'circle',
      'source': _src,
      'slot': 'top',
      'filter': [
        '==',
        ['get', 'id'],
        '',
      ],
      'paint': {
        'circle-color': 'rgba(0,0,0,0)',
        'circle-radius': size(11, 14, 19),
        'circle-stroke-color': ['get', 'c'],
        'circle-stroke-width': 2.5,
        'circle-pitch-alignment': 'map',
        'circle-emissive-strength': 1,
      },
    });
    for (final id in [_lCore, _lGlow]) {
      map.addInteraction(
        TapInteraction(FeaturesetDescriptor(layerId: id), (f, _) {
          final sid = f.properties['id'];
          if (sid is String) _app.onPin(sid);
        }),
      );
    }
    _ready = true;
    // Everything needs pushing to the fresh style.
    _sStories = null;
    _sSel = _sCat = _sArcs = _sStyle = null;
    _sLayers = null;
    _sDark = null;
    _sMode = null;
    await _sync();
  }

  /// Pushes app state that changed since the last sync to the map.
  Future<void> _sync() async {
    final map = _map;
    if (!_ready || map == null || !mounted) return;
    final st = map;
    final app = _app;
    final mode = app.globeMode;
    final dark = context.p.dark;

    Future<void> props(String layer, Map<String, Object> p) => st.setStyleLayerProperties(layer, jsonEncode(p));

    if (!identical(_sStories, app.stories)) {
      _sStories = app.stories;
      _pos = _spread(app.stories);
      await st.setStyleSourceProperty(
        _src,
        'data',
        jsonEncode({
          'type': 'FeatureCollection',
          'features': [
            for (final s in app.stories)
              {
                'type': 'Feature',
                'geometry': {
                  'type': 'Point',
                  'coordinates': [_pos[s.id]!.$1, _pos[s.id]!.$2],
                },
                'properties': {'id': s.id, 'cat': s.cat, 'n': s.n, 'c': _hex(sentColor(s.sent))},
              },
          ],
        }),
      );
      _schedulePops();
    }

    final selOn = mode == GlobeMode.globe || mode == GlobeMode.story || mode == GlobeMode.replay || mode == GlobeMode.settings;
    final sel = (selOn ? (mode == GlobeMode.replay ? app.replayStory : app.story?.id) : null) ?? '';
    if (sel != _sSel) {
      _sSel = sel;
      await props(_lSel, {
        'filter': [
          '==',
          ['get', 'id'],
          sel,
        ],
      });
      _schedulePops();
    }

    if (app.cat != _sCat) {
      _sCat = app.cat;
      final match = app.cat == 'All'
          ? ['literal', true]
          : [
              '==',
              ['get', 'cat'],
              app.cat,
            ];
      await props(_lCore, {
        'circle-opacity': ['case', match, 1, 0.25],
        'circle-stroke-opacity': ['case', match, 1, 0.25],
      });
      await props(_lGlow, {
        'circle-opacity': ['case', match, 0.75, 0.15],
      });
    }

    final l = app.layers;
    if (_sLayers == null || _sLayers!.heat != l.heat || _sLayers!.arcs != l.arcs || _sLayers!.pop != l.pop) {
      _sLayers = l;
      await st.setStyleLayerProperty(_lGlow, 'visibility', l.heat ? 'visible' : 'none');
      await st.setStyleLayerProperty(_lArcs, 'visibility', l.arcs ? 'visible' : 'none');
      _schedulePops();
    }

    // Vote-origin arcs (sample) into the selected story.
    final arcStory = mode == GlobeMode.replay ? (app.replayStory == null ? null : app.byId[app.replayStory]) : app.story;
    final showArcs = l.arcs && arcStory != null && (mode == GlobeMode.globe || mode == GlobeMode.story || mode == GlobeMode.replay);
    final arcKey = showArcs ? '${arcStory.id}:${app.stories.length}' : '';
    if (arcKey != _sArcs) {
      _sArcs = arcKey;
      final lines = !showArcs
          ? const <Object>[]
          : [
              for (final o in origins(arcStory, app.stories).where((o) => o.s != null && o.s!.id != arcStory.id))
                {
                  'type': 'Feature',
                  'properties': <String, Object>{},
                  'geometry': {'type': 'LineString', 'coordinates': _greatCircle((o.s!.lng, o.s!.lat), (arcStory.lng, arcStory.lat))},
                },
            ];
      await st.setStyleSourceProperty(_arcSrc, 'data', jsonEncode({'type': 'FeatureCollection', 'features': lines}));
    }
    if (dark != _sDark) {
      _sDark = dark;
      await st.setStyleLayerProperty(_lArcs, 'line-color', dark ? '#80ED99' : '#ffffff');
    }

    if (app.mapStyle != _sStyle) {
      _sStyle = app.mapStyle;
      final night = app.mapStyle == 'night';
      await st.setStyleLayerProperty(_lNight, 'visibility', night ? 'visible' : 'none');
      try {
        await st.setStyleImportConfigProperty('basemap', 'lightPreset', night ? 'night' : 'day');
      } catch (_) {}
    }

    // Re-frame the globe when the screen changes (padding moves the centre into the free area).
    if (mode != _sMode || app.freeTop != _sFreeTop) {
      final wasWelcome = _sMode == GlobeMode.welcome;
      _sMode = mode;
      _sFreeTop = app.freeTop;
      final padding = _padding(mode, _size.height, app.freeTop);
      if (mode == GlobeMode.welcome) {
        _interacted = false;
        map.easeTo(CameraOptions(padding: padding, zoom: _zoomFor('welcome', _size)), MapAnimationOptions(duration: 800));
      } else if (mode == GlobeMode.globe || mode == GlobeMode.replay) {
        final f = _flyTo;
        if (f != null && DateTime.now().difference(f.$3).inMilliseconds < 1600) {
          // A fly is under way (e.g. leaving the welcome screen): keep its target, update the padding.
          map.flyTo(CameraOptions(center: f.$1, zoom: f.$2, padding: padding), MapAnimationOptions(duration: 1200));
        } else if (!wasWelcome) {
          map.easeTo(CameraOptions(padding: padding), MapAnimationOptions(duration: 700));
        }
      }
      _schedulePops();
    }
  }

  void _onCamera(CameraChangedEventData d) {
    _center = d.cameraState.center;
    _schedulePops();
  }

  /// Lays out the headline cards; at most one projection round-trip in flight at a time.
  void _schedulePops() {
    if (_popBusy) {
      _popAgain = true;
      return;
    }
    _popBusy = true;
    _layoutPops().whenComplete(() {
      _popBusy = false;
      if (_popAgain) {
        _popAgain = false;
        _schedulePops();
      }
    });
  }

  /// Picks which headline cards fit (selected first, then hottest facing dots) and where.
  Future<void> _layoutPops() async {
    final map = _map;
    if (map == null || !_ready || !mounted) return;
    final app = _app;
    final mode = app.globeMode;
    final freeMode = mode == GlobeMode.globe && app.layers.pop;
    final selMode = mode == GlobeMode.globe || mode == GlobeMode.replay;
    final selId = mode == GlobeMode.replay ? app.replayStory : app.story?.id;
    final c = _center?.coordinates ?? (await map.getCameraState()).center.coordinates;
    const r = math.pi / 180;
    final cv = [math.cos(c.lat * r) * math.cos(c.lng * r), math.cos(c.lat * r) * math.sin(c.lng * r), math.sin(c.lat * r)];

    final cand = <(Story, double, bool)>[];
    for (final s in app.stories) {
      final sel = selMode && s.id == selId;
      if (!sel && !freeMode) continue;
      if (!sel && app.cat != 'All' && s.cat != app.cat) continue;
      final (lng, lat) = _pos[s.id] ?? (s.lng, s.lat);
      // How directly the dot faces the viewer (1 = centre of the globe, <0 = far side).
      final f = math.cos(lat * r) * math.cos(lng * r) * cv[0] + math.cos(lat * r) * math.sin(lng * r) * cv[1] + math.sin(lat * r) * cv[2];
      if (f < 0.15) continue;
      cand.add((s, f, sel));
    }
    cand.sort((a, b) => ((b.$3 ? 9 : 0) + b.$2 + b.$1.n / 20).compareTo((a.$3 ? 9 : 0) + a.$2 + a.$1.n / 20));
    final top = cand.take(14).toList();
    if (top.isEmpty) {
      if (_pops.isNotEmpty && mounted) setState(() => _pops = {});
      return;
    }
    final pts = await map.pixelsForCoordinates([
      for (final it in top) Point(coordinates: Position(_pos[it.$1.id]?.$1 ?? it.$1.lng, _pos[it.$1.id]?.$2 ?? it.$1.lat)),
    ]);
    if (!mounted) return;

    final w = _size.width, h = _size.height;
    final maxN = w > 700 ? 7 : 4;
    // The replay and home buttons sit on the right edge; keep cards clear of them.
    final right = w > 700 ? w - 4 : w - 76;
    final rects = <Offset>[];
    final at = <String, Offset>{};
    for (var i = 0; i < top.length && i < pts.length; i++) {
      final (s, f, sel) = top[i];
      final x = pts[i].x, y = pts[i].y;
      if (x < -20 || x > w + 20 || y < -20 || y > h + 20) continue;
      final rx = x - 16, ry = y - 80;
      var ok = sel || (at.length < maxN && f > 0.45 && ry > app.freeTop && y < h - 110 && rx > 4 && rx + _popW < right);
      if (ok && !sel) {
        for (final q in rects) {
          if (rx < q.dx + _popW + 6 && rx + _popW + 6 > q.dx && ry < q.dy + _popH + 6 && ry + _popH + 6 > q.dy) {
            ok = false;
            break;
          }
        }
      }
      if (!ok) continue;
      rects.add(Offset(rx, ry));
      at[s.id] = Offset(x, y);
    }
    setState(() => _pops = at);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    // Rebuilds on every app change; push anything new to the map after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());

    if (mapboxToken.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Mapbox token missing.\nRun with --dart-define=MAPBOX_TOKEN=pk.… (a public Mapbox token).',
            textAlign: TextAlign.center,
            style: body(13, c: context.p.muted),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        _size = box.biggest;
        final mode = app.globeMode;
        final showPops = mode == GlobeMode.globe || mode == GlobeMode.replay;
        return Stack(
          children: [
            Positioned.fill(
              child: MapWidget(
                key: const ValueKey('globe'),
                styleUri: globeStyle,
                textureView: true,
                // Kept in a field: a new viewport on rebuild would move the camera.
                viewport: _viewport ??= CameraViewportState(
                  center: Point(coordinates: Position(125, 22)),
                  zoom: _zoomFor('welcome', _size),
                ),
                onMapCreated: _onCreated,
                onStyleLoadedListener: _onStyle,
                onCameraChangeListener: _onCamera,
              ),
            ),
            if (showPops)
              for (final e in _pops.entries)
                if (app.byId[e.key] case final s?)
                  Positioned(
                    left: e.value.dx - 16,
                    top: e.value.dy,
                    // Lifted by its own height, so the stem ends on the dot whatever the text size.
                    child: FractionalTranslation(
                      translation: const Offset(0, -1),
                      child: _PinCard(s: s, selected: s.id == (mode == GlobeMode.replay ? app.replayStory : app.story?.id)),
                    ),
                  ),
          ],
        );
      },
    );
  }
}

class _PinCard extends StatelessWidget {
  const _PinCard({required this.s, required this.selected});
  final Story s;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final c = sentColor(s.sent);
    final app = AppScope.of(context);
    return SizedBox(
      width: _popW,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => app.onPin(s.id),
            child: Semantics(
              button: true,
              label: '${s.city}: ${s.title}',
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                decoration: BoxDecoration(
                  color: p.dark ? const Color(0xE60A1A28) : const Color(0xEBFFFFFF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: selected ? c : p.glassLine),
                  boxShadow: p.shadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${s.cc} · ${s.city}'.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: mono(9.5, c: p.muted, ls: 0.06),
                          ),
                        ),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          fmtS(s.sent),
                          style: mono(9.5, w: FontWeight.w700, c: p.fg, ls: 0),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      s.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: body(12.5, w: FontWeight.w700, h: 1.25),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 15),
            child: Container(
              width: 1.5,
              height: 14,
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c, c.withValues(alpha: 0)]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
