import 'dart:convert';

import 'package:http/http.dart' as http;

class Track {
  Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    this.duration,
  });

  factory Track.fromJson(Map<String, dynamic> json) => Track(
        id: json['id'] as String,
        title: json['title'] as String,
        artist: json['artist'] as String,
        album: json['album'] as String,
        duration: (json['duration'] as num?)?.toDouble(),
      );

  final String id;
  final String title;
  final String artist;
  final String album;
  final double? duration;
}

/// Résultat de recherche en ligne (une vidéo dont on peut récupérer l'audio).
class OnlineResult {
  OnlineResult({
    required this.id,
    required this.title,
    required this.channel,
    this.duration,
    this.thumbnail,
  });

  factory OnlineResult.fromJson(Map<String, dynamic> json) => OnlineResult(
        id: json['id'] as String,
        title: json['title'] as String,
        channel: (json['channel'] as String?) ?? '',
        duration: (json['duration'] as num?)?.toDouble(),
        thumbnail: json['thumbnail'] as String?,
      );

  final String id;
  final String title;
  final String channel;
  final double? duration;
  final String? thumbnail;
}

/// Téléchargement en cours ou terminé sur le Pi.
class DownloadJob {
  DownloadJob({
    required this.id,
    required this.videoId,
    required this.title,
    required this.status,
    required this.progress,
    this.error,
  });

  factory DownloadJob.fromJson(Map<String, dynamic> json) => DownloadJob(
        id: json['id'] as String,
        videoId: json['video_id'] as String,
        title: json['title'] as String,
        status: json['status'] as String,
        progress: (json['progress'] as num).toDouble(),
        error: json['error'] as String?,
      );

  final String id;
  final String videoId;
  final String title;
  final String status; // en_attente, telechargement, conversion, termine, erreur
  final double progress;
  final String? error;

  bool get isActive => status != 'termine' && status != 'erreur';

  String get statusLabel => switch (status) {
        'en_attente' => 'En attente',
        'telechargement' => 'Téléchargement ${(progress * 100).round()} %',
        'conversion' => 'Conversion en MP3',
        'termine' => 'Ajouté à la bibliothèque',
        _ => 'Erreur : ${error ?? 'inconnue'}',
      };
}

/// Client de l'API du serveur Mwewsic (le Raspberry Pi).
class MwewsicApi {
  MwewsicApi(String baseUrl, {http.Client? client})
      : baseUrl = baseUrl.endsWith('/')
            ? baseUrl.substring(0, baseUrl.length - 1)
            : baseUrl,
        _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  Future<List<Track>> tracks({String query = ''}) async {
    final uri = Uri.parse('$baseUrl/api/tracks')
        .replace(queryParameters: query.isEmpty ? null : {'q': query});
    final response = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw Exception('Le serveur a répondu ${response.statusCode}');
    }
    final list = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
    return list.map((e) => Track.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<OnlineResult>> searchOnline(String query) async {
    final uri = Uri.parse('$baseUrl/api/online/search').replace(queryParameters: {'q': query});
    final response = await _client.get(uri).timeout(const Duration(seconds: 30));
    _check(response);
    return (_decode(response) as List<dynamic>)
        .map((e) => OnlineResult.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<DownloadJob> download(OnlineResult result) async {
    final response = await _client
        .post(Uri.parse('$baseUrl/api/downloads'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'video_id': result.id, 'title': result.title}))
        .timeout(const Duration(seconds: 10));
    _check(response);
    return DownloadJob.fromJson(_decode(response) as Map<String, dynamic>);
  }

  Future<List<DownloadJob>> downloads() async {
    final response =
        await _client.get(Uri.parse('$baseUrl/api/downloads')).timeout(const Duration(seconds: 10));
    _check(response);
    return (_decode(response) as List<dynamic>)
        .map((e) => DownloadJob.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static dynamic _decode(http.Response r) => jsonDecode(utf8.decode(r.bodyBytes));

  static void _check(http.Response r) {
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    String detail = '${r.statusCode}';
    try {
      final body = _decode(r);
      if (body is Map && body['detail'] is String) detail = body['detail'] as String;
    } catch (_) {}
    throw Exception(detail);
  }

  String streamUrl(Track track) => '$baseUrl/api/tracks/${track.id}/stream';
}
