# Panduan Lengkap: Mengubah Project Flutter ke API Publik Lirik Lagu (LRCLIB)

Panduan ini ditulis khusus agar sesuai dengan struktur repo [`restful-api-flutter-lab`](../README.md) saat ini (`flutter_app/`, `package:http`, `package:material_ui`, `compute()`, `HttpLogEntry`, dan unit test `MockClient`).

> **Ringkasan keputusan desain:**
> - **API Publik:** `https://lrclib.net` (gratis, tanpa API key, HTTPS, CORS aktif).
> - **Folder `mock-api/`:** dibiarkan saja (tidak mengganggu project Flutter).
> - **Tampilan awal:** menampilkan daftar lagu **random** secara otomatis saat aplikasi dibuka.
> - **Detail lirik:** mendukung toggle **Plain Lyrics** dan **Synced Lyrics (LRC)** + tetap ada **JSON Raw Viewer** & **HTTP Activity Inspector**.
> - **Nama file baru:** `lyric.dart`, `lyric_list_screen.dart`, dan `lyric_model_test.dart`.

---

## Peta Perubahan File

```text
flutter_app/
├── android/app/src/main/AndroidManifest.xml   [UBAH - opsional hapus usesCleartextTraffic & ganti label]
├── lib/
│   ├── main.dart                              [UBAH - arahkan home ke LyricListScreen]
│   ├── models/
│   │   ├── post.dart                          [HAPUS setelah lyric.dart selesai]
│   │   └── lyric.dart                         [BARU - model Lyric + HttpLogEntry]
│   ├── services/
│   │   └── api_service.dart                   [UBAH - GET /api/search?q=... ke lrclib.net]
│   └── screens/
│       ├── post_list_screen.dart              [HAPUS setelah lyric_list_screen.dart selesai]
│       └── lyric_list_screen.dart             [BARU - pencarian, random awal, detail Plain/Synced, Inspector]
└── test/
    ├── post_model_test.dart                   [HAPUS setelah lyric_model_test.dart selesai]
    ├── lyric_model_test.dart                  [BARU]
    ├── api_service_test.dart                  [UBAH]
    └── widget_test.dart                       [UBAH]
```

> **Penting:** Project ini menggunakan **`package:material_ui/material_ui.dart`** (lihat `flutter_app/pubspec.yaml`), bukan `package:flutter/material.dart`. Pastikan semua file UI baru tetap mengimpor `package:material_ui/material_ui.dart`.

---

## Tahap 0 — Persiapan & Uji Endpoint LRCLIB

Sebelum menyentuh kode, pastikan endpoint publik bekerja normal dari komputermu.

### 1. Masuk ke folder `flutter_app`
Semua perintah `flutter` **harus** dijalankan di dalam folder `flutter_app/` (bukan root repo, karena `pubspec.yaml` ada di `flutter_app/`).

```powershell
cd flutter_app
flutter analyze
flutter test
```

Pastikan kondisi awal bersih (`No issues found!` dan semua test `All tests passed!`).

### 2. Uji endpoint `lrclib.net/api/search` di PowerShell

```powershell
$res = Invoke-RestMethod -Uri "https://lrclib.net/api/search?q=yellow+coldplay" `
  -Headers @{ "User-Agent" = "LirikLaguFlutter/1.0" }
