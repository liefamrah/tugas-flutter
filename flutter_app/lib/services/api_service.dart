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
  }) : _client = client ?? http.Client(),
       _random = random ?? Random();

  static const String defaultBaseUrl = 'https://lrclib.net';

  /// Daftar kata kunci seed karena endpoint `/api/search` LRCLIB wajib menerima `q`.
  /// Silakan tambah/ubah sesuai selera lagu yang ingin muncul acak saat awal dibuka.
  static const List<String> randomSeeds = [
    'Hindia',
    'Taylor Swift',
    'Reality Club',
    'Arctic Monkeys',
    'Alkateri',
    'FSTVLST',
    'Bruno Mars',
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

    final uri = Uri.parse(baseUrl)
        .replace(path: '/api/search', queryParameters: {'q': trimmed});
    final sw = Stopwatch()..start();

    try {
      final response = await _client
          .get(uri, headers: _headers)
          .timeout(_timeout);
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
