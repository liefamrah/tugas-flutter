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

  Future<void> _fetchLyrics(String query, {bool shuffleResults = false}) async {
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
    final prettyJson = const JsonEncoder.withIndent('  ')
        .convert(lyric.toJson());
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
                                  style: Theme.of(ctx).textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${lyric.artistName} • ${lyric.albumName} (${lyric.formattedDuration})',
                                  style: Theme.of(ctx).textTheme.bodySmall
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
                                      fontFamily: showSynced
                                          ? 'monospace'
                                          : null,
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
                        style: Theme.of(ctx).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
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
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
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
                Icon(
                  Icons.library_music_outlined,
                  size: 18,
                  color: colorScheme.primary,
                ),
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
                          color: colorScheme.onPrimaryContainer.withValues(
                            alpha: 0.8,
                          ),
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
              Icon(
                Icons.wifi_off_rounded,
                size: 56,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                'Gagal Memuat Lirik',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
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
                color: Theme.of(context).colorScheme.outlineVariant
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
                          _TagChip(label: 'Synced', color: Colors.teal.shade700)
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
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${lyric.artistName} • ${lyric.albumName}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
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
