import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'seed.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  UserSettings,
  Routines,
  PrayerSettings,
  PrayerTimeRows,
  Alarms,
  Tasks,
  FoodReminders,
  WaterReminders,
  GymRecords,
  SleepRecords,
  CompletionHistory,
  AlarmHistory,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_open());

  /// Bump this when a table changes and add a step in [onUpgrade].
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await seedDefaults(this);
        },
        onUpgrade: (m, from, to) async {
          // Additive migrations only. User data and settings are never dropped or overwritten.
          if (from < 2) {
            await m.addColumn(userSettings, userSettings.setupDone);
            await m.addColumn(userSettings, userSettings.officeStartMinutes);
            await m.addColumn(userSettings, userSettings.officeEndMinutes);
            await m.addColumn(userSettings, userSettings.travelMinutes);
            await m.addColumn(userSettings, userSettings.prayerAtOffice);
            await m.addColumn(routines, routines.systemKey);
            await m.addColumn(routines, routines.isBackground);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}

LazyDatabase _open() => LazyDatabase(() async {
      final dir = await getApplicationDocumentsDirectory();
      return NativeDatabase.createInBackground(File(p.join(dir.path, 'lifepilot.sqlite')));
    });
