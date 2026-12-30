import 'package:flutter_test/flutter_test.dart';
import 'package:restful_api_lab/models/lyric.dart';

void main() {
  group('Lyric JSON Serialization', () {
    test('fromJson parses valid LRCLIB JSON accurately', () {
      final json = {
        'id': 33756008,
        'trackName': 'Yellow',
        'artistName': 'Coldplay',
        'albumName': 'Parachutes',
        'duration': 269.0,
        'instrumental': false,
        'plainLyrics': 'Look at the stars',
        'syncedLyrics': '[00:35.00] Look at the stars',
      };

      final lyric = Lyric.fromJson(json);

      expect(lyric.id, 33756008);
      expect(lyric.trackName, 'Yellow');
      expect(lyric.artistName, 'Coldplay');
      expect(lyric.formattedDuration, '4:29');
      expect(lyric.hasPlainLyrics, isTrue);
      expect(lyric.hasSyncedLyrics, isTrue);
    });

    test('handles instrumental song with null lyrics', () {
      final lyric = Lyric.fromJson({
        'id': 1,
        'trackName': 'Intro',
        'artistName': 'Band',
        'albumName': 'Album',
        'duration': 0,
        'instrumental': true,
        'plainLyrics': null,
        'syncedLyrics': null,
      });

      expect(lyric.instrumental, isTrue);
      expect(lyric.hasPlainLyrics, isFalse);
      expect(lyric.hasSyncedLyrics, isFalse);
      expect(lyric.formattedDuration, '--:--');
    });

    test('toJson serializes Lyric back to expected map', () {
      const lyric = Lyric(
        id: 7,
        trackName: 'Evaluasi',
        artistName: 'Hindia',
        albumName: 'Menari dengan Bayangan',
        duration: 194,
        instrumental: false,
        plainLyrics: 'Bilur...',
        syncedLyrics: null,
      );

      expect(lyric.toJson()['trackName'], 'Evaluasi');
      expect(lyric.toJson()['artistName'], 'Hindia');
      expect(lyric.toJson()['syncedLyrics'], isNull);
    });
  });
}
