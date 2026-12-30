/// Model data lagu dan lirik dari API Publik LRCLIB (`https://lrclib.net`).
class Lyric {
  final int id;
  final String trackName;
  final String artistName;
  final String albumName;
  final double duration;
  final bool instrumental;
  final String? plainLyrics;
  final String? syncedLyrics;

  const Lyric({
    required this.id,
    required this.trackName,
    required this.artistName,
    required this.albumName,
    required this.duration,
    required this.instrumental,
    this.plainLyrics,
    this.syncedLyrics,
  });

  /// Format durasi dari detik (mis. 273.0) ke format `4:33`.
  String get formattedDuration {
    final totalSeconds = duration.round();
    if (totalSeconds <= 0) return '--:--';
    final minutes = totalSeconds ~/ 60;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// Apakah lirik biasa tersedia dan tidak kosong.
  bool get hasPlainLyrics =>
      plainLyrics != null && plainLyrics!.trim().isNotEmpty;

  /// Apakah lirik bertimestamp (format LRC) tersedia dan tidak kosong.
  bool get hasSyncedLyrics =>
      syncedLyrics != null && syncedLyrics!.trim().isNotEmpty;

  /// Mengubah Map JSON dari server LRCLIB menjadi objek [Lyric].
  factory Lyric.fromJson(Map<String, dynamic> json) {
    return Lyric(
      id: (json['id'] as num?)?.toInt() ?? 0,
      trackName: (json['trackName'] ?? '').toString(),
      artistName: (json['artistName'] ?? '').toString(),
      albumName: (json['albumName'] ?? '').toString(),
      duration: (json['duration'] as num?)?.toDouble() ?? 0,
      instrumental: json['instrumental'] == true,
      plainLyrics: json['plainLyrics'] as String?,
      syncedLyrics: json['syncedLyrics'] as String?,
    );
  }

  /// Mengubah objek [Lyric] kembali ke Map JSON (dipakai oleh JSON Viewer).
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'trackName': trackName,
      'artistName': artistName,
      'albumName': albumName,
      'duration': duration,
      'instrumental': instrumental,
      'plainLyrics': plainLyrics,
      'syncedLyrics': syncedLyrics,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Lyric &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          trackName == other.trackName &&
          artistName == other.artistName &&
          albumName == other.albumName &&
          duration == other.duration &&
          instrumental == other.instrumental &&
          plainLyrics == other.plainLyrics &&
          syncedLyrics == other.syncedLyrics;

  @override
  int get hashCode => Object.hash(
    id,
    trackName,
    artistName,
    albumName,
    duration,
    instrumental,
    plainLyrics,
    syncedLyrics,
  );
}

/// Catatan aktivitas HTTP untuk ditampilkan pada HTTP Inspector di dalam aplikasi.
class HttpLogEntry {
  final String method;
  final String url;
  final int statusCode;
  final int durationMs;
  final DateTime timestamp;
  final String previewBody;
  final bool isError;

  const HttpLogEntry({
    required this.method,
    required this.url,
    required this.statusCode,
    required this.durationMs,
    required this.timestamp,
    required this.previewBody,
    this.isError = false,
  });
}
