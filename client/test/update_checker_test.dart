import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mwewsic/src/update_checker.dart';

void main() {
  test('compareVersions', () {
    expect(compareVersions('v0.2.0', '0.1.0'), greaterThan(0));
    expect(compareVersions('0.1.0', '0.1.0+5'), 0);
    expect(compareVersions('v1.0', '1.0.1'), lessThan(0));
    expect(compareVersions('0.10.0', '0.9.9'), greaterThan(0));
  });

  test('détecte une nouvelle release GitHub', () async {
    final client = MockClient((req) async {
      expect(req.url.path, '/repos/LoltonicxD/Mwewsic/releases/latest');
      return http.Response.bytes(
          utf8.encode('{"tag_name":"v0.2.0","html_url":"https://github.com/LoltonicxD/Mwewsic/releases/tag/v0.2.0","body":"Nouveautés"}'),
          200);
    });
    final info = await checkForUpdates('0.1.0', client: client);
    expect(info.updateAvailable, isTrue);
    expect(info.latestVersion, 'v0.2.0');
  });

  test('pas de release publiée', () async {
    final client = MockClient((_) async => http.Response('{"message":"Not Found"}', 404));
    final info = await checkForUpdates('0.1.0', client: client);
    expect(info.updateAvailable, isFalse);
  });
}
