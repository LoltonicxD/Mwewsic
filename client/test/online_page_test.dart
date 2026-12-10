import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mwewsic/src/api.dart';
import 'package:mwewsic/src/online_page.dart';

void main() {
  testWidgets('chercher puis lancer un téléchargement sur le Pi', (tester) async {
    final jobs = <Map<String, dynamic>>[];
    String? postedId;
    final client = MockClient((req) async {
      http.Response json(Object body, [int code = 200]) =>
          http.Response.bytes(utf8.encode(jsonEncode(body)), code);
      switch ((req.method, req.url.path)) {
        case ('GET', '/api/online/search'):
          expect(req.url.queryParameters['q'], 'daft punk');
          return json([
            {'id': 'abcdefghijk', 'title': 'One More Time', 'channel': 'Daft Punk', 'duration': 320}
          ]);
        case ('POST', '/api/downloads'):
          postedId = (jsonDecode(req.body) as Map)['video_id'] as String;
          final job = {
            'id': 'j1', 'video_id': postedId, 'title': 'One More Time',
            'status': 'termine', 'progress': 1.0, 'error': null,
          };
          jobs.add(job);
          return json(job, 202);
        case ('GET', '/api/downloads'):
          return json(jobs);
      }
      return http.Response('not found', 404);
    });

    await tester.pumpWidget(MaterialApp(
        home: OnlinePage(api: MwewsicApi('http://pi:8080', client: client))));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'daft punk');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('One More Time'), findsOneWidget);
    expect(find.text('Daft Punk · 5:20'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.download));
    await tester.pumpAndSettle();
    expect(postedId, 'abcdefghijk');
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  });

  test('libellés de statut', () {
    final job = DownloadJob(
        id: 'a', videoId: 'b', title: 't', status: 'telechargement', progress: 0.42);
    expect(job.statusLabel, 'Téléchargement 42 %');
    expect(job.isActive, isTrue);
  });
}
