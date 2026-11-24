// mapvot-api client. Build-time settings come from --dart-define (see README).

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'sample.dart' show Voice;

const apiUrl = String.fromEnvironment('MAPVOT_API_URL', defaultValue: 'https://api-dev.mapvot.com');
const mapboxToken = String.fromEnvironment('MAPBOX_TOKEN');
const globeStyle = String.fromEnvironment('MAPBOX_GLOBE_STYLE', defaultValue: 'mapbox://styles/mapbox/standard-satellite');

class ClustersResult {
  ClustersResult(this.cycle, this.stories);
  final Cycle? cycle;
  final List<Story> stories;
}

class RateResult {
  RateResult.ok(this.ratings) : status = 200;
  RateResult.failed(this.status) : ratings = null;
  final int status;
  final RatingSummary? ratings;
  bool get ok => status >= 200 && status < 300;
}

/// Public voice clips (GET /api/voices). [supported] is false when the API has no voice
/// endpoint yet (404): the app then falls back to sample clips.
class VoicesResult {
  VoicesResult(this.voices) : supported = true;
  VoicesResult.unsupported() : voices = const [], supported = false;
  final List<Voice> voices;
  final bool supported;
}

class PublishResult {
  PublishResult.ok(this.voice) : status = 200;
  PublishResult.failed(this.status) : voice = null;
  final int status;
  final Voice? voice;
}

/// Where everyone can stream a public clip until it expires.
String voiceAudioUrl(String id) => '${apiUrl.replaceAll(RegExp(r'/+$'), '')}/api/voices/${Uri.encodeComponent(id)}/audio';

/// A clip from mapvot-api as the UI's Voice. Real clips have no caption text (yet).
Voice? voiceFromJson(Object? j) {
  if (j is! Map) return null;
  final id = j['id'], story = j['clusterId'], exp = j['expiresAt'];
  if (id is! String || story is! String || exp is! num) return null;
  final ms = j['durationMs'];
  return Voice(
    id: id,
    storyId: story,
    cc: (j['countryCode'] as String?) ?? '',
    emo: (j['emotion'] as String?) ?? 'Worried',
    dur: ms is num ? (ms / 1000).round().clamp(1, 60) : 1,
    exp: DateTime.fromMillisecondsSinceEpoch(exp.round()),
    cap: '',
    picks: [
      for (final k in (j['picks'] as List? ?? const []))
        if (k is String) k,
    ],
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

  /// Saves the reader's two picks. [rater] is this device's random id: rating again
  /// replaces the earlier picks instead of adding another vote.
  Future<RateResult> rate(String storyId, List<String> picks, String rater, {String? lieUrl}) async {
    final res = await _c
        .post(
          _u('/api/clusters/${Uri.encodeComponent(storyId)}/ratings'),
          headers: {'content-type': 'application/json', 'x-mapvot-rater': rater},
          body: jsonEncode({'picks': picks, if (picks.contains('lie') && lieUrl != null) 'lie_source_url': lieUrl}),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) return RateResult.failed(res.statusCode);
    Object? body;
    try {
      body = jsonDecode(res.body);
    } catch (_) {}
    return RateResult.ok(body is Map ? RatingSummary.fromJson(body['ratings']) : null);
  }

  /// Every public clip from the last 30 minutes, newest first.
  Future<VoicesResult> voices() async {
    final res = await _c.get(_u('/api/voices')).timeout(const Duration(seconds: 10));
    if (res.statusCode == 404) return VoicesResult.unsupported();
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final body = jsonDecode(res.body);
    final list = body is Map ? (body['voices'] as List? ?? const []) : const [];
    return VoicesResult([for (final v in list) ?voiceFromJson(v)]);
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
    required List<String> picks,
    required String rater,
  }) async {
    final res = await _c
        .post(
          _u('/api/clusters/${Uri.encodeComponent(storyId)}/voices'),
          headers: {'content-type': 'application/json', 'x-mapvot-rater': rater},
          body: jsonEncode({
            'mime': mime,
            'audio_base64': base64Encode(audio),
            'duration_ms': ms.clamp(500, 20000),
            'emotion': emotion,
            'country_code': country,
            'picks': picks,
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) return PublishResult.failed(res.statusCode);
    Object? body;
    try {
      body = jsonDecode(res.body);
    } catch (_) {}
    final v = body is Map ? voiceFromJson(body['voice']) : null;
    return v == null ? PublishResult.failed(502) : PublishResult.ok(v);
  }
}
