import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mapvot/src/api.dart';
import 'package:mapvot/src/app_state.dart';
import 'package:mapvot/src/history.dart';
import 'package:mapvot/src/links.dart';
import 'package:mapvot/src/models.dart';
import 'package:mapvot/src/screens/history_page.dart';
import 'package:mapvot/src/sfx.dart';
import 'package:mapvot/src/theme.dart';

final _story = Story.fromCluster({'id': 'story', 'countryCode': 'PH', 'l1Theme': 'A real headline'});

Map<String, dynamic> _cycle(String cluster, String start) => {
  'clusterId': cluster,
  'startsAt': start,
  'marks': {'trust': 4, 'acc': 2},
  'claims': {'against': 1, 'support': 2},
  'feelings': {'Sad': 3, 'Happy': 1},
  'byCountry': {
    'marks': {
      'JP': {'trust': 4},
      'PH': {'acc': 2},
    },
    'claims': {
      'JP': {'against': 1, 'support': 2},
    },
    'feelings': {
      'PH': {'Sad': 3, 'Happy': 1},
    },
  },
};

Map<String, dynamic> _link(String id, {String? parent}) => {
  'id': id,
  'parentId': parent,
  'url': 'https://example.com/$id',
  'title': 'Linked source $id',
  'stance': 'against',
  'marks': {'trust': 4, 'acc': 2},
  'feelings': {'Sad': 3, 'Happy': 1},
  'adds': 2,
  'reports': 1,
};

void main() {
  setUpAll(() {
    useGoogleFonts = false;
    Sounds.enabled = false;
  });

  test('saved claims keep exact counts and parents with no generated engagement', () {
    final app = AppState.test();
    addTearDown(app.dispose);
    final root = buildTree(
      _story,
      LinkStore(),
      links: [
        _link('child', parent: 'parent'),
        _link('parent'),
      ],
    );
    final parent = root.find('parent')!;
    expect(root.kids, [parent]);
    expect(parent.kids.single.id, 'child');
    expect(parent.total, 6);
    expect(parent.by, 2);
    expect(parent.reports, 1);
    expect(parent.from, isEmpty);
    expect(app.emoOf(parent), containsPair('Sad', 3));
    expect(trendList(root), isEmpty);
    expect(buildTree(_story, LinkStore(), links: []).kids, isEmpty);
  });

  test('history includes only returned cycles and exact country totals', () async {
    final api = Api(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'clusterId': 'story',
            'cycles': [_cycle('story', '2026-12-03T00:00:00Z'), _cycle('earlier', '2026-12-01T00:00:00Z')],
          }),
          200,
        ),
      ),
    );
    final history = await api.history('story');
    expect(history, hasLength(2));
    expect(history.first.clusterId, 'earlier');
    final app = AppState.test()..debugSeed([_story], null);
    addTearDown(app.dispose);
    app.openStory('story');
    app.histories['story'] = history;
    final countries = countryAgg(app, _story, app.root!, 1, HLayer.votes);
    expect(countries, {
      'JP': {Mark.trust: 4.0, Mark.accurate: 0.0, Mark.rec: 0.0, Mark.misinfo: 0.0, Mark.bias: 0.0, Mark.lie: 0.0, Mark.unrel: 0.0},
      'PH': {Mark.trust: 0.0, Mark.accurate: 2.0, Mark.rec: 0.0, Mark.misinfo: 0.0, Mark.bias: 0.0, Mark.lie: 0.0, Mark.unrel: 0.0},
    });
    expect(app.cycleOf(app.root!, 2), isNull);
    expect(history.last.claimTotal, 3);
  });

  test('empty API history and month stay empty without invented earlier waves', () async {
    final app = AppState.test(
      api: Api(
        client: MockClient(
          (request) async => http.Response(
            jsonEncode(request.url.path.endsWith('/cycles') ? {'clusterId': 'story', 'cycles': []} : {'countryCode': 'PH', 'issues': []}),
            200,
          ),
        ),
      ),
    )..debugSeed([_story], null);
    addTearDown(app.dispose);
    app.openStory('story');
    await app.loadHistory('story', 'PH');
    expect(app.historyCount, 0);
    expect(monthOf(app, 'PH'), isEmpty);
    expect(app.historyErrors, isEmpty);
  });

  test('country month uses returned dates and participation counts', () async {
    final api = Api(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'countryCode': 'PH',
            'issues': [
              {
                'clusterId': 'story',
                'title': 'Saved issue',
                'firstAt': '2026-11-29T00:00:00Z',
                'lastAt': '2026-12-03T00:00:00Z',
                'days': 2,
                'joined': 7,
                'live': true,
                'marks': {'trust': 4},
              },
            ],
          }),
          200,
        ),
      ),
    );
    final month = await api.month('PH');
    expect(month, hasLength(1));
    expect(month.single.firstAt.month, 11);
    expect(month.single.days, 2);
    expect(month.single.joined, 7);
    expect(month.single.votes[Mark.trust], 4);
  });

  test('trending uses only saved hourly activity and failed refresh removes ranks', () async {
    var failed = false;
    final app = AppState.test(
      api: Api(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'clusterId': 'story',
              'links': [
                {
                  'link': {'id': 'claim'},
                  'hour': {'votes': 2, 'voices': 1, 'links': 0},
                  'rising': true,
                },
              ],
            }),
            failed ? 500 : 200,
          ),
        ),
      ),
    )..debugSeed([_story], null);
    addTearDown(app.dispose);
    app.headlineMetrics['story'] = HeadlineMetrics(
      feelings: {},
      claims: SideCount(0, 1),
      parts: [],
      participants: 0,
      unknown: 0,
      links: [_link('claim')],
    );
    await app.loadTrending('story');
    expect(trendList(app.tree('story')!).single.hot, 5);
    failed = true;
    await app.loadTrending('story');
    expect(trendList(app.tree('story')!), isEmpty);
    expect(app.trendingErrors, contains('story'));
  });

  testWidgets('history failure displays unavailable and retry, without zero or sample charts', (tester) async {
    final app = AppState.test(api: Api(client: MockClient((_) async => http.Response('{}', 404))))..debugSeed([_story], null);
    addTearDown(app.dispose);
    app.openStory('story');
    await app.loadHistory('story', 'PH');
    await tester.pumpWidget(
      AppScope(
        state: app,
        child: MaterialApp(
          theme: buildTheme(Pal.light),
          home: Scaffold(body: HistorySheet(s: _story)),
        ),
      ),
    );
    expect(find.text('History unavailable. Try again.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('This cycle'), findsNothing);
  });

  test('clips without audio cannot simulate playback', () async {
    final app = AppState.test();
    addTearDown(app.dispose);
    await app.play(
      LinkVoice(
        id: 'silent',
        storyId: 'story',
        linkId: 'claim',
        cc: 'PH',
        emo: 'Happy',
        dur: 10,
        exp: DateTime.now().add(const Duration(minutes: 30)),
      ),
    );
    expect(app.playing, isNull);
  });
}
