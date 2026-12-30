import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:restful_api_lab/services/api_service.dart';

void main() {
  group('ApiService LRCLIB', () {
    test(
      'searchLyrics sends GET /api/search?q=... and decodes UTF-8',
      () async {
        final mockClient = MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/search');
          expect(request.url.queryParameters['q'], 'アイドル');
          final payload = jsonEncode([
            {
              'id': 10,
              'trackName': 'アイドル',
              'artistName': 'YOASOBI',
              'albumName': 'THE BOOK 3',
              'duration': 213.0,
              'instrumental': false,
              'plainLyrics': '無敵の笑顔で荒らすメディア',
              'syncedLyrics': '[00:01.00] 無敵の笑顔で荒らすメディア',
            },
          ]);
          // Simulasi header tanpa charset=utf-8 seperti server LRCLIB asli.
          return http.Response.bytes(
            utf8.encode(payload),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final api = ApiService(client: mockClient, useBackgroundIsolate: false);
        final results = await api.searchLyrics('アイドル');

        expect(results, hasLength(1));
        expect(results.first.trackName, 'アイドル');
        expect(results.first.plainLyrics, '無敵の笑顔で荒らすメディア');
        expect(api.logs, hasLength(1));
        expect(api.logs.first.statusCode, 200);
      },
    );

    test('searchLyrics throws ApiException on empty query', () async {
      final mockClient = MockClient(
        (_) async => throw StateError('Seharusnya tidak memanggil HTTP'),
      );
      final api = ApiService(client: mockClient, useBackgroundIsolate: false);

      expect(() => api.searchLyrics('   '), throwsA(isA<ApiException>()));
    });

    test('searchLyrics throws ApiException on HTTP 500', () async {
      final mockClient = MockClient(
        (_) async => http.Response('Server Error', 500),
      );
      final api = ApiService(client: mockClient, useBackgroundIsolate: false);

      expect(
        () => api.searchLyrics('coldplay'),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 500),
        ),
      );
    });
  });
}
