// mapvot-api client. Build-time settings come from --dart-define (see README).

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'history_data.dart';
import 'links.dart' show LinkVoice, SideCount, emotions, fromApiEmotion, markFromKey, toApiEmotion;

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);

/// Whether [id] names a row saved by mapvot-api (claims and voices made on the phone have other ids
/// until the API answers).
bool isServerId(String id) => _uuid.hasMatch(id);

/// A write mapvot-api refused: its HTTP [status] and `error` code.
class ApiError implements Exception {
  ApiError(this.status, [this.code]);
  final int status;
  final String? code;

  @override
  String toString() => 'HTTP $status${code == null ? '' : ' $code'}';
}

const apiUrl = String.fromEnvironment('MAPVOT_API_URL', defaultValue: 'https://api-dev.mapvot.com');
const mapboxToken = String.fromEnvironment('MAPBOX_TOKEN');
const globeStyle = String.fromEnvironment('MAPBOX_GLOBE_STYLE', defaultValue: 'mapbox://styles/mapbox/standard-satellite');

class ClustersResult {
  ClustersResult(this.cycle, this.stories);
  final Cycle? cycle;
  final List<Story> stories;
}

/// Recorded activity on this headline's claims, without generated sample data.
class HeadlineMetrics {
  HeadlineMetrics({required this.feelings, required this.claims, required this.parts, required this.participants, required this.unknown, this.links});

  final Map<String, int> feelings;
  final SideCount claims;
  final List<(String, double)> parts;
  final int participants, unknown;
  final List<Map<String, dynamic>>? links;

  factory HeadlineMetrics.fromJson(Map<String, dynamic> linksBody, Map<String, dynamic> participantsBody) {
    final feelings = {for (final e in emotions.keys) e: 0};
    var support = 0, against = 0;
    for (final link in linksBody['links'] as List) {
      if (link['id'] is! String ||
          link['url'] is! String ||
          link['marks'] is! Map<String, dynamic> ||
          link['adds'] is! num ||
          link['reports'] is! num) {
        throw const FormatException('Incomplete claim activity');
      }
      switch (link['stance']) {
        case 'support':
          support++;
        case 'against':
          against++;
        default:
          throw const FormatException('Unknown claim side');
      }
      for (final entry in (link['feelings'] as Map<String, dynamic>).entries) {
        if (!emotions.containsKey(entry.key) && entry.key != 'Worried' && entry.key != 'Relieved') continue;
        final e = fromApiEmotion(entry.key);
        feelings[e] = feelings[e]! + (entry.value as num).toInt();
      }
    }
    final parts = [
      for (final country in participantsBody['countries'] as List)
        if ((country['share'] as num) > 0) (country['countryCode'] as String, (country['share'] as num).toDouble()),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return HeadlineMetrics(
      feelings: feelings,
      claims: SideCount(support, against),
      parts: parts,
      participants: (participantsBody['total'] as num).toInt(),
      unknown: (participantsBody['unknown'] as num).toInt(),
      links: (linksBody['links'] as List).cast<Map<String, dynamic>>(),
    );
  }
}

/// Public voice clips (GET /api/voices). [supported] is false when the API has no voice
/// endpoint yet (404).
class VoicesResult {
  VoicesResult(this.voices) : supported = true;
  VoicesResult.unsupported() : voices = const [], supported = false;
  final List<LinkVoice> voices;
  final bool supported;
}

class PublishResult {
  PublishResult.ok(this.voice) : status = 200;
  PublishResult.failed(this.status) : voice = null;
  final int status;
  final LinkVoice? voice;
}

/// Where everyone can stream a public clip until it expires.
String voiceAudioUrl(String id) => '${apiUrl.replaceAll(RegExp(r'/+$'), '')}/api/voices/${Uri.encodeComponent(id)}/audio';

/// A clip from mapvot-api. [LinkVoice.linkId] is empty until the API stores which link a voice is on.
LinkVoice? clipFromJson(Object? j) {
  if (j is! Map) return null;
  final id = j['id'], story = j['clusterId'], exp = j['expiresAt'];
  if (id is! String || story is! String || exp is! num) return null;
  final ms = j['durationMs'], reports = j['reports'], me = j['mine'];
  final reported = me is Map && me['reported'] == true;
  return LinkVoice(
    id: id,
    storyId: story,
    linkId: (j['linkId'] as String?) ?? '',
    cc: (j['countryCode'] as String?) ?? '',
    emo: fromApiEmotion((j['emotion'] as String?) ?? 'Worried'),
    st: markFromKey(j['status']),
    dur: ms is num ? (ms / 1000).round().clamp(1, 60) : 1,
    exp: DateTime.fromMillisecondsSinceEpoch(exp.round()),
    url: voiceAudioUrl(id),
    // The saved count includes this reader's own report, which [LinkVoice.myRep] adds back.
    repBase: reports is num ? (reported && reports >= 1 ? reports.toInt() - 1 : reports.toInt()) : 0,
  )..myRep = reported;
}

class Api {
  Api({http.Client? client}) : _c = client ?? http.Client();
  final http.Client _c;

