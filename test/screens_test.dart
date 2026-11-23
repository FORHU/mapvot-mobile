// Renders every screen with sample stories at phone sizes, light and dark, and fails on
// any layout overflow or exception. The globe shows its "token missing" placeholder
// (no MAPBOX_TOKEN in tests), so Mapbox itself isn't exercised here.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapvot/src/app_state.dart';
import 'package:mapvot/src/models.dart';
import 'package:mapvot/src/recorder.dart';
import 'package:mapvot/src/sample.dart';
import 'package:mapvot/src/shell.dart';
import 'package:mapvot/src/theme.dart';

final _now = DateTime.now();

Map<String, dynamic> _cluster(int i, {required String title, required String city, required String cc, required double sent, bool ratings = true}) {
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
      for (var a = 0; a < 3; a++)
        {
          'id': 'a$i$a',
          'title': 'A fairly long article headline number $a about $city that wraps onto two lines',
          'publisher': 'Outlet $a',
          'sourceUrl': 'https://example.com/$i/$a',
          'publishedAt': _now.subtract(Duration(minutes: 20 + a * 15)).toIso8601String(),
          'initialSentiment': -sent / 2,
        },
    ],
    if (ratings)
      'ratings': {
        'total': i == 1 ? 0 : 12,
        'counts': {'mis': 3, 'bias': 5, 'lie': 1, 'trust': 6, 'acc': 4, 'rec': 5},
      },
  };
}

List<Story> _stories() => [
  Story.fromCluster(
    _cluster(0, title: 'Lawmakers clash over a very long and complicated budget bill late into the night', city: 'Manila', cc: 'PH', sent: -0.62),
  ),
  Story.fromCluster(_cluster(1, title: 'Rate cut lifts markets', city: 'Manila', cc: 'PH', sent: 0.41)),
  Story.fromCluster(
    _cluster(2, title: 'Floods displace thousands across the northern provinces', city: 'Jakarta', cc: 'ID', sent: -0.3, ratings: false),
  ),
  Story.fromCluster(_cluster(3, title: 'New transit line opens', city: 'Tokyo', cc: 'JP', sent: 0.7)),
  Story.fromCluster(_cluster(4, title: 'Teachers strike for a third day', city: 'Nairobi', cc: 'KE', sent: -0.05)),
];

Cycle _cycle() => Cycle(phase: 'SHOCK_0_6H', startsAt: _now.subtract(const Duration(hours: 3)), endsAt: _now.add(const Duration(hours: 9)));

Future<AppState> _pump(WidgetTester tester, {required bool dark, required Size size, Screen screen = Screen.globe}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
  addTearDown(tester.view.reset);
  final app = AppState.test();
  app.debugSeed(_stories(), _cycle(), screen: screen);
  await tester.pumpWidget(
    AppScope(
      state: app,
      child: MaterialApp(theme: buildTheme(dark ? Pal.darkPal : Pal.light), home: const Shell()),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

Future<void> _go(WidgetTester tester, AppState app, Screen s) async {
  app.go(s);
  await tester.pumpAndSettle();
  final e = tester.takeException();
  expect(e, isNull, reason: "screen ${s.name}: ${e is FlutterError ? e.toStringDeep() : e}");
}

/// Lets toasts and other short timers run out so the test ends cleanly.
Future<void> _drain(WidgetTester tester, AppState app) async {
  app.go(Screen.globe);
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    useGoogleFonts = false;
    Recorder.useMic = false;
  });

  for (final dark in [false, true]) {
    for (final size in [const Size(390, 844), const Size(360, 640)]) {
      final tag = '${dark ? 'dark' : 'light'} ${size.width.toInt()}x${size.height.toInt()}';

      testWidgets('every screen renders without overflow ($tag)', (tester) async {
        final app = await _pump(tester, dark: dark, size: size, screen: Screen.welcome);
        expect(find.text('GLOBAL SENTIMENT OBSERVATORY'), findsOneWidget);

        await _go(tester, app, Screen.globe);
        expect(find.textContaining('TOP STORIES'), findsOneWidget);
        expect(find.text(app.deck.first.title), findsWidgets);

        app.setSheet(Sheet.story);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('World mood'), findsOneWidget);
        // Scroll the story to the bottom: ratings, vote origins, articles.
        await tester.drag(find.text('World mood'), const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(find.text('ORIGINAL REPORTING'), findsOneWidget);
        expect(tester.takeException(), isNull);

        app.setSheet(Sheet.settings);
        await tester.pumpAndSettle();
        expect(find.text('Night lights'), findsOneWidget);
        expect(tester.takeException(), isNull);
        app.setSheet(null);

        for (final s in [Screen.search, Screen.voices, Screen.pulse, Screen.evidence, Screen.voice]) {
          await _go(tester, app, s);
        }
        await _drain(tester, app);
      });

      testWidgets('record → rate flow ($tag)', (tester) async {
        final app = await _pump(tester, dark: dark, size: size);
        await _go(tester, app, Screen.voice);

        // No microphone in tests: the recorder runs a simulated clip.
        await tester.tap(find.bySemanticsLabel('Start recording'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(app.toastMsg?.msg, contains('simulated'));
        await tester.tap(find.bySemanticsLabel('Stop recording'));
        // Let the "simulated" toast clear so it doesn't cover the picks.
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(find.text('Pick exactly 2 that describe this story'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Lie'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lie'));
        await tester.pumpAndSettle();
        expect(find.text('A Lie rating needs proof'), findsOneWidget);
        await tester.ensureVisible(find.text('Accurate'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Accurate'));
        await tester.pumpAndSettle();
        // A Lie pick needs a source link before it can be sent.
        expect(find.text('Add proof to send'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'https://example.org/fact-check');
        await tester.pumpAndSettle();
        expect(find.text('Send reaction'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Tests have no network (every request gets HTTP 400): the reader stays on the picks with a toast.
        await tester.tap(find.text('Send reaction'));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pumpAndSettle();
        expect(app.toastMsg?.msg, contains("Couldn't save"));
        expect(find.text('Send reaction'), findsOneWidget);
        await _drain(tester, app);
      });

      testWidgets('replay plays through ($tag)', (tester) async {
        final app = await _pump(tester, dark: dark, size: size);
        // Not _go: the replay's progress timer never lets pumpAndSettle settle.
        app.go(Screen.replay);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('TODAY IN 60 SECONDS'), findsOneWidget);
        expect(app.replayStory, isNotNull);
        // Tap the right half to skip through all stories to the end card.
        for (var i = 0; i < 6; i++) {
          // Upper third: always the tap zone, above the story card.
          await tester.tapAt(Offset(size.width - 40, size.height / 3));
          await tester.pump(const Duration(milliseconds: 500));
        }
        await tester.pump(const Duration(seconds: 2));
        expect(find.textContaining('That was today'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _drain(tester, app);
      });
    }
  }

  test('sample generator matches mapvot-web', () {
    // Values from mapvot-web's sample.ts seeded(), so both apps show the same sample data.
    final r = seeded('abc');
    expect([r(), r(), r()], [0.8008, 0.4575, 0.743]);
    final q = seeded('c0v');
    expect([q(), q()], [0.2077, 0.9306]);
  });
}
