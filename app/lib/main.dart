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
  late final Stream<List<EyeBreak>> _breaks;
  late final Stream<List<SyncMetaData>> _cursor;
  final _baseUrlController = TextEditingController(text: defaultBaseUrl);
  bool _busy = false;
  String _syncStatus = 'Not synced yet';

  @override
  void initState() {
    super.initState();
    _database = AppDatabase();
    _syncService = SyncService(_database);
    _breaks = (_database.select(
      _database.eyeBreaks,
    )..orderBy([(row) => OrderingTerm.desc(row.updatedAt)])).watch();
    _cursor = (_database.select(
      _database.syncMeta,
    )..where((row) => row.key.equals('last_cursor'))).watch();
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
                      'Android emulator uses 10.0.2.2; use your computer’s LAN IP on a physical phone.',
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
                  stream: _breaks,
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
                          title: Text(
                            '${item.status}${item.deleted ? ' · deleted' : ''}',
                            style: TextStyle(
                              decoration: item.deleted
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),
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
                                : Theme.of(context)
                                      .colorScheme
                                      .secondaryContainer,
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
