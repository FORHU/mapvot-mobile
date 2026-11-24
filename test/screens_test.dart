// Renders every state of the one screen with sample stories at phone sizes, light and
// dark, and fails on any layout overflow or exception. The globe shows its "token missing"
// placeholder (no MAPBOX_TOKEN in tests), so Mapbox and the cards pinned to it aren't
// exercised here; the link logic behind them is covered by the unit tests below.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapvot/src/app_state.dart';
import 'package:mapvot/src/geo.dart';
import 'package:mapvot/src/links.dart';
import 'package:mapvot/src/models.dart';
import 'package:mapvot/src/recorder.dart';
import 'package:mapvot/src/sample.dart';
import 'package:mapvot/src/sfx.dart';
import 'package:mapvot/src/shell.dart';
import 'package:mapvot/src/theme.dart';

final _now = DateTime.now();

Map<String, dynamic> _cluster(int i, {required String title, required String city, required String cc, required double sent, int articles = 3}) {
  final t = _now.subtract(Duration(minutes: 30 + i * 40)).toIso8601String();
  return {
    'id': 'c$i',
    'l1Theme': title,
    'l2Category': categories[i % 3],
    'aiSummary': 'Summary for $title. ' * 3,
    'city': city,
    'countryCode': cc,
    'lat': 10.0 + i,
    'lng': 120.0 + i,
    'sentimentScore': sent,
    'articleCount': 3 + i,
    'imageUrl': null,
    'createdAt': t,
    'updatedAt': _now.subtract(Duration(minutes: i * 5)).toIso8601String(),
    'articles': [
      for (var a = 0; a < articles; a++)
        {
          'id': 'a$i$a',
          'title': 'A fairly long article headline number $a about $city that wraps onto two lines',
          'publisher': 'Outlet $a',
          'sourceUrl': 'https://example.com/$i/$a',
          'publishedAt': _now.subtract(Duration(days: a, minutes: 20)).toIso8601String(),
          'initialSentiment': -sent / 2,
        },
    ],
  };
}

List<Story> _stories() => [
  Story.fromCluster(
    _cluster(
      0,
      title: 'Lawmakers clash over a very long and complicated budget bill late into the night',
      city: 'Manila',
      cc: 'PH',
      sent: -0.62,
      articles: 8,
    ),
  ),
  Story.fromCluster(_cluster(1, title: 'Rate cut lifts markets', city: 'Manila', cc: 'PH', sent: 0.41)),
  Story.fromCluster(_cluster(2, title: 'Floods displace thousands across the northern provinces', city: 'Jakarta', cc: 'ID', sent: -0.3)),
  Story.fromCluster(_cluster(3, title: 'New transit line opens', city: 'Tokyo', cc: 'JP', sent: 0.7)),
  Story.fromCluster(_cluster(4, title: 'Teachers strike for a third day', city: 'Nairobi', cc: 'KE', sent: -0.05)),
];

Cycle _cycle() => Cycle(phase: 'SHOCK_0_6H', startsAt: _now.subtract(const Duration(hours: 3)), endsAt: _now.add(const Duration(hours: 9)));

