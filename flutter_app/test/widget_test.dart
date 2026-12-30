import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:restful_api_lab/main.dart';
import 'package:restful_api_lab/services/api_service.dart';

void main() {
  testWidgets('App loads random lyrics and opens Plain/Synced detail sheet', (
    WidgetTester tester,
  ) async {
    final mockClient = MockClient((request) async {
      final payload = jsonEncode([
        {
          'id': 1,
          'trackName': 'Yellow',
          'artistName': 'Coldplay',
          'albumName': 'Parachutes',
          'duration': 269.0,
          'instrumental': false,
          'plainLyrics': 'Look at the stars',
          'syncedLyrics': '[00:35.00] Look at the stars',
        },
      ]);
      return http.Response.bytes(
        utf8.encode(payload),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final api = ApiService(client: mockClient, useBackgroundIsolate: false);

    await tester.pumpWidget(RestfulApiLabApp(apiService: api));
    await tester.pumpAndSettle();

    expect(find.text('Lirik Lagu API'), findsOneWidget);
    expect(find.text('Yellow'), findsOneWidget);
    expect(find.byIcon(Icons.shuffle), findsOneWidget);
    expect(find.byIcon(Icons.terminal), findsOneWidget);

    await tester.tap(find.text('Yellow'));
    await tester.pumpAndSettle();

    expect(find.text('Look at the stars'), findsOneWidget);
    expect(find.text('Synced (LRC)'), findsOneWidget);

    await tester.tap(find.text('Synced (LRC)'));
    await tester.pumpAndSettle();

    expect(find.text('[00:35.00] Look at the stars'), findsOneWidget);
  });
}