$res.Count
$res[0] | Select-Object id, trackName, artistName, albumName, duration, instrumental
```

> **Catatan PowerShell 5.1:** Indeks `[0]` wajib dipakai karena `Invoke-RestMethod` mengirim array JSON sebagai 1 objek utuh ke `Select-Object`; tanpa `[0]`, semua kolom akan tampil kosong.

Contoh hasil yang akan kamu dapat:

```json
{
  "id": 33756008,
  "trackName": "Coldplay - Yellow",
  "artistName": "Coldplay",
  "albumName": "Coldplay - Yellow",
  "duration": 273.0,
  "instrumental": false
}
```

### 3. Dua fakta teknis penting dari server `lrclib.net`

1. **Header `Content-Type` hanya `application/json` (tanpa `charset=utf-8`).**  
   Di Dart `package:http`, membaca `response.body` tanpa `charset` akan di-decode sebagai Latin-1 — sehingga judul/lirik beraksen, Jepang, atau Korea bisa rusak (*mojibake*).  
   **Solusi:** selalu decode memakai `utf8.decode(response.bodyBytes)`.
2. **CORS aktif (`Access-Control-Allow-Origin: *`)** dan `Access-Control-Allow-Headers` mengizinkan:
   `content-type,x-user-agent,lrclib-client,lrclib-app-id,lrclib-api-key`.  
   Karena browser (Flutter Web) melarang mengubah header `User-Agent`, kita kirim:
   - Non-Web (`!kIsWeb`): header `'User-Agent'`
   - Web (`kIsWeb`): header `'Lrclib-Client'`

---

## Tahap 1 — Buat Model Data `lib/models/lyric.dart`

### 1.1 Buat file baru
Buat file `flutter_app/lib/models/lyric.dart` dengan isi berikut:

```dart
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
```

### 1.2 Hapus file lama
Setelah file di atas tersimpan, kamu bisa menghapus `flutter_app/lib/models/post.dart` (tapi boleh juga nanti di akhir setelah semua import diperbarui agar tidak muncul garis merah sementara).

---

## Tahap 2 — Ubah Service Layer `lib/services/api_service.dart`

### Apa yang berubah?
- Menghapus `MockApiSource` (JSONPlaceholder / localhost) dan menggantinya dengan `defaultBaseUrl = 'https://lrclib.net'`.
- Menambahkan daftar kata kunci awal `_randomSeeds` + `pickRandomQuery()` agar saat aplikasi dibuka lagu yang tampil bersifat **random** (karena endpoint `/api/search` di LRCLIB wajib diberi parameter `q` atau `track_name`).
- Mengganti `parsePosts` → `parseLyrics`.
- Mengganti `fetchPosts`, `createPost`, `updatePost`, `deletePost` → `searchLyrics(String query)`.
- Menggunakan `utf8.decode(response.bodyBytes)` untuk mencegah karakter rusak.
- Menggunakan header kondisional (`User-Agent` di Mobile/Desktop, `Lrclib-Client` di Web).
- Tetap mempertahankan `ApiException`, timeout 12 detik, `compute()`, dan pencatatan `HttpLogEntry`.

### Ganti isi `flutter_app/lib/services/api_service.dart`

```dart
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/lyric.dart';

/// Exception khusus saat request REST API gagal.
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() =>
      statusCode != null ? 'HTTP $statusCode: $message' : message;
}

/// Top-level function agar bisa dijalankan di background Isolate lewat `compute()`.
List<Lyric> parseLyrics(String responseBody) {
  final decoded = jsonDecode(responseBody) as List<dynamic>;
  return decoded
      .cast<Map<String, dynamic>>()
      .map<Lyric>(Lyric.fromJson)
      .toList();
}

/// Service layer untuk mengakses API Publik Lirik Lagu LRCLIB (`https://lrclib.net`).
class ApiService {
  ApiService({
    http.Client? client,
    this.baseUrl = defaultBaseUrl,
    this.useBackgroundIsolate = true,
    Random? random,
  })  : _client = client ?? http.Client(),
        _random = random ?? Random();

  static const String defaultBaseUrl = 'https://lrclib.net';

  /// Daftar kata kunci seed karena endpoint `/api/search` LRCLIB wajib menerima `q`.
  /// Silakan tambah/ubah sesuai selera lagu yang ingin muncul acak saat awal dibuka.
  static const List<String> randomSeeds = [
    'Coldplay',
    'Hindia',
    'Tulus',
    'Nadin Amizah',
    'Sheila On 7',
    'Bruno Mars',
    'Taylor Swift',
    'Reality Club',
    'Pamungkas',
    'Radiohead',
    'Arctic Monkeys',
    'Yoasobi',
  ];

  final http.Client _client;
  final String baseUrl;
  final bool useBackgroundIsolate;
  final Random _random;

