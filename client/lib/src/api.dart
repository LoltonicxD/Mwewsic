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

  String streamUrl(Track track) => '$baseUrl/api/tracks/${track.id}/stream';
}