  Uri _u(String path, [Map<String, String>? q]) => Uri.parse('${apiUrl.replaceAll(RegExp(r'/+$'), '')}$path').replace(queryParameters: q);

  Future<ClustersResult> clusters() async {
    final res = await _c.get(_u('/api/clusters', {'limit': '200'})).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (body['clusters'] as List? ?? const []).whereType<Map<String, dynamic>>();
    final stories = <Story>[];
    for (final c in list) {
      try {
        stories.add(Story.fromCluster(c));
      } catch (_) {
        // skip a malformed cluster rather than blanking the globe
      }
    }
    return ClustersResult(Cycle.fromJson(body['cycle']), stories);
  }

  /// Claims, marks and reports on a headline. With [rater], each claim also says what this reader
  /// added, marked or reported (`mine`).
  Future<HeadlineMetrics> headlineMetrics(String storyId, {String? rater}) async {
    final path = '/api/clusters/${Uri.encodeComponent(storyId)}';
    final responses = await Future.wait([
      _c.get(_u('$path/links'), headers: {'x-mapvot-rater': ?rater}).timeout(const Duration(seconds: 10)),
      _c.get(_u('$path/participants')).timeout(const Duration(seconds: 10)),
    ]);
    for (final response in responses) {
      if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['clusterId'] != storyId) throw const FormatException('Wrong headline activity');
    }
    return HeadlineMetrics.fromJson(jsonDecode(responses[0].body) as Map<String, dynamic>, jsonDecode(responses[1].body) as Map<String, dynamic>);
  }