Future<AppState> _pump(WidgetTester tester, {required bool dark, required Size size, bool welcome = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
  addTearDown(tester.view.reset);
  final app = AppState.test()..welcome = welcome;
  app.debugSeed(_stories(), _cycle());
  await tester.pumpWidget(
    AppScope(
      state: app,
      child: MaterialApp(theme: buildTheme(dark ? Pal.darkPal : Pal.light), home: const Shell()),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

/// Settles and fails with the first exception (overflows included), naming the step.
Future<void> _ok(WidgetTester tester, String step) async {
  await tester.pumpAndSettle();
  final e = tester.takeException();
  expect(e, isNull, reason: '$step: ${e is FlutterError ? e.toStringDeep() : e}');
}

/// Lets toasts and other short timers run out so the test ends cleanly.
Future<void> _drain(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    useGoogleFonts = false;
    Recorder.useMic = false;
    Sounds.enabled = false;
  });

  for (final dark in [false, true]) {
    for (final size in [const Size(390, 844), const Size(360, 640)]) {
      final tag = '${dark ? 'dark' : 'light'} ${size.width.toInt()}x${size.height.toInt()}';

      testWidgets('welcome, country and its states ($tag)', (tester) async {
        final app = await _pump(tester, dark: dark, size: size, welcome: true);
        expect(find.text('GLOBAL SENTIMENT OBSERVATORY'), findsOneWidget);
        await tester.tap(find.text('Start with Philippines'));
        await _ok(tester, 'start');
        expect(app.welcome, isFalse);
        expect(find.textContaining('headlines around Philippines'), findsOneWidget);

        app.togglePicker();
        await _ok(tester, 'picker');
        expect(find.text('Japan'), findsOneWidget);
        await tester.tap(find.text('Japan'));
        await _ok(tester, 'pick Japan');
        expect(app.cc, 'JP');

        app.pickCountry('FR');
        await _ok(tester, 'empty country');
        expect(find.text('No issues in France yet today'), findsOneWidget);

        app.debugSeed(const [], null);
        app.error = 'HTTP 502';
        app.pickCountry('PH');
        await _ok(tester, 'error');
        expect(find.text("Couldn't load today's headlines"), findsOneWidget);
        await _drain(tester);
      });

      testWidgets('mind map: vote, voices, record, deeper, link ($tag)', (tester) async {
        final app = await _pump(tester, dark: dark, size: size);
        final s = app.stories.first;
        app.openStory(s.id);
        await _ok(tester, 'open headline');
        expect(find.text('Mind map'), findsOneWidget);
        expect(find.textContaining('support'), findsWidgets);

        // first tap selects a link: its six marks show in the dock
        final first = app.root!.kids.first;
        app.tapLink(first.id);
        await _ok(tester, 'select link');
        expect(find.text('Misinfo'), findsOneWidget);
        final before = first.votes(Mark.lie);
        await tester.tap(find.text('Lie'));
        await _ok(tester, 'vote');
        expect(first.my, Mark.lie);
        expect(first.votes(Mark.lie), before + 1);
        expect(find.textContaining('You voted'), findsOneWidget);
        await tester.tap(find.text('Lie'));
        await _ok(tester, 'undo vote');
        expect(first.my, isNull);

        // voices on the link, then a simulated recording (no microphone in tests)
        app.setNtab(DockTab.voices);
        await _ok(tester, 'voices');
        app.recStart();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Recording…'), findsOneWidget);
        expect(tester.takeException(), isNull);
        app.recStop();
        await _ok(tester, 'recorded');
        expect(app.clipsOn(first).first.mine, isTrue);
        expect(find.textContaining('Simulated clip'), findsOneWidget);

        // second tap opens the link's own links
        app.tapLink(first.id);
        await _ok(tester, 'deeper');
        expect(app.nsel, first.id);
        expect(find.text(first.outlet), findsWidgets);

        // link a source to it, then link the same one again: +1, not a copy
        app.attachOpen(Side.against);
        await _ok(tester, 'attach form');
        expect(find.textContaining('Already on the map?'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'www.youtube.com/watch?v=abc&utm_source=x');
        await tester.pump();
        await tester.tap(find.widgetWithText(GestureDetector, 'Link').last);
        await _ok(tester, 'attach');
        // linking rebuilds the tree, so look the link up again
        final mine = app.root!.find(first.id)!.kids.where((k) => k.mine).toList();
        expect(mine, hasLength(1));
        expect(mine.first.kind, Kind.yt);
        expect(mine.first.side, Side.against);
        expect(app.attach('https://youtube.com/watch?v=abc'), isTrue);
        await _ok(tester, 'attach again');
        expect(app.root!.find(mine.first.id)!.by, 2);
        expect(app.toastMsg?.msg, contains('+1'));

        app.up();
        await _ok(tester, 'up');
        expect(app.nsel, isNull);

        app.setLens(Lens.history);
        await _ok(tester, 'history');
        expect(find.text('positive today'), findsOneWidget);
        app.setHday(histDays - 2);
        await _ok(tester, 'history day');
        await _drain(tester);
      });
    }
  }

  group('links', () {
    test('urls: same link however it was pasted', () {
      expect(normUrl('https://www.youtube.com/watch?v=1&utm_source=x#t'), normUrl('youtube.com/watch?v=1'));
      expect(cleanUrl('example.com/a'), 'https://example.com/a');
      expect(cleanUrl('not a link'), isNull);
      expect(cleanUrl('nodot'), isNull);
      expect(kindOf('https://x.com/a/status/1'), Kind.x);
      expect(kindOf('https://fb.com/post'), Kind.fb);
      expect(kindOf('https://news.example/x'), Kind.news);
    });

    test('tree: articles are Support links; the reader\'s links, marks and +1s apply', () {
      final s = _stories().first;
      final store = LinkStore()
        ..added.add(AddedLink(id: '${s.id}-u1', story: s.id, parent: s.id, side: Side.against, url: 'https://x.com/a', from: 'PH', at: _now))
        ..added.add(AddedLink(id: '${s.id}-u1.u2', story: s.id, parent: '${s.id}-u1', side: Side.support, url: 'https://b.org', from: 'PH', at: _now))
        ..votes['a:a00'] = Mark.trust
        ..plus['a:a00'] = 2;
      final root = buildTree(s, store);
      expect(root.kids.where((k) => k.side == Side.support), hasLength(8));
      final art = root.find('a:a00')!;
      expect(art.my, Mark.trust);
      expect(art.by, art.byBase + 2);
      final mine = root.find('${s.id}-u1')!;
      expect(mine.side, Side.against);
      expect(mine.total, 0);
      expect(mine.top, isNull);
      expect(mine.kids.single.id, '${s.id}-u1.u2');
      expect(mine.kids.single.path.map((n) => n.id), [s.id, '${s.id}-u1', '${s.id}-u1.u2']);

      final round = LinkStore.decode(store.encode(), _now);
      expect(round.added, hasLength(2));
      expect(round.votes['a:a00'], Mark.trust);
      expect(round.plus['a:a00'], 2);
      expect(LinkStore.decode(store.encode(), _now.add(const Duration(days: 3))).added, isEmpty);
    });

    test('pages: 3 per side, the reader\'s own first', () {
      final s = _stories().first;
      final store = LinkStore()
        ..added.add(AddedLink(id: 'mine', story: s.id, parent: s.id, side: Side.support, url: 'https://m.org', from: 'PH', at: _now));
      final root = buildTree(s, store);
      expect(pagesOf(root), 3); // 9 support links
      final p0 = sidePage(root, Side.support, 0);
      expect(p0.items.first.id, 'mine');
      expect(p0.items, hasLength(3));
      expect(sidePage(root, Side.support, 2).items, hasLength(3));
      expect(sidePage(root, Side.against, 0).items, isEmpty);
      expect(sidePage(root, Side.support, 9).page, 2);
    });

    test('geo: against to the west, support to the east, deeper is smaller', () {
      final s = _stories().first;
      final store = LinkStore()
        ..added.add(AddedLink(id: 'x', story: s.id, parent: s.id, side: Side.against, url: 'https://a.org', from: 'PH', at: _now));
      final root = buildTree(s, store);
      final g = buildGeo(s, root, root, const {}, (_) => 0);
      final cards = g.items.where((i) => i.kind == GeoKind.card && !i.n.root);
      for (final c in cards) {
        expect(c.side == Side.against ? c.lng < s.lng : c.lng > s.lng, isTrue);
      }
      expect(g.items.where((i) => i.kind == GeoKind.label), hasLength(2));
      expect(g.items.where((i) => i.kind == GeoKind.pager), hasLength(1));
      expect(g.zoom, refZoom);

      final first = sidePage(root, Side.support, 0).items.first;
      final g2 = buildGeo(s, root, first, const {}, (_) => 2);
      expect(g2.focusItem.n, first);
      expect(g2.zoom, refZoom + 1);
      expect(g2.items.where((i) => i.kind == GeoKind.voices), hasLength(1));
      expect(g2.items.where((i) => i.kind == GeoKind.empty), hasLength(2)); // no links of its own yet
    });

    test('marks: top mark colours a card; doubt shrinks it', () {
      final s = _stories().first;
      final root = buildTree(s, LinkStore());
      final n = root.kids.first;
      expect(n.top, isNotNull);
      final lie = LinkNode(
        id: 'l',
        storyId: s.id,
        parent: root,
        kind: Kind.news,
        side: Side.against,
        outlet: 'o',
        title: 't',
        url: 'https://l.org',
        from: 'PH',
        base: {Mark.lie: 50},
      );
      final trust = LinkNode(
        id: 't',
        storyId: s.id,
        parent: root,
        kind: Kind.news,
        side: Side.support,
        outlet: 'o',
        title: 't',
        url: 'https://t.org',
        from: 'PH',
        base: {Mark.trust: 50},
      );
      expect(lie.color, Mark.lie.color);
      expect(lie.scale, lessThan(trust.scale));
      trust.my = Mark.trust;
      expect(trust.votes(Mark.trust), 51);
    });

    test('history: runs up to 7 days and ends on today\'s mood', () {
      final s = _stories().first; // first article 7 days ago
      final h = history(s, _now);
      expect(h, hasLength(histDays));
      expect(daysRunning(s, _now), 7);
      expect(h.last!.pos, closeTo((s.sent + 1) / 2, 0.01));
      final fresh = _stories()[1]; // articles over the last 3 days
      expect(history(fresh, _now).whereType<HistDay>(), hasLength(daysRunning(fresh, _now)));
    });
  });

  test('sample generator matches mapvot-web', () {
    // Values from mapvot-web's sample.ts seeded(), so both apps show the same sample data.
    final r = seeded('abc');
    expect([r(), r(), r()], [0.8008, 0.4575, 0.743]);
    final q = seeded('c0v');
    expect([q(), q()], [0.2077, 0.9306]);
  });
}