  final List<HttpLogEntry> _logs = [];

  List<HttpLogEntry> get logs => List.unmodifiable(_logs);

  void clearLogs() {
    _logs.clear();
  }

  /// Memilih 1 kata kunci secara acak dari [randomSeeds].
  String pickRandomQuery({String? exclude}) {
    if (randomSeeds.length == 1) return randomSeeds.first;
    final candidates = exclude == null
        ? randomSeeds
        : randomSeeds.where((s) => s != exclude).toList();
    final pool = candidates.isEmpty ? randomSeeds : candidates;
    return pool[_random.nextInt(pool.length)];
  }

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        if (kIsWeb)
          'Lrclib-Client': 'LirikLaguFlutter/1.0'
        else
          'User-Agent': 'LirikLaguFlutter/1.0 (tugas-flutter)',
      };

  static const Duration _timeout = Duration(seconds: 12);

  void _recordLog({
    required String method,
    required Uri uri,
    required int statusCode,
    required int durationMs,
    required String body,
    bool isError = false,
  }) {
    final trimmed = body.length > 360 ? '${body.substring(0, 360)}...' : body;
    _logs.insert(
      0,
      HttpLogEntry(
        method: method,
        url: uri.toString(),
        statusCode: statusCode,
        durationMs: durationMs,
        timestamp: DateTime.now(),
        previewBody: trimmed,
        isError: isError,
      ),
    );
    if (_logs.length > 30) {
      _logs.removeLast();
    }
  }

  /// `GET /api/search?q=<query>`
  Future<List<Lyric>> searchLyrics(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      throw const ApiException('Kata kunci pencarian tidak boleh kosong');
    }

    final uri = Uri.parse(baseUrl).replace(
      path: '/api/search',
      queryParameters: {'q': trimmed},
    );
    final sw = Stopwatch()..start();

    try {
      final response =
          await _client.get(uri, headers: _headers).timeout(_timeout);
      sw.stop();

      // Gunakan utf8.decode(bodyBytes) karena header Content-Type LRCLIB
      // tidak menyertakan charset=utf-8.
      final decodedBody = utf8.decode(response.bodyBytes);
      final isOk = response.statusCode == 200;

      _recordLog(
        method: 'GET',
        uri: uri,
        statusCode: response.statusCode,
        durationMs: sw.elapsedMilliseconds,
        body: decodedBody,
        isError: !isOk,
      );

      if (isOk) {
        final results = useBackgroundIsolate
            ? await compute(parseLyrics, decodedBody)
            : parseLyrics(decodedBody);
        return results;
      }

      throw ApiException(
        'Gagal memuat lirik lagu',
        statusCode: response.statusCode,
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      sw.stop();
      _recordLog(
        method: 'GET',
        uri: uri,
        statusCode: 0,
        durationMs: sw.elapsedMilliseconds,
        body: e.toString(),
        isError: true,
      );
      throw ApiException('Tidak dapat terhubung ke server: $e');
    }
  }

  void dispose() {
    _client.close();
  }
}
```

> **Catatan tambahan:** Jika di layar awal kamu ingin urutan lagu di dalam hasil pencarian juga terasa lebih acak, kamu bisa memanggil `results.shuffle(_random)` di sisi UI (bukan di `searchLyrics`, supaya hasil unit test `api_service_test.dart` tetap deterministik!).

---

## Tahap 3 — Buat Layar UI `lib/screens/lyric_list_screen.dart`

Fitur yang akan dimiliki layar ini:
1. **Saat pertama dibuka:** memilih 1 kata kunci random lewat `_api.pickRandomQuery()`, mengambil hasilnya dari LRCLIB, lalu mengacak urutan daftar lagunya.
2. **Tombol Acak Ulang (Shuffle):** di banner atas atau AppBar (`Icons.shuffle`) untuk langsung memuat lagu random baru.
3. **Search Bar + Debounce 450 ms:** mengetik atau menekan tombol cari langsung memanggil `GET /api/search?q=...`. Menggunakan `Timer` yang di-`cancel()` di `dispose()` agar tidak memicu *memory leak*.
4. **Banner Endpoint:** menampilkan `LRCLIB (Publik)` dan URL query aktif.
5. **Kartu Lagu:** menampilkan `trackName`, `artistName`, `albumName`, durasi (`4:33`), serta badge kecil (`Synced` / `Instrumental`).
6. **Bottom Sheet Detail Lirik:**
   - Toggle **`Plain` / `Synced (LRC)`** memakai `SegmentedButton` saat keduanya tersedia.
   - Teks lirik memakai `SelectableText` sehingga bisa di-copy.
   - Fallback ramah jika lagu `instrumental` atau lirik kosong.
   - Tombol ikon JSON (`Icons.data_object`) untuk melihat payload JSON asli.
7. **HTTP Activity Inspector:** ikon terminal (`Icons.terminal`) di AppBar seperti versi lab sebelumnya.
8. **State lengkap:** Loading, Error + tombol **Coba Lagi**, Kosong, dan Pull-to-Refresh.

### Buat file baru `flutter_app/lib/screens/lyric_list_screen.dart`

```dart
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../models/lyric.dart';
import '../services/api_service.dart';

