import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/conflicts.dart';
import '../../core/providers.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../data/app_database.dart';
import '../../data/enums.dart';
import '../../services/ops.dart';
import '../../services/schedule_view.dart';

class RoutineEditor extends ConsumerStatefulWidget {
  final Routine? routine;
  final DateTime? onDate;
  const RoutineEditor({super.key, this.routine, this.onDate});

  @override
  ConsumerState<RoutineEditor> createState() => _RoutineEditorState();
}

class _RoutineEditorState extends ConsumerState<RoutineEditor> {
  late final TextEditingController _name, _desc, _msg;
  late String _cat;
  late int _start, _mask, _interval, _count;
  int? _end;
  DateTime? _onDate;
  late bool _alarm, _vibrate, _active, _bg;

  @override
  void initState() {
    super.initState();
    final r = widget.routine;
    final st = ref.read(settingsProvider).valueOrNull;
    _name = TextEditingController(text: r?.name ?? '');
    _desc = TextEditingController(text: r?.description ?? '');
    _msg = TextEditingController(text: r?.customMessage ?? '');
    _cat = r?.category ?? 'personal';
    _start = r?.startMinutes ?? (((DateTime.now().hour + 1) % 24) * 60);
    _end = r?.endMinutes;
    _mask = r?.repeatDays ?? kAllDays;
    _onDate = r != null ? r.onDate : widget.onDate;
    _alarm = r?.alarmEnabled ?? true;
    _vibrate = r?.vibrate ?? true;
    _active = r?.isActive ?? true;
    _bg = r?.isBackground ?? false;
    _interval = r?.repeatIntervalMin ?? st?.repeatIntervalMin ?? 5;
    _count = r?.repeatCount ?? st?.repeatCount ?? 5;
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _msg.dispose();
    super.dispose();
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  String _typeFor(String c) =>
      const {'gym': 'gym', 'business': 'business', 'sleep': 'sleep', 'prayer': 'prayer'}[c] ?? 'generic';

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return _toast('Give the routine a name.');
    if (_end != null && _end! <= _start) return _toast('End time must be after the start time.');
    if (_onDate == null && _mask == 0) return _toast('Pick at least one day.');
    final msg = _msg.text.trim();
    final c = RoutinesCompanion(
      name: Value(name),
      description: Value(_desc.text.trim()),
      category: Value(_cat),
      alertType: Value(widget.routine?.alertType ?? _typeFor(_cat)),
      customMessage: Value<String?>(msg.isEmpty ? null : msg),
      startMinutes: Value(_start),
      endMinutes: Value<int?>(_end),
      repeatDays: Value(_mask),
      onDate: Value<DateTime?>(_onDate),
      alarmEnabled: Value(_alarm),
      repeatIntervalMin: Value(_interval),
      repeatCount: Value(_count),
      vibrate: Value(_vibrate),
      isActive: Value(_active),
      isBackground: Value(_bg),
    );
    final db = ref.read(databaseProvider);
    if (widget.routine == null) {
      await Ops.insertRoutine(db, c);
    } else {
      await Ops.updateRoutine(db, widget.routine!.id, c);
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete routine?'),
        content: Text('"${widget.routine!.name}" and its future alarms will be removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await Ops.deleteRoutine(ref.read(databaseProvider), widget.routine!.id);
    if (mounted) Navigator.of(context).pop();
  }

  Widget _dd(String label, int value, List<int> opts, String Function(int) fmt, ValueChanged<int> onChanged) {
    final list = {...opts, value}.toList()
      ..sort((a, b) => a == 0 ? 1 : (b == 0 ? -1 : a.compareTo(b)));
    return DropdownButtonFormField<int>(
      value: value,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: [for (final o in list) DropdownMenuItem(value: o, child: Text(fmt(o)))],
      onChanged: (v) => setState(() => onChanged(v ?? value)),
    );
  }

  List<String> _conflicts(UserSetting s, List<Routine> routines, List<PrayerSetting> ps) {
    final draft = Slot(
        id: -1, name: _name.text.trim().isEmpty ? 'This routine' : _name.text.trim(),
        start: _start, end: _end, mask: _mask, onDate: _onDate, background: _bg, office: _cat == 'office');
    final slots = [
      for (final r in routines)
        if (r.isActive && r.id != widget.routine?.id) slotOfRoutine(r),
      draft,
    ];
    final out = <String>{};
    final now = DateTime.now();
    for (var i = 0; i < 7; i++) {
      final d = DateTime(now.year, now.month, now.day + i);
      if (!draft.appliesOn(d)) continue;
      for (final c in findConflicts(
          day: d, slots: slots, prayerTimes: prayersFor(s, ps, d).map,
          prayerAtOffice: s.prayerAtOffice, use24h: s.use24h, onlyFor: -1)) {
        out.add(c.text);
      }
    }
    return out.toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = ref.watch(settingsProvider).valueOrNull;
    final routines = ref.watch(routinesProvider).valueOrNull ?? const <Routine>[];
    final ps = ref.watch(prayerSettingsProvider).valueOrNull ?? const <PrayerSetting>[];
    final use24 = s?.use24h ?? false;
    final conflicts = s == null ? const <String>[] : _conflicts(s, routines, ps);
    final isNew = widget.routine == null;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(isNew ? 'New routine' : 'Edit routine'),
        actions: [
          if (!isNew) ...[
            IconButton(
              tooltip: 'Duplicate',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () async {
                await Ops.duplicateRoutine(ref.read(databaseProvider), widget.routine!);
                if (mounted) Navigator.of(context).pop();
              },
            ),
            IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
          ],
        ],
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _desc,
            decoration: const InputDecoration(labelText: 'Description (optional)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          const Text('Category', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in RoutineCategory.values)
              ChoiceChip(
                avatar: Icon(categoryIcon(c.name), size: 16),
                label: Text(categoryLabel(c.name)),
                selected: _cat == c.name,
                onSelected: (_) => setState(() => _cat = c.name),
              ),
          ]),
          const SizedBox(height: 16),
          ValueTile(
              label: 'Start time', value: fmtMin(_start, use24h: use24), icon: Icons.schedule_rounded,
              onTap: () async {
                final m = await pickMinutes(context, _start);
                if (m != null) setState(() => _start = m);
              }),
          ValueTile(
              label: 'End time (optional)', value: _end == null ? 'None' : fmtMin(_end!, use24h: use24),
              icon: Icons.timer_off_outlined,
              onTap: () async {
                final m = await pickMinutes(context, _end ?? (_start + 30));
                if (m != null) setState(() => _end = m);
              }),
          if (_end != null)
            Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => setState(() => _end = null), child: const Text('Clear end time'))),
          if (conflicts.isNotEmpty) ...[
            const SizedBox(height: 6),
            AppCard(
              color: const Color(0x26FF5A5F),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Icon(Icons.warning_amber_rounded, color: AppColors.danger),
                  SizedBox(width: 8),
                  Text('Schedule conflict', style: TextStyle(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 6),
                for (final c in conflicts.take(4)) Text(c),
                const SizedBox(height: 6),
                Text('You can still save. Change the time to resolve it.', style: TextStyle(color: p.muted, fontSize: 12)),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          const Text('Repeat', style: TextStyle(fontWeight: FontWeight.w700)),
          Wrap(spacing: 6, children: [
            TextButton(onPressed: () => setState(() => _mask = 127), child: const Text('Every day')),
            TextButton(onPressed: () => setState(() => _mask = 31), child: const Text('Mon to Fri')),
            TextButton(onPressed: () => setState(() => _mask = 79), child: const Text('Sun to Thu')),
          ]),
          Wrap(spacing: 8, children: [
            for (var i = 0; i < 7; i++)
              FilterChip(
                label: Text(kWeekdayShort[i]),
                selected: ((_mask >> i) & 1) == 1,
                onSelected: (v) => setState(() => _mask = v ? (_mask | (1 << i)) : (_mask & ~(1 << i))),
              ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Only on one date'),
            subtitle: Text(_onDate == null ? 'Off, follows the days above' : ymd(_onDate!)),
            value: _onDate != null,
            onChanged: (v) async {
              if (!v) return setState(() => _onDate = null);
              final d = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now(),
                  firstDate: DateTime.now().subtract(const Duration(days: 1)),
                  lastDate: DateTime.now().add(const Duration(days: 365)));
              if (d != null) setState(() => _onDate = d);
            },
          ),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Alarm'),
            value: _alarm,
            onChanged: (v) => setState(() => _alarm = v),
          ),
          if (_alarm) ...[
            Row(children: [
              Expanded(child: _dd('Repeat every', _interval, const [1, 3, 5, 10], (v) => '$v min', (v) => _interval = v)),
              const SizedBox(width: 10),
              Expanded(child: _dd('Max repeats', _count, const [3, 5, 10, 0], (v) => v == 0 ? 'Unlimited' : '$v', (v) => _count = v)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Vibration'),
              value: _vibrate,
              onChanged: (v) => setState(() => _vibrate = v),
            ),
            TextField(
              controller: _msg,
              decoration: const InputDecoration(
                  labelText: 'Alarm message (optional)', border: OutlineInputBorder()),
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Active'),
            subtitle: const Text('Turn off to pause this routine'),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Background item'),
            subtitle: const Text('Like office hours: other things can happen inside it, not counted in progress'),
            value: _bg,
            onChanged: (v) => setState(() => _bg = v),
          ),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: const Text('Save'))),
        ]),
      ),
    );
  }
}
