import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'db.g.dart';

class EyeBreaks extends Table {
  TextColumn get id => text()();

  TextColumn get deviceId => text()();

  TextColumn get type => text().withDefault(const Constant('eye_break'))();

  TextColumn get status => text().customConstraint(
        "NOT NULL CHECK (status IN ('taken', 'snoozed', 'skipped'))",
      )();

  TextColumn get startedAt => text()();

  IntColumn get durationS => integer()();

  TextColumn get updatedAt => text()();

  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

class SyncMeta extends Table {
  TextColumn get key => text()();

  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [EyeBreaks, SyncMeta])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File(p.join(directory.path, 'eyed_local.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
