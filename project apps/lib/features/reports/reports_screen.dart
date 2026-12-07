import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/providers.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../services/schedule_view.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  bool _weekly = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = ref.watch(settingsProvider).valueOrNull;
    final routines = ref.watch(routinesProvider).valueOrNull;
    final ps = ref.watch(prayerSettingsProvider).valueOrNull;
    ref.watch(minuteProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = _weekly ? 7 : 1;
    final from = DateTime(today.year, today.month, today.day - (days - 1));
    final comps = ref.watch(completionsSinceProvider(ymd(from))).valueOrNull;
    if (s == null || routines == null || ps == null || comps == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final perDay = <DateTime, DayStats>{};
    final missedByName = <String, int>{};
    for (var i = 0; i < days; i++) {
      final d = DateTime(from.year, from.month, from.day + i);
      final c = compMap(comps.where((e) => e.date == ymd(d)).toList());
      final items = buildDay(d, routines, ps, s);
      perDay[d] = dayStats(items, d, now, c);
      for (final it in items) {
        if (it.tracked && statusOf(it, d, now, c) == ItemStatus.missed) {
          missedByName[it.title] = (missedByName[it.title] ?? 0) + 1;
        }
      }
    }
    final total = perDay.values.fold<int>(0, (a, b) => a + b.total);
    final done = perDay.values.fold<int>(0, (a, b) => a + b.done);
    final missed = perDay.values.fold<int>(0, (a, b) => a + b.missed);
    final prayers = perDay.values.fold<int>(0, (a, b) => a + b.prayersDone);
    final gymDays = perDay.values.where((x) => x.gymDone > 0).length;
    final pct = total == 0 ? 0.0 : done / total;
    final sleepMin = ((s.wakeMinutes - s.sleepMinutes) % 1440 + 1440) % 1440;
    final sleepLow = sleepMin < s.sleepGoalHours * 60;
    final topMissed = missedByName.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 130),
        children: [
          Text('Reports', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Daily')),
              ButtonSegment(value: true, label: Text('Weekly')),
            ],
            selected: {_weekly},
            onSelectionChanged: (v) => setState(() => _weekly = v.first),
          ),
          const SizedBox(height: 14),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_weekly ? 'Last 7 days' : 'Today', style: TextStyle(color: p.muted)),
              const SizedBox(height: 4),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${(pct * 100).round()}%',
                    style: TextStyle(fontSize: 48, fontWeight: FontWeight.w800, color: p.accent, height: 1)),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('routines completed ($done of $total)', style: TextStyle(color: p.muted)),
                ),
              ]),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: pct, minHeight: 12, backgroundColor: p.outline, color: p.accent),
              ),
            ]),
          ),
          if (_weekly) ...[
            const SizedBox(height: 14),
            AppCard(
              child: SizedBox(
                height: 150,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final e in perDay.entries)
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        Text('${(e.value.percent * 100).round()}', style: TextStyle(fontSize: 11, color: p.muted)),
                        const SizedBox(height: 4),
                        Container(
                          height: 8 + 90 * e.value.percent,
                          margin: const EdgeInsets.symmetric(horizontal: 5),
                          decoration: BoxDecoration(
                            color: e.value.percent >= 0.7 ? AppColors.lime : p.accent.withAlpha(110),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(kWeekdayShort[e.key.weekday - 1], style: TextStyle(fontSize: 11, color: p.muted)),
                      ]),
                    ),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(children: [
            _tile(p, Icons.mosque_rounded, 'Prayers', '$prayers / ${5 * days}'),
            const SizedBox(width: 10),
            _tile(p, Icons.fitness_center_rounded, 'Gym', _weekly ? '$gymDays / 7 days' : (gymDays > 0 ? 'Done' : 'Not yet')),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _tile(p, Icons.error_outline_rounded, 'Missed', '$missed', color: missed > 0 ? AppColors.danger : null),
            const SizedBox(width: 10),
            _tile(p, sleepLow ? Icons.warning_amber_rounded : Icons.bedtime_rounded, 'Planned sleep', fmtDur(sleepMin),
                color: sleepLow ? AppColors.danger : null),
          ]),
          if (sleepLow) ...[
            const SizedBox(height: 10),
            AppCard(
              color: const Color(0x26FF5A5F),
              child: Text(
                  'Insufficient sleep: ${fmtMin(s.sleepMinutes, use24h: s.use24h)} to ${fmtMin(s.wakeMinutes, use24h: s.use24h)} is ${fmtDur(sleepMin)}, below your ${s.sleepGoalHours}h goal.'),
            ),
          ],
          if (topMissed.isNotEmpty) ...[
            const SizedBox(height: 14),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Most missed', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                for (final e in topMissed.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text(e.key)),
                      Text('${e.value}x', style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
                    ]),
                  ),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          Text(
              'Sleep shows your planned sleep from the wake-up and sleep-target times. Logging real sleep comes in the next update.',
              style: TextStyle(color: p.muted, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _tile(Palette p, IconData icon, String label, String value, {Color? color}) => Expanded(
        child: AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color ?? p.accent),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
            Text(label, style: TextStyle(color: p.muted, fontSize: 12)),
          ]),
        ),
      );
}
