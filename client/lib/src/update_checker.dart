import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

class UpdateInfo {
  UpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseUrl,
    required this.notes,
  });

  final String currentVersion;
  final String? latestVersion;
  final String? releaseUrl;
  final String notes;

  bool get updateAvailable =>
      latestVersion != null && compareVersions(latestVersion!, currentVersion) > 0;
}

/// Compare deux versions « 1.2.3 » (le préfixe « v » et le suffixe « +build » sont ignorés).
/// Renvoie un nombre positif si [a] est plus récente que [b].
int compareVersions(String a, String b) {
  List<int> parse(String v) {
    v = v.trim();
    if (v.startsWith('v') || v.startsWith('V')) v = v.substring(1);
    v = v.split('+').first.split('-').first;
    return v.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  }

  final pa = parse(a), pb = parse(b);
  for (var i = 0; i < 3; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x - y;
  }
  return 0;
}

/// Interroge les releases GitHub du dépôt pour trouver la dernière version publiée.
Future<UpdateInfo> checkForUpdates(String currentVersion, {http.Client? client}) async {
  client ??= http.Client();
  final uri = Uri.https('api.github.com', '/repos/$githubOwner/$githubRepo/releases/latest');
  final response = await client.get(uri, headers: {
    'Accept': 'application/vnd.github+json',
  }).timeout(const Duration(seconds: 10));

  if (response.statusCode == 404) {
    // Aucune release publiée pour l'instant.
    return UpdateInfo(
        currentVersion: currentVersion, latestVersion: null, releaseUrl: null, notes: '');
  }
  if (response.statusCode != 200) {
    throw Exception('GitHub a répondu ${response.statusCode}');
  }
  final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  return UpdateInfo(
    currentVersion: currentVersion,
    latestVersion: json['tag_name'] as String?,
    releaseUrl: json['html_url'] as String?,
    notes: (json['body'] as String?) ?? '',
  );
}
