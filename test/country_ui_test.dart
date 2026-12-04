import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapvot/src/api.dart';
import 'package:mapvot/src/app_state.dart';
import 'package:mapvot/src/links.dart';
import 'package:mapvot/src/models.dart';
import 'package:mapvot/src/sfx.dart';
import 'package:mapvot/src/shell.dart';
import 'package:mapvot/src/theme.dart';
import 'package:mapvot/src/widgets/claim_card.dart';
import 'package:mapvot/src/widgets/parts.dart';

const _requested = {
  'RU': 'Russia',
  'GB': 'United Kingdom',
  'DE': 'Germany',
  'FR': 'France',
  'IT': 'Italy',
  'ES': 'Spain',
  'BR': 'Brazil',
  'AR': 'Argentina',
  'AU': 'Australia',
  'IN': 'India',
  'CA': 'Canada',
};
const _capture = bool.fromEnvironment('UI_REVIEW_CAPTURE');
const _captureKey = ValueKey('ui-review-capture');

Future<void> _snapshot(WidgetTester tester, String name) async {
  if (!_capture) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/ui-review')..createSync(recursive: true);
    File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> _render(WidgetTester tester, AppState app, {required bool dark, double scale = 1, Widget? content}) async {
  tester.view.physicalSize = const Size(360, 740);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AppScope(
      state: app,
      child: MaterialApp(
        theme: buildTheme(dark ? Pal.darkPal : Pal.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: RepaintBoundary(key: _captureKey, child: content ?? const Shell()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    useGoogleFonts = false;
    Sounds.enabled = false;
    if (_capture) {
      final config = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map;
      final sdk = (config['packages'] as List).cast<Map>().firstWhere((p) => p['name'] == 'flutter')['rootUri'] as String;
      final root = Directory.fromUri(Uri.parse(sdk)).parent.parent;
      final font = File('${root.path}/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
      if (font.existsSync()) {
        await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())))).load();
      }
    }
  });

  test('requested countries have full names and usable globe centers', () {
    final app = AppState.test();
    addTearDown(app.dispose);
    for (final entry in _requested.entries) {
      expect(app.countryCodes, contains(entry.key));
      expect(countryName(entry.key), entry.value);
      final center = app.centreOf(entry.key);
      expect(center.$1.abs(), lessThanOrEqualTo(90));
      expect(center.$2.abs(), lessThanOrEqualTo(180));
      expect(center, isNot((12.9, 121.8)), reason: '${entry.key} must have its own map center');
    }
  });

  test('panel body text stays readable over light and dark map regions', () {
    double contrast(Color a, Color b) {
      final first = a.computeLuminance(), second = b.computeLuminance();
      final light = first > second ? first : second, dark = first > second ? second : first;
      return (light + 0.05) / (dark + 0.05);
    }

    for (final palette in [Pal.light, Pal.darkPal]) {
      for (final map in [Colors.black, Colors.white]) {
        final panel = Color.alphaBlend(palette.glass, map);
        expect(contrast(palette.muted, panel), greaterThanOrEqualTo(4.5));
        expect(contrast(palette.fg, panel), greaterThanOrEqualTo(4.5));
      }
    }
  });

  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      final name = 'picker-${dark ? 'dark' : 'light'}-${scale == 1 ? 'normal' : 'large'}';
      testWidgets('$name: all requested countries are readable and selectable', (tester) async {
        final app = AppState.test()..debugSeed([], null);
        addTearDown(app.dispose);
        app.togglePicker();
        await _render(tester, app, dark: dark, scale: scale);
        expect(find.text('Choose a country'), findsOneWidget);
        await _snapshot(tester, name);
        for (final entry in _requested.entries) {
          if (!app.picker) app.togglePicker();
          await tester.pumpAndSettle();
          final grid = find.byKey(const ValueKey('country-picker-list'));
          final scroll = find.descendant(of: grid, matching: find.byType(Scrollable));
          tester.state<ScrollableState>(scroll).position.jumpTo(0);
          await tester.pumpAndSettle();
          final row = find.byKey(ValueKey('country-option-${entry.key}'));
          await tester.scrollUntilVisible(row, 160, scrollable: scroll);
          await tester.pumpAndSettle();
          final label = find.descendant(of: row, matching: find.text(entry.value));
          expect(label, findsOneWidget);
          expect(tester.getSize(row).height, greaterThanOrEqualTo(44));
          if (entry.key == 'GB') await _snapshot(tester, '$name-united-kingdom');
          await tester.tap(row);
          await tester.pumpAndSettle();
          expect(app.cc, entry.key);
          expect(app.picker, isFalse);
          expect(find.text('No issues in ${entry.value} yet today'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        await tester.pump(const Duration(seconds: 3));
      });
    }
  }

  for (final dark in [false, true]) {
    testWidgets('headline-${dark ? 'dark' : 'light'}: empty states, long country labels and large text fit', (tester) async {
      final app = AppState.test();
      addTearDown(app.dispose);
      final story = Story.fromCluster({
        'id': 'ui-review',
        'l1Theme': 'Xi, Kim stress importance of China-N. Korea exchanges as they chat over tea',
        'aiSummary': 'Read the linked sources and add a claim that supports or disputes this headline.',
        'countryCode': 'CN',
        'city': 'Beijing',
      });
      app.debugSeed([story], null);
      app.openStory(story.id);
      app.headlineMetrics[story.id] = HeadlineMetrics(
        feelings: {for (final e in emotions.keys) e: 0},
        claims: SideCount(0, 0),
        parts: [],
        participants: 0,
        unknown: 0,
      );
      final palette = dark ? Pal.darkPal : Pal.light;
      Widget card() => Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: palette.bg),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Glass(
                padding: const EdgeInsets.all(12),
                child: HeadlineCard(s: story, root: app.root!),
              ),
            ),
          ),
        ),
      );
      await _render(tester, app, dark: dark, content: card());
      expect(find.text('No voices yet'), findsOneWidget);
      expect(find.text('No claims yet'), findsOneWidget);
      expect(find.text('No participants yet'), findsOneWidget);
      await _snapshot(tester, 'headline-${dark ? 'dark' : 'light'}-empty');
      app.headlineMetrics[story.id] = HeadlineMetrics(
        feelings: {'Hopeful': 1},
        claims: SideCount(1, 0),
        parts: [('GB', 1.0)],
        participants: 1,
        unknown: 0,
      );
      await _render(tester, app, dark: dark, scale: 2, content: card());
      expect(find.textContaining('United Kingdom 100%', findRichText: true), findsWidgets);
      expect(tester.takeException(), isNull);
      await _snapshot(tester, 'headline-${dark ? 'dark' : 'light'}-large');
    });
  }
}