class LyricListScreen extends StatefulWidget {
  const LyricListScreen({super.key, this.apiService});

  final ApiService? apiService;

  @override
  State<LyricListScreen> createState() => _LyricListScreenState();
}

class _LyricListScreenState extends State<LyricListScreen> {
  late final ApiService _api;
  late final bool _ownsApiService;
  final TextEditingController _searchController = TextEditingController();
  final Random _random = Random();
  Timer? _debounce;

  List<Lyric> _lyrics = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _activeQuery = '';

  @override
  void initState() {
    super.initState();
    _ownsApiService = widget.apiService == null;
    _api = widget.apiService ?? ApiService();
    _loadRandomLyrics();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    if (_ownsApiService) {
      _api.dispose();
    }
    super.dispose();
  }

  Future<void> _loadRandomLyrics() async {
    final seed = _api.pickRandomQuery(exclude: _activeQuery);
    _searchController.clear();
    await _fetchLyrics(seed, shuffleResults: true);
  }

  Future<void> _fetchLyrics(
    String query, {
    bool shuffleResults = false,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _activeQuery = trimmed;
    });

    try {
      final results = await _api.searchLyrics(trimmed);
      final displayed = List<Lyric>.from(results);
      if (shuffleResults) {
        displayed.shuffle(_random);
      }
      if (!mounted) return;
      setState(() {
        _lyrics = displayed;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 450), () {
      _fetchLyrics(trimmed);
    });
  }

