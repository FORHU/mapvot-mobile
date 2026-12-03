import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mapvot/src/api.dart';
import 'package:mapvot/src/app_state.dart';
import 'package:mapvot/src/links.dart';
import 'package:mapvot/src/models.dart';
import 'package:mapvot/src/theme.dart';
import 'package:mapvot/src/widgets/claim_card.dart';

Map<String, dynamic> _links(String id, {bool empty = false}) => {
  'clusterId': id,
  'links': empty
      ? []
      : [
          {
            'id': 'claim',
            'url': 'https://example.com/claim',
            'marks': <String, dynamic>{},
            'adds': 1,
            'reports': 0,
            'stance': 'against',
            'feelings': {'Angry': 2, 'Sad': 1},
          },
          {
            'id': 'claim',
            'url': 'https://example.com/claim',
            'marks': <String, dynamic>{},
            'adds': 1,
            'reports': 0,
            'stance': 'support',
            'feelings': {'Happy': 3},
          },
          {
            'id': 'claim',
            'url': 'https://example.com/claim',
            'marks': <String, dynamic>{},
            'adds': 1,
            'reports': 0,
            'stance': 'support',
            'feelings': {'Angry': 1},
          },
        ],
};

Map<String, dynamic> _participants(String id, {bool empty = false}) => {
  'clusterId': id,
  'total': empty ? 0 : 5,
  'unknown': empty ? 0 : 1,
  'countries': empty
      ? []
      : [
          {'countryCode': 'PH', 'count': 1, 'share': 0.25},
          {'countryCode': 'JP', 'count': 3, 'share': 0.75},
        ],
};

Api _api({bool empty = false}) => Api(
  client: MockClient((request) async {
    final id = request.url.pathSegments[2];
    return http.Response(jsonEncode(request.url.path.endsWith('/links') ? _links(id, empty: empty) : _participants(id, empty: empty)), 200);
  }),
);

Future<void> _card(WidgetTester tester, AppState app, String id) async {
  final story = Story.fromCluster({'id': id, 'l1Theme': 'Test headline', 'countryCode': 'US', 'city': 'Test city'});
  await tester.pumpWidget(
    AppScope(
      state: app,
      child: MaterialApp(
        theme: buildTheme(Pal.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: HeadlineCard(s: story, root: buildTree(story, LinkStore())),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() => useGoogleFonts = false);

  test('aggregates saved claims and cumulative feelings, using actual country shares', () async {
    final metrics = await _api().headlineMetrics('story');
    expect(metrics.claims.support, 2);
    expect(metrics.claims.against, 1);
    expect(metrics.feelings['Angry'], 3);
    expect(metrics.feelings['Sad'], 1);
    expect(metrics.feelings['Happy'], 3);
    expect(metrics.feelings['Overwhelmed'], 0);
    expect(metrics.parts, [('JP', 0.75), ('PH', 0.25)]);
    expect(metrics.participants, 5);
    expect(metrics.unknown, 1);
  });

  test('unavailable or malformed endpoints never become zero activity', () async {
    for (final status in [404, 500]) {
      final api = Api(client: MockClient((_) async => http.Response('{}', status)));
      await expectLater(api.headlineMetrics('story'), throwsException);
    }
    final api = Api(client: MockClient((_) async => http.Response('{"clusterId":"story"}', 200)));
    await expectLater(api.headlineMetrics('story'), throwsA(isA<TypeError>()));
  });

  testWidgets('empty headline shows no voices or participants and no sample data', (tester) async {
    final app = AppState.test(api: _api(empty: true));
    addTearDown(app.dispose);
    await app.loadHeadlineMetrics('story');
    await _card(tester, app, 'story');
    expect(find.text('No voices yet'), findsOneWidget);
    expect(find.text('No participants yet'), findsOneWidget);
    expect(find.textContaining('Angry'), findsNothing);
    expect(find.text('SAMPLE'), findsNothing);
    expect(find.text('No claims yet'), findsOneWidget);
  });

  testWidgets('saved activity displays without the sample badge', (tester) async {
    final app = AppState.test(api: _api());
    addTearDown(app.dispose);
    await app.loadHeadlineMetrics('story');
    await _card(tester, app, 'story');
    expect(find.textContaining('Japan 75%', findRichText: true), findsOneWidget);
    expect(find.textContaining('Philippines 25%', findRichText: true), findsOneWidget);
    expect(find.text('Country not shared: 1'), findsOneWidget);
    expect(find.textContaining('7 voices', findRichText: true), findsOneWidget);
    expect(find.text('SAMPLE'), findsNothing);
  });

  testWidgets('failure offers retry and never shows another headline activity', (tester) async {
    var failed = true;
    final app = AppState.test(
      api: Api(
        client: MockClient((request) async {
          if (failed) return http.Response('{}', 500);
          return http.Response(jsonEncode(request.url.path.endsWith('/links') ? _links('story') : _participants('story')), 200);
        }),
      ),
    );
    addTearDown(app.dispose);
    await app.loadHeadlineMetrics('story');
    await _card(tester, app, 'story');
    expect(find.text('Activity unavailable. Try again.'), findsOneWidget);
    expect(find.text('No voices yet'), findsNothing);
    failed = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Japan 75%', findRichText: true), findsOneWidget);
    await _card(tester, app, 'other-story');
    expect(find.text('Loading activity…'), findsOneWidget);
    expect(find.textContaining('Japan 75%', findRichText: true), findsNothing);
  });

  test('in-flight headline requests can finish after state disposal', () async {
    final response = Completer<http.Response>();
    final app = AppState.test(api: Api(client: MockClient((_) => response.future)));
    final pending = app.loadHeadlineMetrics('story');
    app.dispose();
    response.complete(http.Response('{}', 500));
    await pending;
  });
}
