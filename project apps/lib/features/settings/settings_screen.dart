import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/prayer_calc.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';
import '../../data/app_database.dart';
import '../../platform/alarm_channel.dart';
import '../../services/alarm_planner.dart';
import '../../services/ops.dart';
import '../setup/setup_wizard.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Widget _dd(String label, int value, List<int> opts, String Function(int) fmt, ValueChanged<int> onChanged) {
    final list = {...opts, value}.toList()..sort((a, b) => a == 0 ? 1 : (b == 0 ? -1 : a.compareTo(b)));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<int>(
        value: value,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        items: [for (final o in list) DropdownMenuItem(value: o, child: Text(fmt(o)))],
        onChanged: (v) => onChanged(v ?? value),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    final s = ref.watch(settingsProvider).valueOrNull;
    final ps = ref.watch(prayerSettingsProvider).valueOrNull ?? const <PrayerSetting>[];
    if (s == null) return const Center(child: CircularProgressIndicator());
    final db = ref.read(databaseProvider);
    Future<void> save(UserSettingsCompanion c, {bool replan = false}) => Ops.saveSettings(db, c, replan: replan);
    final pre = ps.isEmpty ? 0 : ps.first.preReminderMin;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 130),
        children: [
          Text('Settings', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          ValueTile(
            label: 'Location and prayer setup',
            value: s.locationName.length > 18 ? '${s.locationName.substring(0, 18)}...' : s.locationName,
            icon: Icons.location_on_rounded,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SetupWizard(rerun: true))),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text('${kPrayerMethods[s.calcMethod]?.label}, Asr ${s.asrMethod}',
                style: TextStyle(color: p.muted, fontSize: 12)),
          ),
          const Text('Theme', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'dark', label: Text('Dark')),
              ButtonSegment(value: 'light', label: Text('Light')),
              ButtonSegment(value: 'system', label: Text('System')),
            ],
            selected: {s.themeMode},
            onSelectionChanged: (v) => save(UserSettingsCompanion(themeMode: Value(v.first))),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('24-hour clock'),
            value: s.use24h,
            onChanged: (v) => save(UserSettingsCompanion(use24h: Value(v))),
          ),
          const Divider(),
          const SizedBox(height: 8),
          _dd('Repeat alarm every', s.repeatIntervalMin, const [1, 3, 5, 10], (v) => '$v min',
              (v) => save(UserSettingsCompanion(repeatIntervalMin: Value(v)), replan: true)),
          _dd('Maximum repeats', s.repeatCount, const [3, 5, 10, 0], (v) => v == 0 ? 'Unlimited' : '$v',
              (v) => save(UserSettingsCompanion(repeatCount: Value(v)), replan: true)),
          _dd('Snooze for', s.snoozeMinutes, const [5, 10, 15], (v) => '$v min',
              (v) => save(UserSettingsCompanion(snoozeMinutes: Value(v)), replan: true)),
          _dd('Pre-prayer reminder', pre, const [0, 5, 10, 15], (v) => v == 0 ? 'Off' : '$v min before',
              (v) => Ops.setPreReminder(db, v)),
          _dd('Sleep goal (minimum)', s.sleepGoalHours, const [6, 7, 8, 9], (v) => '$v hours',
              (v) => save(UserSettingsCompanion(sleepGoalHours: Value(v)))),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Vibration'),
            value: s.vibrate,
            onChanged: (v) => save(UserSettingsCompanion(vibrate: Value(v), prayerVibrate: Value(v)), replan: true),
          ),
          const Divider(),
          const Text('Prayer alarms', style: TextStyle(fontWeight: FontWeight.w700)),
          for (final pr in ps)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(kPrayerEn[pr.prayer] ?? pr.prayer),
              value: pr.alarmEnabled,
              onChanged: (v) => Ops.setPrayerAlarm(db, pr.id, v),
            ),
          const Divider(),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  await AlarmPlanner.rebuild(db);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Alarms rebuilt.')));
                  }
                },
                child: const Text('Rebuild alarms'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(onPressed: () => NativeAlarm.scheduleTest(seconds: 10), child: const Text('Test alarm')),
            ),
          ]),
          const SizedBox(height: 10),
          Text('Backup, export and reset come in the next update.', style: TextStyle(color: p.muted, fontSize: 12)),
        ],
      ),
    );
  }
}