  void _onSearchSubmitted(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _loadRandomLyrics();
      return;
    }
    _fetchLyrics(trimmed);
  }

  void _showJsonPreview(Lyric lyric) {
    final prettyJson =
        const JsonEncoder.withIndent('  ').convert(lyric.toJson());
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.data_object),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Payload JSON #${lyric.id}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              prettyJson,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: Color(0xFF38BDF8),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _showLyricDetail(Lyric lyric) {
    bool showSynced = !lyric.hasPlainLyrics && lyric.hasSyncedLyrics;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final displayedText = showSynced
                ? (lyric.syncedLyrics ?? '')
                : (lyric.plainLyrics ?? '');

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.72,
              maxChildSize: 0.94,
              builder: (_, scrollController) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lyric.trackName,
                                  style: Theme.of(ctx)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${lyric.artistName} • ${lyric.albumName} (${lyric.formattedDuration})',
                                  style: Theme.of(ctx)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: Theme.of(ctx)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Lihat JSON',
                            onPressed: () => _showJsonPreview(lyric),
                            icon: const Icon(Icons.data_object),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (lyric.hasPlainLyrics && lyric.hasSyncedLyrics) ...[
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                              value: false,
                              icon: Icon(Icons.notes, size: 18),
                              label: Text('Plain'),
                            ),
                            ButtonSegment(
                              value: true,
                              icon: Icon(Icons.schedule, size: 18),
                              label: Text('Synced (LRC)'),
                            ),
                          ],
                          selected: {showSynced},
                          onSelectionChanged: (selection) {
                            setSheetState(() {
                              showSynced = selection.first;
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      Expanded(
                        child: displayedText.trim().isEmpty
                            ? Center(
                                child: Text(
                                  lyric.instrumental
                                      ? 'Lagu ini bersifat instrumental (tanpa lirik).'
                                      : 'Lirik belum tersedia di LRCLIB.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(ctx).textTheme.bodyMedium,
                                ),
                              )
                            : Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Theme.of(ctx)
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: SingleChildScrollView(
                                  controller: scrollController,
                                  child: SelectableText(
                                    displayedText,
                                    style: TextStyle(
                                      fontFamily:
                                          showSynced ? 'monospace' : null,
                                      fontSize: showSynced ? 13 : 15,
                                      height: 1.6,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void _showHttpLogsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        final logs = _api.logs;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'HTTP Activity Inspector (${logs.length})',
                        style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      if (logs.isNotEmpty)
                        TextButton.icon(
                          onPressed: () {
                            setState(() => _api.clearLogs());
                            Navigator.of(ctx).pop();
                          },
                          icon: const Icon(Icons.delete_sweep, size: 18),
                          label: const Text('Bersihkan'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: logs.isEmpty
                        ? const Center(
                            child: Text('Belum ada aktivitas HTTP tercatat.'),
                          )
                        : ListView.separated(
                            controller: scrollController,
                            itemCount: logs.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, index) {
                              final log = logs[index];
                              return Card(
                                elevation: 0,
                                color: log.isError
                                    ? Colors.red.withValues(alpha: 0.08)
                                    : Theme.of(ctx)
                                        .colorScheme
                                        .surfaceContainerHighest
                                        .withValues(alpha: 0.5),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          _MethodBadge(method: log.method),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: log.isError
                                                  ? Colors.red.shade700
                                                  : Colors.green.shade700,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              log.statusCode == 0
                                                  ? 'ERR'
                                                  : '${log.statusCode}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                fontFamily: 'monospace',
                                              ),
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            '${log.durationMs} ms',
                                            style: Theme.of(ctx)
                                                .textTheme
                                                .labelSmall,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        log.url,
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0F172A),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          log.previewBody,
                                          maxLines: 4,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            color: Color(0xFFE2E8F0),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lirik Lagu API'),
        actions: [
          IconButton(
            tooltip: 'Acak Lagu',
            onPressed: _loadRandomLyrics,
            icon: const Icon(Icons.shuffle),
          ),
          IconButton(
            tooltip: 'HTTP Activity Log',
            onPressed: _showHttpLogsSheet,
            icon: Badge(
              isLabelVisible: _api.logs.isNotEmpty,
              label: Text('${_api.logs.length}'),
              child: const Icon(Icons.terminal),
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => _activeQuery.isEmpty
                ? _loadRandomLyrics()
                : _fetchLyrics(_activeQuery),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          // Banner sumber API Publik aktif
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: colorScheme.primaryContainer.withValues(alpha: 0.55),
            child: Row(
              children: [
                Icon(Icons.library_music_outlined,
                    size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'LRCLIB (API Publik Gratis)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      Text(
                        '${_api.baseUrl}/api/search?q=$_activeQuery',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: colorScheme.onPrimaryContainer
                              .withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Kolom pencarian lagu / artis
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              onSubmitted: _onSearchSubmitted,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Cari',
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: () => _onSearchSubmitted(_searchController.text),
                ),
                hintText: 'Cari judul lagu atau nama artis...',
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),

          // Konten utama
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 14),
            Text('Mencari "$_activeQuery" di LRCLIB ...'),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi_off_rounded,
                  size: 56, color: Theme.of(context).colorScheme.error),
              const SizedBox(height: 12),
              Text(
                'Gagal Memuat Lirik',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => _activeQuery.isEmpty
                    ? _loadRandomLyrics()
                    : _fetchLyrics(_activeQuery),
                icon: const Icon(Icons.refresh),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    if (_lyrics.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Lagu tidak ditemukan.'),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _loadRandomLyrics,
              icon: const Icon(Icons.shuffle),
              label: const Text('Muat Lagu Acak'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _fetchLyrics(_activeQuery),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _lyrics.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, index) {
          final lyric = _lyrics[index];
          return Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withValues(alpha: 0.7),
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _showLyricDetail(lyric),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .secondaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            lyric.formattedDuration,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSecondaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (lyric.hasSyncedLyrics)
                          _TagChip(
                            label: 'Synced',
                            color: Colors.teal.shade700,
                          )
                        else if (lyric.instrumental)
                          _TagChip(
                            label: 'Instrumental',
                            color: Colors.indigo.shade600,
                          ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Lihat JSON',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _showJsonPreview(lyric),
                          icon: const Icon(Icons.data_object, size: 19),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      lyric.trackName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${lyric.artistName} • ${lyric.albumName}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MethodBadge extends StatelessWidget {
  const _MethodBadge({required this.method});

  final String method;

  Color get _color => switch (method.toUpperCase()) {
        'GET' => Colors.green.shade700,
        _ => Colors.blueGrey,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.14),
        border: Border.all(color: _color),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        method.toUpperCase(),
        style: TextStyle(
          color: _color,
          fontFamily: 'monospace',
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}
```

---

## Tahap 4 — Update `lib/main.dart`

Ubah `flutter_app/lib/main.dart` agar mengarah ke `LyricListScreen`:

```dart
import 'package:material_ui/material_ui.dart';
import 'screens/lyric_list_screen.dart';
import 'services/api_service.dart';

void main() {
  runApp(const RestfulApiLabApp());
}

class RestfulApiLabApp extends StatelessWidget {
  const RestfulApiLabApp({super.key, this.apiService});

  final ApiService? apiService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lirik Lagu API',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF027DFD),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF38BDF8),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: LyricListScreen(apiService: apiService),
    );
  }
}
```

> **Tip:** Nama class `RestfulApiLabApp` sengaja dipertahankan supaya tidak perlu mengubah terlalu banyak tempat (termasuk import di test).

---

## Tahap 5 — Rapikan `AndroidManifest.xml` (Opsional tapi Disarankan)

Di `flutter_app/android/app/src/main/AndroidManifest.xml`:
1. Pastikan `<uses-permission android:name="android.permission.INTERNET" />` tetap ada.
2. Karena `https://lrclib.net` sudah memakai HTTPS penuh, hapus `android:usesCleartextTraffic="true"` jika tidak lagi mengakses server HTTP lokal.
3. Ganti `android:label` jika ingin nama aplikasi di HP berubah menjadi `"Lirik Lagu API"`.

```xml
<application
    android:label="Lirik Lagu API"
    android:name="${applicationName}"
    android:icon="@mipmap/ic_launcher">
```

---

## Tahap 6 — Hapus File Lama & Perbarui Automated Tests

### 6.1 Hapus 3 file lama
```powershell
# Jalankan dari dalam folder flutter_app/
Remove-Item lib/models/post.dart
Remove-Item lib/screens/post_list_screen.dart
Remove-Item test/post_model_test.dart
```

### 6.2 Buat `flutter_app/test/lyric_model_test.dart`

```dart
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
```

### 6.3 Ganti isi `flutter_app/test/api_service_test.dart`

```dart
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:restful_api_lab/services/api_service.dart';

void main() {
  group('ApiService LRCLIB', () {
    test('searchLyrics sends GET /api/search?q=... and decodes UTF-8',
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
    });

    test('searchLyrics throws ApiException on empty query', () async {
      final mockClient = MockClient(
        (_) async => throw StateError('Seharusnya tidak memanggil HTTP'),
      );
      final api = ApiService(client: mockClient, useBackgroundIsolate: false);

      expect(
        () => api.searchLyrics('   '),
        throwsA(isA<ApiException>()),
      );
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
```

### 6.4 Ganti isi `flutter_app/test/widget_test.dart`

```dart
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:restful_api_lab/main.dart';
import 'package:restful_api_lab/services/api_service.dart';

void main() {
  testWidgets('App loads random lyrics and opens Plain/Synced detail sheet',
      (WidgetTester tester) async {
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
```

---

## Tahap 7 — Verifikasi Sampai Selesai

### 7.1 Static Analysis & Unit Test
```powershell
cd flutter_app
flutter analyze
flutter test
```

### 7.2 Jalankan di Chrome / Emulator Android
```powershell
# Cepat di browser Chrome
flutter run -d chrome

# Atau di emulator/HP Android
flutter run
```

### 7.3 Checklist Uji Manual
- [ ] Saat aplikasi pertama dibuka, muncul lagu **random** tanpa perlu mengetik.
- [ ] Menekan ikon **Shuffle** (`Icons.shuffle`) memuat daftar lagu random baru.
- [ ] Mencari lagu Indonesia (mis. `Hindia`) dan lagu beraksara non-Latin (mis. `YOASOBI`) menampilkan teks dengan benar (tidak rusak).
- [ ] Menekan kartu lagu membuka lirik **Plain**, dan toggle **Synced (LRC)** menampilkan timestamp `[mm:ss.xx]`.
- [ ] Menekan ikon `{}` menampilkan JSON asli dari API.
- [ ] Menekan ikon terminal menampilkan log `GET https://lrclib.net/api/search?q=...` dengan status `200` dan durasi ms.
- [ ] Saat internet dimatikan lalu Refresh ditekan, muncul layar error ramah dengan tombol **Coba Lagi** (bukan crash).
- [ ] *(Opsional untuk laporan/pengumpulan)* Jalankan `flutter build apk --release` untuk memastikan build Android sukses.

---

## Tahap 8 — Troubleshooting Umum

| Masalah | Penyebab | Solusi |
| :--- | :--- | :--- |
| `Error: No pubspec.yaml file found` | Menjalankan perintah `flutter` di root repo | Jalankan `cd flutter_app` terlebih dahulu |
| Karakter lirik jadi aneh (`Ã©`, `â€™`, `ã‚¢`) | Memakai `response.body` alih-alih `utf8.decode(response.bodyBytes)` | Gunakan `utf8.decode(response.bodyBytes)` di `ApiService` |
| Error `CORS` / `XMLHttpRequest error` di Flutter Web | Mengirim header `User-Agent` di browser | Pastikan `if (kIsWeb) 'Lrclib-Client': ... else 'User-Agent': ...` |
| `SocketException: Failed host lookup` di Android | Emulator offline atau izin internet hilang | Pastikan `<uses-permission android:name="android.permission.INTERNET" />` ada di `AndroidManifest.xml` |
| Hasil pencarian kosong saat ketik bebas | Kata kunci terlalu spesifik | Gunakan kata kunci judul lagu atau nama artis singkat (mis. `Yellow`, `Tulus`) |
| `Target of URI doesn't exist: post.dart` | Masih ada import lama setelah file dihapus | Pastikan `main.dart`, `api_service.dart`, dan semua file di `test/` sudah diganti ke `lyric.dart` / `lyric_list_screen.dart` |

---

## Tahap 9 — Ide Nilai Tambah (Opsional)

Jika nanti sudah jalan dan ingin dikembangkan lagi:
1. **Filter "Hanya yang punya lirik":** sembunyikan hasil yang `plainLyrics == null && syncedLyrics == null`.
2. **Tampilan LRC lebih rapi:** pisahkan timestamp `[mm:ss.xx]` dan teks lirik menjadi 2 kolom.
3. **Salin lirik 1 klik:** gunakan `Clipboard.setData(...)` dari `package:flutter/services.dart` + `SnackBar` (tanpa package tambahan).
4. **Update `README.md`:** sesuaikan dokumentasi agar menjelaskan aplikasi Lirik Lagu LRCLIB (berguna saat mengumpulkan repo ke dosen).
