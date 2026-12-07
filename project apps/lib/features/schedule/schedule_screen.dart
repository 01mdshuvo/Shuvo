import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/app_theme.dart';
import '../../core/conflicts.dart';
import '../../core/providers.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../data/app_database.dart';
import '../../data/enums.dart';
import '../../services/ops.dart';
import '../../services/schedule_view.dart';
import 'routine_editor.dart';

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  static const _span = 21, _back = 7;
  late DateTime _day;
  final _scroll = ScrollController(initialScrollOffset: _back * 62.0 - 120);

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _day = DateTime(n.year, n.month, n.day);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _openEditor([Routine? r]) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => RoutineEditor(routine: r, onDate: r == null ? _newDate() : null)));

  DateTime? _newDate() {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    return _day == today ? null : _day; // other day picked: create it for that date only
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = ref.watch(settingsProvider).valueOrNull;
    final routines = ref.watch(routinesProvider).valueOrNull;
    final ps = ref.watch(prayerSettingsProvider).valueOrNull;
    ref.watch(minuteProvider);
    if (s == null || routines == null || ps == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final db = ref.read(databaseProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final comp = compMap(ref.watch(completionsProvider(ymd(_day))).valueOrNull ?? const []);
    final items = buildDay(_day, routines, ps, s);
    final conflicts = findConflicts(
      day: _day,
      slots: [
        for (final r in routines)
          if (r.isActive && r.skipDate != ymd(_day)) slotOfRoutine(r)
      ],
      prayerTimes: prayersFor(s, ps, _day).map,
      prayerAtOffice: s.prayerAtOffice,
      use24h: s.use24h,
    );

    return SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Schedule',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text(DateFormat('EEEE, d MMMM').format(_day), style: TextStyle(color: p.muted)),
              ]),
            ),
            FilledButton.icon(
                onPressed: () => _openEditor(), icon: const Icon(Icons.add_rounded), label: const Text('Add')),
          ]),
        ),
        SizedBox(
          height: 74,
          child: ListView.builder(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: _span,
            itemBuilder: (_, i) {
              final d = DateTime(today.year, today.month, today.day + i - _back);
              final sel = d == _day;
              return GestureDetector(
                onTap: () => setState(() => _day = d),
                child: Container(
                  width: 54,
                  margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  decoration: BoxDecoration(
                    color: sel ? AppColors.lime : p.card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: sel ? AppColors.lime : p.outline),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(kWeekdayShort[d.weekday - 1],
                        style: TextStyle(fontSize: 11, color: sel ? AppColors.onLime : p.muted)),
                    const SizedBox(height: 2),
                    Text('${d.day}',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800, color: sel ? AppColors.onLime : p.text)),
                  ]),
                ),
              );
            },
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 130),
            children: [
              if (conflicts.isNotEmpty)
                AppCard(
                  color: const Color(0x26FF5A5F),
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Row(children: [
                      Icon(Icons.warning_amber_rounded, color: AppColors.danger),
                      SizedBox(width: 8),
                      Text('Conflicts', style: TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                    for (final c in conflicts.take(5))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(c.text, style: const TextStyle(fontSize: 13)),
                        trailing: TextButton(
                          child: const Text('Adjust'),
                          onPressed: () {
                            final r = routines.where((x) => x.id == c.routineId).toList();
                            if (r.isNotEmpty) _openEditor(r.first);
                          },
                        ),
                      ),
                  ]),
                ),
              if (items.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text('Nothing scheduled.', style: TextStyle(color: p.muted))),
              for (final it in items) _tile(context, p, s, db, it, now, comp),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _tile(BuildContext context, Palette p, UserSetting s, AppDatabase db, DayItem it, DateTime now,
      Map<String, CompletionEntry> comp) {
    final st = statusOf(it, _day, now, comp);
    final done = st == ItemStatus.done;
    String note;
    Color noteColor = p.muted;
    if (it.paused) {
      note = 'Paused';
    } else if (st == ItemStatus.done) {
      note = 'Done';
      noteColor = p.accent;
    } else if (st == ItemStatus.skipped) {
      note = 'Skipped';
    } else if (st == ItemStatus.missed && it.tracked) {
      note = 'Missed';
      noteColor = AppColors.danger;
    } else {
      note = categoryLabel(it.category);
    }
    final r = it.routine;
    return Opacity(
      opacity: it.paused ? 0.5 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: it.isPrayer ? p.accent.withAlpha(120) : p.outline),
        ),
        child: Row(children: [
          SizedBox(
            width: 78,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fmtMin(it.start, use24h: s.use24h), style: const TextStyle(fontWeight: FontWeight.w800)),
              if (it.end != null) Text(fmtMin(it.end!, use24h: s.use24h), style: TextStyle(color: p.muted, fontSize: 11)),
            ]),
          ),
          Icon(categoryIcon(it.category), size: 18, color: p.accent),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: r == null ? null : () => _openEditor(r),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(it.title,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        decoration: done ? TextDecoration.lineThrough : null)),
                Text(note, style: TextStyle(color: noteColor, fontSize: 12)),
              ]),
            ),
          ),
          IconButton(
            tooltip: 'Alarm on/off',
            icon: Icon(it.alarmOn ? Icons.notifications_active_rounded : Icons.notifications_off_outlined,
                color: it.alarmOn ? p.accent : p.muted, size: 22),
            onPressed: () => it.isPrayer
                ? Ops.setPrayerAlarm(db, it.id, !it.alarmOn)
                : Ops.setRoutineAlarm(db, it.id, !it.alarmOn),
          ),
          if (it.tracked)
            IconButton(
              tooltip: 'Mark done',
              icon: Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  color: done ? p.accent : p.muted),
              onPressed: () => Ops.toggleDone(db, it.type, it.id, _day, !done),
            ),
          if (r != null)
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'edit':
                    _openEditor(r);
                    break;
                  case 'skip':
                    await Ops.skipToday(db, r.id, _day, st != ItemStatus.skipped);
                    break;
                  case 'pause':
                    await Ops.setPaused(db, r.id, r.isActive);
                    break;
                  case 'dup':
                    await Ops.duplicateRoutine(db, r);
                    break;
                  case 'del':
                    await Ops.deleteRoutine(db, r.id);
                    break;
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'skip', child: Text(st == ItemStatus.skipped ? 'Undo skip' : 'Skip this day')),
                PopupMenuItem(value: 'pause', child: Text(r.isActive ? 'Pause routine' : 'Resume routine')),
                const PopupMenuItem(value: 'dup', child: Text('Duplicate')),
                const PopupMenuItem(value: 'del', child: Text('Delete')),
              ],
            )
          else
            const SizedBox(width: 12),
        ]),
      ),
    );
  }
}
