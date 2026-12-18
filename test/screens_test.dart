// Renders every state of the one screen with sample stories at phone sizes, light and
// dark, and fails on any layout overflow or exception. The globe shows its "token missing"
// placeholder (no MAPBOX_TOKEN in tests), so Mapbox and the cards pinned to it aren't
// exercised here; the link logic behind them is covered by the unit tests below.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapvot/src/app_state.dart';
import 'package:mapvot/src/api.dart';
import 'package:mapvot/src/geo.dart';
import 'package:mapvot/src/links.dart';
import 'package:mapvot/src/models.dart';
import 'package:mapvot/src/recorder.dart';
import 'package:mapvot/src/history_data.dart';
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
  for (final s in app.stories) {
    app.headlineMetrics[s.id] = HeadlineMetrics(
      feelings: {for (final e in emotions.keys) e: 0},
      claims: SideCount(0, 0),
      parts: [],
      participants: 0,
      unknown: 0,
    );
  }
  for (final story in app.stories) {
    app.histories[story.id] = [
      CycleStat.fromJson({
        'clusterId': story.id,
        'startsAt': _cycle().startsAt.toIso8601String(),
        'marks': <String, dynamic>{},
        'claims': {'against': 0, 'support': 0},
        'feelings': <String, dynamic>{},
        'byCountry': {'marks': <String, dynamic>{}, 'claims': <String, dynamic>{}, 'feelings': <String, dynamic>{}},
      }),
    ];
    app.months[story.cc] = [];
  }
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
  final orig = FlutterError.onError;
  // Keeps where the error came from (an overflow names its widget), which takeException drops.
  String? where;
  FlutterError.onError = (d) {
    where ??= d.toString().split('\n').where((l) => l.contains('was:') || l.contains('.dart:')).take(3).join(' | ');
    orig?.call(d);
  };
  await tester.pumpAndSettle();
  FlutterError.onError = orig;
  final e = tester.takeException();
  expect(e, isNull, reason: '$step: $e ${where ?? ''}');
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

      testWidgets('v4 back a level: claim, then headline, then country ($tag)', (tester) async {
        final app = await _pump(tester, dark: dark, size: size);
        final s = app.stories.first;
        app.openStory(s.id);
        await _ok(tester, 'open headline');
        final first = app.root!.kids.first;
        app.tapLink(first.id);
        await _ok(tester, 'open claim');
        expect(find.byKey(const ValueKey('lens-back')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('lens-back')));
        await _ok(tester, 'back: close the card');
        expect(app.lsel, isNull);
        expect(app.nsel, first.id);
        app.back();
        await _ok(tester, 'back: up to the headline');
        expect(app.nsel, isNull);
        app.back();
        await _ok(tester, 'back: to the country');
        expect(app.open, isFalse);
        expect(app.cc, s.cc);
        await _drain(tester);
      });

      testWidgets('mind map: headline card, claim card, vote, voices, record, report, claim ($tag)', (tester) async {
        final app = await _pump(tester, dark: dark, size: size);
        final s = app.stories.first;
        app.openStory(s.id);
        await _ok(tester, 'open headline');
        expect(find.text('Mind map'), findsOneWidget);
        expect(find.text('Trending'), findsOneWidget);
        expect(app.hidden, {Mark.unrel}); // "Not related" starts hidden
        app.toggleStatus(Mark.lie);
        await _ok(tester, 'hide lie');
        expect(app.hidden, {Mark.unrel, Mark.lie});
        // v3.1: V hides every status that falls; a second tap brings them all back
        await tester.tap(find.byKey(const ValueKey('sfg-dn')));
        await _ok(tester, 'hide V');
        expect(app.hidden, {Mark.unrel, ...Mark.downs});
        app.toggleGroup(false);
        expect(app.hidden, {Mark.unrel});
        app.toggleStatus(Mark.lie);
        app.toggleStatus(Mark.lie);

        // the headline grows into its card: who posted it, the cycle, feelings, sides, who joined
        app.tapLink(s.id);
        await _ok(tester, 'headline card');
        expect(app.hopen, isTrue);
        expect(find.textContaining('Headline by Grok'), findsOneWidget);
        expect(find.textContaining('left'), findsWidgets);
        expect(find.text('Who joined'), findsOneWidget);
        app.closeCard();
        await _ok(tester, 'close headline card');

        // one tap on a claim zooms to it, shows its claims and opens its card
        final first = app.root!.kids.first;
        app.tapLink(first.id);
        await _ok(tester, 'open claim');
        expect(app.nsel, first.id);
        expect(app.lsel, first.id);
        expect(find.textContaining('Vote ·'), findsOneWidget);
        expect(find.text('ARTICLE'), findsOneWidget);
        // v4: claims open folded; tap a panel to expand it, tap it again to fold
        expect(app.otab, isNull);
        expect(find.byKey(const ValueKey('vote-lie')), findsNothing);
        app.setOtab(ClaimTab.vote);
        await _ok(tester, 'expand vote');
        expect(app.otab, ClaimTab.vote);
        app.setOtab(ClaimTab.vote);
        expect(app.otab, isNull);
        app.setOtab(ClaimTab.vote);
        await _ok(tester, 'expand vote again');
        final before = first.votes(Mark.lie);
        final lie = find.byKey(const ValueKey('vote-lie'));
        await tester.ensureVisible(lie);
        await tester.tap(lie);
        await _ok(tester, 'vote');
        expect(first.my, Mark.lie);
        expect(first.votes(Mark.lie), before + 1);
        expect(find.textContaining('You voted'), findsOneWidget);
        await tester.ensureVisible(lie);
        await tester.tap(lie);
        await _ok(tester, 'undo vote');
        expect(first.my, isNull);
        app.vote(first.id, Mark.unrel);
        await _ok(tester, 'not related');
        expect(first.my, Mark.unrel);
        app.vote(first.id, Mark.unrel);

        app.setOtab(ClaimTab.post);
        await _ok(tester, 'full post');
        expect(find.text('Open on News'), findsOneWidget);

        // voices: filter by feeling and by status
        app.setOtab(ClaimTab.voices);
        await _ok(tester, 'voices');
        app.setVfE('Angry');
        await _ok(tester, 'filter angry');
        expect(app.filteredVoices(first).every((c) => c.emo == 'Angry'), isTrue);
        app.setVfS(Mark.trust);
        await _ok(tester, 'filter trust');
        expect(app.filteredVoices(first).every((c) => c.emo == 'Angry' && c.st == Mark.trust), isTrue);

        // record: pick a status first, then a simulated recording (no microphone in tests)
        expect(app.voicesLeft(first), voiceLimit);
        app.recPickOpen();
        await _ok(tester, 'pick status');
        expect(find.text('How would you mark this claim?'), findsOneWidget);
        app.setRecSt(Mark.bias);
        app.recStart();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.textContaining('Recording…'), findsOneWidget);
        expect(tester.takeException(), isNull);
        app.recStop();
        await _ok(tester, 'recorded');
        final clip = app.clipsOn(first).first;
        expect(clip.mine, isTrue);
        expect(clip.st, Mark.bias);
        expect(clip.emo, 'Frustrated');
        expect(app.otab, ClaimTab.voices);
        expect(find.textContaining('Simulated clip'), findsOneWidget);

        // five voices per claim every 30 minutes
        for (var i = 1; i < voiceLimit; i++) {
          app.recPickOpen();
          app.setRecSt(Mark.trust);
          app.recStart();
          await tester.pump(const Duration(milliseconds: 100));
          app.recStop();
          await tester.pump();
        }
        await _ok(tester, 'limit');
        expect(app.voicesLeft(first), 0);
        expect(find.textContaining('Next in'), findsOneWidget);
        app.recPickOpen();
        expect(app.recPick, isFalse);
        expect(app.toastMsg?.msg, contains('voices on this claim'));

        // reports never delete; the reader's report counts
        final reps = first.reports;
        app.reportClaim(first.id);
        await _ok(tester, 'report');
        expect(first.reports, reps + 1);
        app.reportClaim(first.id);

        // fold the card to a pill and back
        app.setLmin(true);
        await _ok(tester, 'pill');
        app.setLmin(false);
        await _ok(tester, 'unfold');

        // add a claim to it, then the same link again: +1, not a copy
        app.attachOpen(Side.against);
        await _ok(tester, 'attach form');
        expect(find.textContaining('Already on the map?'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'www.tiktok.com/@a/video/1?utm_source=x');
        await tester.pump();
        expect(find.textContaining('TikTok · tiktok.com'), findsOneWidget);
        final add = find.text('Add claim');
        await tester.ensureVisible(add);
        await tester.tap(add);
        await _ok(tester, 'attach');
        // adding rebuilds the tree, so look the claim up again
        final mine = app.root!.find(first.id)!.kids.where((k) => k.mine).toList();
        expect(mine, hasLength(1));
        expect(mine.first.kind, Kind.tt);
        expect(mine.first.media, 'Video');
        expect(mine.first.side, Side.against);
        expect(app.lsel, isNull); // the card closes and the new claim shows on the map
        expect(app.attach('https://tiktok.com/@a/video/1'), isTrue);
        await _ok(tester, 'attach again');
        expect(app.root!.find(mine.first.id)!.by, 2);
        expect(app.toastMsg?.msg, contains('+1'));

        app.up();
        await _ok(tester, 'up');
        expect(app.nsel, isNull);

        // just the map: every claim and panel hidden
        app.toggleMapOnly();
        await _ok(tester, 'map only');
        expect(find.text('Trust'), findsNothing);
        app.toggleMapOnly();
        await _ok(tester, 'claims back');
        expect(find.text('Trust'), findsOneWidget);

        // trending slides
        app.openTrend();
        await _ok(tester, 'trending');
        expect(find.text("What's trending"), findsOneWidget);
        expect(find.text('THE TOPIC'), findsOneWidget);
        expect(trendList(app.root!), isEmpty);
        app.trendStep(1);
        await _ok(tester, 'empty trending closes');
        expect(app.trend, isNull);

        // history: cycles, layers, a country, then the month
        app.setLens(Lens.history);
        await _ok(tester, 'history');
        expect(find.text('This cycle'), findsOneWidget);
        expect(find.text('This headline'), findsOneWidget);
        app.setHlayer(HLayer.voices);
        app.setHcyc(0);
        app.pickHcc('PH');
        await _ok(tester, 'history country');
        expect(find.text('Activity · last 7 days'), findsOneWidget);
        app.setHview(HistView.month);
        await _ok(tester, 'month');
        expect(find.textContaining('headlines ·'), findsOneWidget);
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
      expect(kindOf('https://www.tiktok.com/@a/video/1'), Kind.tt);
      expect(toApiEmotion('Overwhelmed'), 'Overwhelmed');
      expect(toApiEmotion('Sad'), 'Sad');
      expect(toApiEmotion('Happy'), 'Happy');
      expect(toApiEmotion('Angry'), 'Angry');
      expect(fromApiEmotion('Relieved'), 'Happy');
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

    test('pages: 2 per side (v4 ring), the reader\'s own first', () {
      final s = _stories().first;
      final store = LinkStore()
        ..added.add(AddedLink(id: 'mine', story: s.id, parent: s.id, side: Side.support, url: 'https://m.org', from: 'PH', at: _now));
      final root = buildTree(s, store);
      expect(pagesOf(root), 5); // 9 support links
      final p0 = sidePage(root, Side.support, 0);
      expect(p0.items.first.id, 'mine');
      expect(p0.items, hasLength(2));
      expect(sidePage(root, Side.support, 4).items, hasLength(1));
      expect(sidePage(root, Side.against, 0).items, isEmpty);
      expect(sidePage(root, Side.support, 9).page, 4);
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

      // two cards per side, one above and one below the headline's middle
      final sup = cards.where((c) => c.side == Side.support).toList();
      expect(sup, hasLength(2));
      expect(sup[0].y < g.items.first.y && sup[1].y > g.items.first.y, isTrue);

      final first = sidePage(root, Side.support, 0).items.first;
      final g2 = buildGeo(s, root, first, const {}, (_) => 2);
      expect(g2.focusItem.n, first);
      // v4: each level deeper is 75% the size; opening a link zooms in by 1/0.75
      expect(g2.zoom, closeTo(refZoom + math.log(4 / 3) / math.ln2, 1e-9));
      final deeper = g2.items.where((i) => i.kind == GeoKind.card && i.parent == g2.focusItem);
      expect(deeper.every((i) => i.u == g2.focusItem.u * sub), isTrue);
      expect(g2.items.where((i) => i.kind == GeoKind.voices), hasLength(1));
      expect(g2.items.where((i) => i.kind == GeoKind.empty), hasLength(2)); // no links of its own yet
    });

    test('marks: top mark colours a card; doubt shrinks it', () {
      final s = _stories().first;
      final root = buildTree(s, LinkStore());
      final n = root.kids.first;
      expect(n.top, isNull);
      expect(n.total, 0);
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

      // v3.1 Λ/V tally: holds up = trust + accurate + recommended, falls = misinformed + bias + lie
      final mixed = LinkNode(
        id: 'm',
        storyId: s.id,
        parent: root,
        kind: Kind.news,
        side: Side.support,
        outlet: 'o',
        title: 't',
        url: 'https://m.org',
        from: 'PH',
        base: {Mark.trust: 3, Mark.rec: 2, Mark.bias: 4, Mark.lie: 1, Mark.unrel: 9},
      );
      expect((mixed.upVotes, mixed.downVotes), (5, 5));
      mixed.my = Mark.accurate;
      expect((mixed.upVotes, mixed.downVotes), (6, 5));
    });

    test('statuses: off-topic and reported claims sink below the others', () {
      final s = _stories().first;
      final root = buildTree(s, LinkStore());
      LinkNode mk(String id, Map<Mark, int> v) => LinkNode(
        id: id,
        storyId: s.id,
        parent: root,
        kind: Kind.news,
        side: Side.against,
        outlet: 'o',
        title: 't',
        url: 'https://$id.org',
        from: 'PH',
        base: v,
      );
      final off = mk('off', {Mark.unrel: 500});
      final rep = mk('rep', {Mark.trust: 400})..repBase = claimReportLimit;
      final ok = mk('ok', {Mark.trust: 3});
      root.kids.addAll([off, rep, ok]);
      expect(off.sunk, isTrue);
      expect(rep.sunk, isTrue);
      expect(sidePage(root, Side.against, 0).all.first, ok);
    });

    test('articles start without any generated engagement or trending activity', () {
      final s = _stories().first;
      final root = buildTree(s, LinkStore());
      for (final node in root.all) {
        expect(node.total, 0);
        expect(node.reports, 0);
        expect(node.emoBase, isEmpty);
        expect(node.hot, 0);
        expect(node.by, 0);
      }
      expect(trendList(root), isEmpty);
    });
  });
}