  Future<List<CycleStat>> history(String storyId) async {
    final response = await _c.get(_u('/api/clusters/${Uri.encodeComponent(storyId)}/cycles', {'days': '7'})).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (body['clusterId'] != storyId) throw const FormatException('Wrong headline history');
    return [for (final row in body['cycles'] as List) CycleStat.fromJson(row as Map<String, dynamic>)]
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  Future<List<Map<String, dynamic>>> trending(String storyId) async {
    final response = await _c.get(_u('/api/clusters/${Uri.encodeComponent(storyId)}/trending', {'limit': '5'})).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (body['clusterId'] != storyId) throw const FormatException('Wrong headline activity');
    return (body['links'] as List).cast<Map<String, dynamic>>();
  }

  Future<List<MonthRow>> month(String country) async {
    final response = await _c.get(_u('/api/countries/${Uri.encodeComponent(country)}/month', {'days': '30'})).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (body['countryCode'] != country) throw const FormatException('Wrong country history');
    return [for (final row in body['issues'] as List) MonthRow.fromJson(row as Map<String, dynamic>)];
  }

  /// Every public clip from the last 30 minutes, newest first. With [rater], each says whether
  /// this reader reported it.
  Future<VoicesResult> voices({String? rater}) async {
    final res = await _c.get(_u('/api/voices'), headers: {'x-mapvot-rater': ?rater}).timeout(const Duration(seconds: 10));
    if (res.statusCode == 404) return VoicesResult.unsupported();
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final body = jsonDecode(res.body);
    final list = body is Map ? (body['voices'] as List? ?? const []) : const [];
    return VoicesResult([for (final v in list) ?clipFromJson(v)]);
  }

  /// Publishes a recorded clip so anyone can hear it for 30 minutes. [mime] is the
  /// container (audio/mp4 for AAC in .m4a); the API checks the bytes match it.
  Future<PublishResult> publishVoice(
    String storyId,
    List<int> audio, {
    required String mime,
    required int ms,
    required String emotion,
    required String country,
    List<String> picks = const [],
    required String rater,
    String? status,
    String? linkId,
    String? linkUrl,
  }) async {
    // A voice on a saved claim goes to that claim; anything else to the whole headline.
    final onLink = linkId != null && isServerId(linkId);
    final res = await _c
        .post(
          _u(onLink ? '/api/links/${Uri.encodeComponent(linkId)}/voices' : '/api/clusters/${Uri.encodeComponent(storyId)}/voices'),
          headers: {'content-type': 'application/json', 'x-mapvot-rater': rater},
          body: jsonEncode({
            'mime': mime,
            'audio_base64': base64Encode(audio),
            'duration_ms': ms.clamp(500, 20000),
            'emotion': toApiEmotion(emotion),
            'country_code': country,
            // The API wants exactly two picks or none; links take a single mark.
            if (picks.length == 2) 'picks': picks,
            if (!onLink) 'link_url': ?linkUrl,
            'status': ?status,
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) return PublishResult.failed(res.statusCode);
    Object? body;
    try {
      body = jsonDecode(res.body);
    } catch (_) {}
    final v = body is Map ? clipFromJson(body['voice']) : null;
    return v == null ? PublishResult.failed(502) : PublishResult.ok(v);
  }

  /* ---- what the reader does, saved for everyone ---- */

  Future<Map<String, dynamic>> _send(String method, String path, String rater, [Map<String, Object?>? body]) async {
    final req = http.Request(method, _u(path))..headers.addAll({'content-type': 'application/json', 'x-mapvot-rater': rater});
    if (body != null) req.body = jsonEncode(body);
    final res = await http.Response.fromStream(await _c.send(req).timeout(const Duration(seconds: 15)));
    Object? j;
    try {
      j = jsonDecode(res.body);
    } catch (_) {}
    if (res.statusCode < 200 || res.statusCode >= 300) throw ApiError(res.statusCode, j is Map ? j['error'] as String? : null);
    return j is Map<String, dynamic> ? j : const {};
  }

  /// Adds a claim for or against the headline ([parentId] null) or one of its claims. The same
  /// source again counts as +1 on the claim already there. Returns that claim's id and whether
  /// it is new.
  Future<(String, bool)> addLink(
    String storyId, {
    required String url,
    required bool against,
    String? parentId,
    String? country,
    required String rater,
  }) async {
    final j = await _send('POST', '/api/clusters/${Uri.encodeComponent(storyId)}/links', rater, {
      'url': url,
      'stance': against ? 'against' : 'support',
      'parent_id': ?parentId,
      'country_code': ?country,
    });
    final link = j['link'];
    if (link is! Map || link['id'] is! String) throw ApiError(502);
    return (link['id'] as String, j['created'] == true);
  }

  /// The reader's one mark on a claim ([mark] as the API names it), or null to take it back.
  /// A lie mark needs [lieUrl].
  Future<void> mark(String linkId, String? mark, {String? lieUrl, String? country, required String rater}) => mark == null
      ? _send('DELETE', '/api/links/${Uri.encodeComponent(linkId)}/marks', rater)
      : _send('POST', '/api/links/${Uri.encodeComponent(linkId)}/marks', rater, {'mark': mark, 'lie_source_url': ?lieUrl, 'country_code': ?country});

  /// Reports a claim, or takes the report back.
  Future<void> reportLink(String linkId, bool on, {String? country, required String rater}) =>
      _send(on ? 'POST' : 'DELETE', '/api/links/${Uri.encodeComponent(linkId)}/reports', rater, on ? {'country_code': ?country} : null);

  /// Reports a voice, or takes the report back.
  Future<void> reportVoice(String voiceId, bool on, {String? country, required String rater}) =>
      _send(on ? 'POST' : 'DELETE', '/api/voices/${Uri.encodeComponent(voiceId)}/reports', rater, on ? {'country_code': ?country} : null);
}
