import 'dart:async';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:material_ui/material_ui.dart';

import 'data/db.dart';
import 'sync/sync_service.dart';

// For a physical phone, replace 10.0.2.2 with your computer's LAN IP.
const defaultBaseUrl = 'http://10.0.2.2:8000';

void main() {
  runApp(const EyeDSyncApp());
}

class EyeDSyncApp extends StatefulWidget {
  const EyeDSyncApp({super.key});

  @override
  State<EyeDSyncApp> createState() => _EyeDSyncAppState();
}

class _EyeDSyncAppState extends State<EyeDSyncApp> {
  late final AppDatabase _database;
  late final SyncService _syncService;
  late final Stream<List<EyeBreak>> _activeBreaks;
  late final Stream<List<SyncMetaData>> _cursor;
  final _baseUrlController = TextEditingController(text: defaultBaseUrl);
  bool _busy = false;
  String _syncStatus = 'Not synced yet';

  @override
  void initState() {
    super.initState();
    _database = AppDatabase();
    _syncService = SyncService(_database);
    _activeBreaks = (_database.select(_database.eyeBreaks)
          ..where((row) => row.deleted.equals(false))
          ..orderBy([(row) => OrderingTerm.desc(row.updatedAt)]))
        .watch();
    _cursor = (_database.select(_database.syncMeta)
          ..where((row) => row.key.equals('last_cursor')))
        .watch();
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    unawaited(_database.close());
    super.dispose();
  }

  Future<void> _perform(
    String successMessage,
    Future<void> Function() action,
  ) async {
    setState(() {
      _busy = true;
      _syncStatus = 'Working...';
    });
    try {
      await action();
      if (mounted) {
        setState(() => _syncStatus = successMessage);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _syncStatus = 'Error: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<EyeBreak?> _latestActiveBreak() async {
    final query = _database.select(_database.eyeBreaks)
      ..where((row) => row.deleted.equals(false))
      ..orderBy([(row) => OrderingTerm.desc(row.updatedAt)])
      ..limit(1);
    return query.getSingleOrNull();
  }

  Future<void> _snoozeLatest() async {
    await _perform('Latest break snoozed', () async {
      final latest = await _latestActiveBreak();
      if (latest == null) {
        throw StateError('There is no active break to snooze.');
      }
      await _syncService.updateStatus(latest.id, 'snoozed');
    });
  }

  Future<void> _skipLatest() async {
    await _perform('Latest break skipped', () async {
      final latest = await _latestActiveBreak();
      if (latest == null) {
        throw StateError('There is no active break to skip.');
      }
      await _syncService.updateStatus(latest.id, 'skipped');
    });
  }

  Future<void> _deleteLatest() async {
    await _perform('Latest break deleted', () async {
      final latest = await _latestActiveBreak();
      if (latest == null) {
        throw StateError('There is no active break to delete.');
      }
      await _syncService.softDelete(latest.id);
    });
  }

  Future<void> _syncNow() async {
    await _perform(
      'Sync complete',
      () => _syncService.syncNow(_baseUrlController.text.trim()),
    );
  }

  DateTime? _parseTimestamp(String raw) => DateTime.tryParse(raw)?.toLocal();

  ({int today, int thisWeek}) _computeTotals(List<EyeBreak> items) {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    // Monday as start of week (ISO/local week)
    final startOfWeek = startOfToday.subtract(Duration(days: now.weekday - 1));

    var todayCount = 0;
    var weekCount = 0;

    for (final item in items) {
      if (item.deleted) continue;
      final dt = _parseTimestamp(item.startedAt) ?? _parseTimestamp(item.updatedAt);
      if (dt == null) continue;
      if (!dt.isBefore(startOfToday)) {
        todayCount++;
      }
      if (!dt.isBefore(startOfWeek)) {
        weekCount++;
      }
    }
    return (today: todayCount, thisWeek: weekCount);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EyeD Sync',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B67)),
        useMaterial3: true,
      ),
      home: Scaffold(
        appBar: AppBar(title: const Text('EyeD Sync')),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _baseUrlController,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Sync server URL',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      "Android emulator uses 10.0.2.2; use your computer's LAN IP on a physical phone.",
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _perform(
                                  'Break logged as taken',
                                  () =>
                                      _syncService.recordBreak(status: 'taken'),
                                ),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Log Taken'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _snoozeLatest,
                          icon: const Icon(Icons.snooze),
                          label: const Text('Snooze Latest'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _skipLatest,
                          icon: const Icon(Icons.skip_next),
                          label: const Text('Skip Latest'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _deleteLatest,
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Delete Latest'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: _busy ? null : _syncNow,
                          icon: const Icon(Icons.sync),
                          label: const Text('Sync Now'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    StreamBuilder<List<EyeBreak>>(
                      stream: _activeBreaks,
                      builder: (context, snapshot) {
                        final totals = _computeTotals(snapshot.data ?? const []);
                        return Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                Column(
                                  children: [
                                    const Text('Today'),
                                    Text(
                                      '${totals.today}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleLarge,
                                    ),
                                  ],
                                ),
                                Column(
                                  children: [
                                    const Text('This week'),
                                    Text(
                                      '${totals.thisWeek}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleLarge,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(_syncStatus)),
                        const SizedBox(width: 12),
                        StreamBuilder<List<SyncMetaData>>(
                          stream: _cursor,
                          builder: (context, snapshot) {
                            final value =
                                snapshot.data?.firstOrNull?.value ?? '0';
                            return Text('Cursor: $value');
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: StreamBuilder<List<EyeBreak>>(
                  stream: _activeBreaks,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: Text('Could not load breaks: ${snapshot.error}'),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final breaks = snapshot.data!;
                    if (breaks.isEmpty) {
                      return const Center(child: Text('No breaks logged yet.'));
                    }
                    return ListView.builder(
                      itemCount: breaks.length,
                      itemBuilder: (context, index) {
                        final item = breaks[index];
                        return ListTile(
                          title: Text(item.status),
                          subtitle: Text(
                            'Updated: ${item.updatedAt}\n'
                            'Device: ${item.deviceId.length > 8 ? item.deviceId.substring(0, 8) : item.deviceId}',
                          ),
                          trailing: Chip(
                            label: Text(
                              item.dirty ? 'DIRTY · offline' : 'SYNCED',
                            ),
                            backgroundColor: item.dirty
                                ? Theme.of(context).colorScheme.errorContainer
                                : Theme.of(
                                      context,
                                    ).colorScheme.secondaryContainer,
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}