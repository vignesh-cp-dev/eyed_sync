import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../data/db.dart';

class SyncService {
  SyncService(this._database);

  static const _deviceIdKey = 'device_id';
  static const _lastCursorKey = 'last_cursor';

  final AppDatabase _database;
  final Uuid _uuid = const Uuid();
  Future<void>? _initialization;
  late String _deviceId;
  late int _lastCursor;

  Future<void> _ensureInitialized() {
    return _initialization ??= _initialize();
  }

  Future<void> _initialize() async {
    final deviceId = await _readMeta(_deviceIdKey);
    if (deviceId == null) {
      _deviceId = _uuid.v4();
      await _writeMeta(_deviceIdKey, _deviceId);
    } else {
      _deviceId = deviceId;
    }

    final lastCursor = await _readMeta(_lastCursorKey);
    if (lastCursor == null) {
      _lastCursor = 0;
      await _writeMeta(_lastCursorKey, '0');
    } else {
      _lastCursor = int.parse(lastCursor);
    }
  }

  Future<String?> _readMeta(String key) async {
    final query = _database.select(_database.syncMeta)
      ..where((row) => row.key.equals(key));
    return (await query.getSingleOrNull())?.value;
  }

  Future<void> _writeMeta(String key, String value) async {
    await _database
        .into(_database.syncMeta)
        .insertOnConflictUpdate(
          SyncMetaCompanion.insert(key: key, value: value),
        );
  }

  Future<void> recordBreak({required String status, int durationS = 20}) async {
    await _ensureInitialized();
    final now = DateTime.now().toUtc().toIso8601String();

    await _database
        .into(_database.eyeBreaks)
        .insert(
          EyeBreaksCompanion.insert(
            id: _uuid.v4(),
            deviceId: _deviceId,
            status: status,
            startedAt: now,
            durationS: durationS,
            updatedAt: now,
            deleted: const Value(false),
            dirty: const Value(true),
          ),
        );
  }

  Future<void> updateStatus(String id, String status) async {
    await _ensureInitialized();
    await (_database.update(
      _database.eyeBreaks,
    )..where((row) => row.id.equals(id))).write(
      EyeBreaksCompanion(
        status: Value(status),
        updatedAt: Value(DateTime.now().toUtc().toIso8601String()),
        dirty: const Value(true),
      ),
    );
  }

  Future<void> softDelete(String id) async {
    await _ensureInitialized();
    await (_database.update(
      _database.eyeBreaks,
    )..where((row) => row.id.equals(id))).write(
      EyeBreaksCompanion(
        deleted: const Value(true),
        updatedAt: Value(DateTime.now().toUtc().toIso8601String()),
        dirty: const Value(true),
      ),
    );
  }

  Future<void> syncNow(String baseUrl) async {
    await _ensureInitialized();
    final dirtyQuery = _database.select(_database.eyeBreaks)
      ..where((row) => row.dirty.equals(true));
    final dirtyRows = await dirtyQuery.get();
    final normalizedBaseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');

    if (dirtyRows.isNotEmpty) {
      final records = dirtyRows
          .map(
            (row) => <String, Object>{
              'id': row.id,
              'device_id': row.deviceId,
              'type': row.type,
              'status': row.status,
              'started_at': row.startedAt,
              'duration_s': row.durationS,
              'updated_at': row.updatedAt,
              'deleted': row.deleted,
            },
          )
          .toList();
      final pushUri = Uri.parse('$normalizedBaseUrl/sync/push');
      final pushResponse = await http.post(
        pushUri,
        headers: const {'content-type': 'application/json'},
        body: jsonEncode(records),
      );
      if (pushResponse.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Sync push failed with HTTP ${pushResponse.statusCode}',
          uri: pushUri,
        );
      }

      // Accepted snapshots should not be resent unless changed locally meanwhile.
      for (final row in dirtyRows) {
        await (_database.update(_database.eyeBreaks)..where(
              (local) =>
                  local.id.equals(row.id) &
                  local.updatedAt.equals(row.updatedAt) &
                  local.status.equals(row.status) &
                  local.deleted.equals(row.deleted),
            ))
            .write(const EyeBreaksCompanion(dirty: Value(false)));
      }
    }

    final pullUri = Uri.parse('$normalizedBaseUrl/sync/pull')
        .replace(queryParameters: {'since': '$_lastCursor'});
    final pullResponse = await http.get(pullUri);
    if (pullResponse.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Sync pull failed with HTTP ${pullResponse.statusCode}',
        uri: pullUri,
      );
    }

    final payload = jsonDecode(pullResponse.body) as Map<String, dynamic>;
    final records = payload['records'] as List<dynamic>;
    final cursor = (payload['cursor'] as num).toInt();
    for (final item in records) {
      final record = Map<String, dynamic>.from(item as Map);
      final remote = EyeBreaksCompanion.insert(
        id: record['id'] as String,
        deviceId: record['device_id'] as String,
        type: Value(record['type'] as String),
        status: record['status'] as String,
        startedAt: record['started_at'] as String,
        durationS: (record['duration_s'] as num).toInt(),
        updatedAt: record['updated_at'] as String,
        deleted: Value(record['deleted'] as bool),
        dirty: const Value(false),
      );

      final localQuery = _database.select(_database.eyeBreaks)
        ..where((row) => row.id.equals(remote.id.value));
      final local = await localQuery.getSingleOrNull();
      if (local == null) {
        await _database.into(_database.eyeBreaks).insert(remote);
      } else {
        final remoteUpdatedAt = DateTime.parse(remote.updatedAt.value);
        final localUpdatedAt = DateTime.parse(local.updatedAt);
        // Timestamp plus device ID gives every update a deterministic LWW order.
        final timestampOrder = remoteUpdatedAt.compareTo(localUpdatedAt);
        final remoteWins =
            timestampOrder > 0 ||
            (timestampOrder == 0 &&
                remote.deviceId.value.compareTo(local.deviceId) > 0);
        if (remoteWins) {
          await (_database.update(
            _database.eyeBreaks,
          )..where((row) => row.id.equals(local.id))).write(
            EyeBreaksCompanion(
              deviceId: Value(remote.deviceId.value),
              type: Value(remote.type.value),
              status: Value(remote.status.value),
              startedAt: Value(remote.startedAt.value),
              durationS: Value(remote.durationS.value),
              updatedAt: Value(remote.updatedAt.value),
              deleted: Value(remote.deleted.value),
              dirty: const Value(false),
            ),
          );
        }
      }
    }

    _lastCursor = cursor;
    await _writeMeta(_lastCursorKey, '$_lastCursor');
  }
}
