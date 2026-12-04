import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mapvot/src/api.dart';
import 'package:mapvot/src/links.dart';
import 'package:mapvot/src/models.dart';

const _rater = '00000000-0000-4000-8000-000000000000';
const _link = '11111111-1111-4111-8111-111111111111';
const _voice = '22222222-2222-4222-8222-222222222222';

void main() {
  group('reader actions go to mapvot-api', () {
    late List<http.Request> sent;
    late Api api;

    setUp(() {
      sent = [];
      api = Api(
        client: MockClient((req) async {
          sent.add(req);
          if (req.url.path.endsWith('/links') && req.method == 'POST') {
            return http.Response(
              jsonEncode({
                'link': {'id': _link},
                'created': true,
              }),
              201,
            );
          }
          return http.Response('{}', 200);
        }),
      );
    });

    test('adding a claim posts it with its side, parent and the reader id', () async {
      final (id, created) = await api.addLink('story', url: 'https://example.com/a', against: true, parentId: _link, country: 'PH', rater: _rater);
      expect((id, created), (_link, true));
      final r = sent.single;
      expect((r.method, r.url.path, r.headers['x-mapvot-rater']), ('POST', '/api/clusters/story/links', _rater));
      expect(jsonDecode(r.body), {'url': 'https://example.com/a', 'stance': 'against', 'parent_id': _link, 'country_code': 'PH'});
    });

    test('a mark uses the API name, a lie carries its source, and none takes it back', () async {
      await api.mark(_link, markKey(Mark.misinfo), rater: _rater);
      await api.mark(_link, 'lie', lieUrl: 'https://factcheck.example/x', rater: _rater);
      await api.mark(_link, null, rater: _rater);
      expect(
        [for (final r in sent) '${r.method} ${r.url.path}'],
        ['POST /api/links/$_link/marks', 'POST /api/links/$_link/marks', 'DELETE /api/links/$_link/marks'],
      );
      expect(jsonDecode(sent[0].body), {'mark': 'mis'});
      expect(jsonDecode(sent[1].body), {'mark': 'lie', 'lie_source_url': 'https://factcheck.example/x'});
    });

    test('reports on claims and voices, and taking them back', () async {
      await api.reportLink(_link, true, country: 'PH', rater: _rater);
      await api.reportLink(_link, false, rater: _rater);
      await api.reportVoice(_voice, true, rater: _rater);
      expect(
        [for (final r in sent) '${r.method} ${r.url.path}'],
        ['POST /api/links/$_link/reports', 'DELETE /api/links/$_link/reports', 'POST /api/voices/$_voice/reports'],
      );
    });

    test('a refused write says why', () async {
      final refusing = Api(client: MockClient((_) async => http.Response('{"error":"too_deep"}', 422)));
      expect(
        refusing.addLink('story', url: 'https://example.com/a', against: false, rater: _rater),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 422).having((e) => e.code, 'code', 'too_deep')),
      );
    });

    test('a voice on a saved claim goes to that claim', () async {
      await api.publishVoice('story', [1, 2, 3], mime: 'audio/mp4', ms: 3000, emotion: 'Angry', country: 'PH', rater: _rater, linkId: _link);
      await api.publishVoice('story', [1, 2, 3], mime: 'audio/mp4', ms: 3000, emotion: 'Angry', country: 'PH', rater: _rater, linkId: 'a:1');
      expect([for (final r in sent) r.url.path], ['/api/links/$_link/voices', '/api/clusters/story/voices']);
    });
  });

  test("the reader's saved mark, add and report come from the API, counted once", () {
    final story = Story.fromCluster({'id': 'story', 'l1Theme': 'Test headline', 'countryCode': 'US', 'city': 'Test city'});
    final root = buildTree(
      story,
      LinkStore()..votes[_link] = Mark.trust,
      links: [
        {
          'id': _link,
          'parentId': null,
          'url': 'https://example.com/a',
          'stance': 'support',
          'marks': {'bias': 3, 'trust': 1},
          'adds': 2,
          'reports': 4,
          'feelings': <String, dynamic>{},
          'mine': {'added': true, 'mark': 'bias', 'reported': true},
        },
      ],
    );
    final n = root.find(_link)!;
    expect(n.my, Mark.bias, reason: 'the phone store no longer overrides saved claims');
    expect((n.votes(Mark.bias), n.votes(Mark.trust), n.total), (3, 1, 4));
    expect((n.myRep, n.reports), (true, 4));
    expect(n.mine, isTrue);
  });

  test('a saved voice keeps its status and whether this reader reported it', () {
    final v = clipFromJson({
      'id': _voice,
      'clusterId': 'story',
      'linkId': _link,
      'expiresAt': 0,
      'status': 'mis',
      'reports': 3,
      'mine': {'own': false, 'reported': true},
    })!;
    expect((v.st, v.myRep, v.reports), (Mark.misinfo, true, 3));
  });
}
