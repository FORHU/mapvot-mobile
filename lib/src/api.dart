// mapvot-api client. Build-time settings come from --dart-define (see README).

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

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
}
