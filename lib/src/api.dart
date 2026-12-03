// mapvot-api client. Build-time settings come from --dart-define (see README).

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'history_data.dart';
import 'links.dart' show LinkVoice, SideCount, emotions, fromApiEmotion, toApiEmotion;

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
      if (link['id'] is! String || link['url'] is! String || link['marks'] is! Map<String, dynamic> || link['adds'] is! num || link['reports'] is! num) {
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
  final ms = j['durationMs'];
  return LinkVoice(
    id: id,
    storyId: story,
    linkId: (j['linkId'] as String?) ?? '',
    cc: (j['countryCode'] as String?) ?? '',
    emo: fromApiEmotion((j['emotion'] as String?) ?? 'Worried'),
    dur: ms is num ? (ms / 1000).round().clamp(1, 60) : 1,
    exp: DateTime.fromMillisecondsSinceEpoch(exp.round()),
    url: voiceAudioUrl(id),
  );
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

  Future<HeadlineMetrics> headlineMetrics(String storyId) async {
    final path = '/api/clusters/${Uri.encodeComponent(storyId)}';
    final responses = await Future.wait([
      _c.get(_u('$path/links')).timeout(const Duration(seconds: 10)),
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
    return [for (final row in body['cycles'] as List) CycleStat.fromJson(row as Map<String, dynamic>)]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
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

  /// Every public clip from the last 30 minutes, newest first.
  Future<VoicesResult> voices() async {
    final res = await _c.get(_u('/api/voices')).timeout(const Duration(seconds: 10));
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
    final res = await _c
        .post(
          _u('/api/clusters/${Uri.encodeComponent(storyId)}/voices'),
          headers: {'content-type': 'application/json', 'x-mapvot-rater': rater},
          body: jsonEncode({
            'mime': mime,
            'audio_base64': base64Encode(audio),
            'duration_ms': ms.clamp(500, 20000),
            'emotion': toApiEmotion(emotion),
            'country_code': country,
            // The API wants exactly two picks or none; links take a single mark.
            if (picks.length == 2) 'picks': picks,
            // Ignored by today's API; lets it keep the link once it supports voices on links.
            'link_id': ?linkId,
            'link_url': ?linkUrl,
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
}
