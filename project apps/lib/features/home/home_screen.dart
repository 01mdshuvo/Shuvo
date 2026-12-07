import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/app_theme.dart';
import '../../core/conflicts.dart';
import '../../core/prayer_calc.dart';
import '../../core/providers.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../data/app_database.dart';
import '../../platform/alarm_channel.dart';
import '../../services/app_sync.dart';
import '../../services/ops.dart';
import '../../services/schedule_view.dart';
import '../schedule/routine_editor.dart';
import '../setup/setup_wizard.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
  List<Map<String, dynamic>> _ringing = [];
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _checkRinging());
    _checkRinging();
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(engineStatusProvider);
      _checkRinging();
    }
  }

  Future<void> _checkRinging() async {
    try {
      final r = await NativeAlarm.ringing();
      final same = r.length == _ringing.length &&
          (r.isEmpty || r.first['id'] == _ringing.first['id']);
      if (mounted && !same) setState(() => _ringing = r);
    } catch (_) {}
  }

  Future<void> _ringAction(String action) async {
    if (_ringing.isEmpty) return;
    await NativeAlarm.action((_ringing.first['id'] as num).toInt(), action);
    await AppSync.syncHistory(ref.read(databaseProvider));
    await _checkRinging();
  }

  String _greeting(int h) => h < 12 ? 'Good Morning' : (h < 17 ? 'Good Afternoon' : 'Good Evening');

  Future<void> _test() async {
    await Permission.notification.request();
    await NativeAlarm.scheduleTest(seconds: 10);
    ref.invalidate(engineStatusProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('১০ সেকেন্ড পরে বাজবে। স্ক্রিন লক করে অপেক্ষা করুন।')));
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
    final comp = compMap(ref.watch(completionsProvider(ymd(today))).valueOrNull ?? const []);
    final items = buildDay(today, routines, ps, s);
    final stats = dayStats(items, today, now, comp);
    final upcoming = items
        .where((i) => i.tracked && statusOf(i, today, now, comp) == ItemStatus.upcoming)
        .take(4)
        .toList();
    final slots = [
      for (final r in routines)
        if (r.isActive && r.skipDate != ymd(today))
          Slot(
              id: r.id, name: r.name, start: r.startMinutes, end: r.endMinutes, mask: r.repeatDays,
              onDate: r.onDate, background: r.isBackground, office: r.category == 'office'),
    ];
    final conflicts = findConflicts(
      day: today,
      slots: slots,
      prayerTimes: prayersFor(s, ps, today).map,
      prayerAtOffice: s.prayerAtOffice,
      use24h: s.use24h,
    );
    final sleepMin = ((s.wakeMinutes - s.sleepMinutes) % 1440 + 1440) % 1440;
    final sleepLow = sleepMin < s.sleepGoalHours * 60;
    final head = Theme.of(context)
        .textTheme
        .displaySmall
        ?.copyWith(fontWeight: FontWeight.w800, height: 1.1, letterSpacing: -0.5);
    final title = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 130),
        children: [
          Text('${_greeting(now.hour)}${s.userName.isEmpty ? '' : ', ${s.userName}'}',
              style: TextStyle(color: p.muted, fontSize: 15)),
          const SizedBox(height: 6),
          Text.rich(TextSpan(style: head, children: [
            const TextSpan(text: "Let's Build\n"),
            TextSpan(text: 'Momentum', style: TextStyle(color: p.accent)),
            const TextSpan(text: ' Today'),
          ])),
          const SizedBox(height: 16),
          if (_ringing.isNotEmpty) ...[
            _RingCard(
              title: '${_ringing.first['title']}',
              onStop: () => _ringAction('stop'),
              onSnooze: () => _ringAction('snooze'),
              onDone: () => _ringAction('done'),
            ),
            const SizedBox(height: 14),
          ],
          _ClockCard(use24h: s.use24h),
          const SizedBox(height: 14),
          _NextPrayerCard(
            s: s,
            ps: ps,
            comp: comp,
            onToggle: (pr) => Ops.toggleDone(db, 'prayer', pr.id, today, comp['prayer:${pr.id}'] == null),
          ),
          const SizedBox(height: 14),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text("Today's progress", style: title)),
                Text('${(stats.percent * 100).round()}%',
                    style: TextStyle(color: p.accent, fontSize: 22, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                    value: stats.percent, minHeight: 12, backgroundColor: p.outline, color: p.accent),
              ),
              const SizedBox(height: 12),
              Row(children: [
                _stat('Completed', stats.done, p.accent),
                _stat('Pending', stats.pending, p.text),
                _stat('Missed', stats.missed, AppColors.danger),
              ]),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const RoutineEditor())),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Quick add routine'),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Up next', style: title),
              const SizedBox(height: 6),
              if (upcoming.isEmpty) Text('Nothing left for today.', style: TextStyle(color: p.muted)),
              for (final it in upcoming)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(it.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(fmtMin(it.start, use24h: s.use24h), style: TextStyle(color: p.muted)),
                  trailing: IconButton(
                    icon: Icon(Icons.check_circle_outline_rounded, color: p.accent),
                    onPressed: () => Ops.toggleDone(db, it.type, it.id, today, true),
                  ),
                ),
            ]),
          ),
          if (conflicts.isNotEmpty) ...[
            const SizedBox(height: 14),
            AppCard(
              color: const Color(0x26FF5A5F),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.warning_amber_rounded, color: AppColors.danger),
                  const SizedBox(width: 8),
                  Text('Schedule conflicts', style: title),
                ]),
                for (final c in conflicts.take(4))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(c.text),
                    trailing: TextButton(
                      child: const Text('Adjust'),
                      onPressed: () {
                        final r = routines.where((x) => x.id == c.routineId).toList();
                        if (r.isNotEmpty) {
                          Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => RoutineEditor(routine: r.first)));
                        }
                      },
                    ),
                  ),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          AppCard(
            child: Row(children: [
              Icon(sleepLow ? Icons.warning_amber_rounded : Icons.bedtime_rounded,
                  color: sleepLow ? AppColors.danger : p.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Sleep ${fmtMin(s.sleepMinutes, use24h: s.use24h)}  to  wake ${fmtMin(s.wakeMinutes, use24h: s.use24h)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    sleepLow
                        ? '${fmtDur(sleepMin)} is below your ${s.sleepGoalHours}h goal'
                        : '${fmtDur(sleepMin)} of sleep, goal ${s.sleepGoalHours}h met',
                    style: TextStyle(color: sleepLow ? AppColors.danger : p.muted),
                  ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          _engineCard(p, title),
        ],
      ),
    );
  }

  Widget _stat(String label, int n, Color c) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$n', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c)),
          Text(label, style: TextStyle(color: Palette.of(context).muted, fontSize: 12)),
        ]),
      );

  Widget _engineCard(Palette p, TextStyle? title) {
    final status = ref.watch(engineStatusProvider);
    final use24 = ref.watch(settingsProvider).valueOrNull?.use24h ?? false;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.alarm_on_rounded, color: p.accent),
          const SizedBox(width: 10),
          Text('Alarm engine', style: title),
        ]),
        const SizedBox(height: 8),
        status.when(
          loading: () => const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator()),
          error: (e, _) => Text('Native engine error: $e', style: const TextStyle(color: AppColors.danger)),
          data: (m) {
            final next = m['nextAlarmAt'];
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              StatusRow(label: 'Notifications', ok: m['notificationsEnabled'] == true, fixLabel: 'Enable',
                  onFix: () async {
                    final r = await Permission.notification.request();
                    if (r.isPermanentlyDenied) await NativeAlarm.openNotificationSettings();
                    ref.invalidate(engineStatusProvider);
                  }),
              StatusRow(label: 'Exact alarms', ok: m['canExact'] == true, fixLabel: 'Allow',
                  onFix: () => NativeAlarm.openExactAlarmSettings()),
              StatusRow(label: 'Battery unrestricted', ok: m['ignoringBattery'] == true, fixLabel: 'Fix',
                  onFix: () => NativeAlarm.openBatterySettings()),
              StatusRow(label: 'Lock-screen alerts', ok: m['fullScreenIntent'] == true, fixLabel: 'Open',
                  onFix: () => NativeAlarm.openNotificationSettings()),
              const SizedBox(height: 6),
              Text(
                next == null
                    ? 'No alarm queued'
                    : 'Next alarm: ${m['nextAlarmTitle']}, ${DateFormat(use24 ? 'EEE HH:mm' : 'EEE hh:mm a').format(DateTime.fromMillisecondsSinceEpoch((next as num).toInt()))}   Queued: ${m['pendingCount']}',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
            ]);
          },
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton(onPressed: _test, child: const Text('Test alarm (10 sec)')),
          ),
          const SizedBox(width: 10),
          OutlinedButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SetupWizard(rerun: true))),
            child: const Text('Setup'),
          ),
        ]),
      ]),
    );
  }
}

class _RingCard extends StatelessWidget {
  final String title;
  final VoidCallback onStop, onSnooze, onDone;
  const _RingCard({required this.title, required this.onStop, required this.onSnooze, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.danger, borderRadius: BorderRadius.circular(26)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Ringing now', style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 4),
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
              child: OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white)),
                  onPressed: onStop,
                  child: const Text('Stop'))),
          const SizedBox(width: 8),
          Expanded(
              child: OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white)),
                  onPressed: onSnooze,
                  child: const Text('Snooze'))),
          const SizedBox(width: 8),
          Expanded(
              child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                  onPressed: onDone,
                  child: const Text('Completed'))),
        ]),
      ]),
    );
  }
}

class _NextPrayerCard extends StatefulWidget {
  final UserSetting s;
  final List<PrayerSetting> ps;
  final Map<String, CompletionEntry> comp;
  final void Function(PrayerSetting) onToggle;
  const _NextPrayerCard({required this.s, required this.ps, required this.comp, required this.onToggle});

  @override
  State<_NextPrayerCard> createState() => _NextPrayerCardState();
}

class _NextPrayerCardState extends State<_NextPrayerCard> {
  late Timer _t;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final next = nextPrayer(s, widget.ps, _now);
    final left = next.time.difference(_now);
    final today = prayersFor(s, widget.ps, DateTime(_now.year, _now.month, _now.day));
    const ink = AppColors.onLime;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE2FB88), Color(0xFFBFEB2E)],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Next prayer', style: TextStyle(color: ink)),
        const SizedBox(height: 2),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(kPrayerEn[next.name] ?? next.name,
              style: const TextStyle(color: ink, fontSize: 30, fontWeight: FontWeight.w800)),
          const SizedBox(width: 10),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(fmtTime(next.time, use24h: s.use24h),
                style: const TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 6),
        Text('${_two(left.inHours)}:${_two(left.inMinutes % 60)}:${_two(left.inSeconds % 60)}',
            style: const TextStyle(color: ink, fontSize: 46, fontWeight: FontWeight.w800, height: 1.05)),
        const SizedBox(height: 14),
        Row(children: [
          for (final pr in widget.ps)
            Expanded(
              child: GestureDetector(
                onTap: () => widget.onToggle(pr),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: widget.comp['prayer:${pr.id}'] != null ? ink : const Color(0x26000000),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(children: [
                    Text((kPrayerEn[pr.prayer] ?? pr.prayer).substring(0, 3),
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: widget.comp['prayer:${pr.id}'] != null ? AppColors.lime : ink)),
                    const SizedBox(height: 2),
                    Text(fmtTime(today.of(pr.prayer), use24h: true),
                        style: TextStyle(
                            fontSize: 11,
                            color: widget.comp['prayer:${pr.id}'] != null ? AppColors.lime : ink)),
                  ]),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 6),
        const Text('Tap a prayer to mark it as prayed', style: TextStyle(color: ink, fontSize: 11)),
      ]),
    );
  }
}

class _ClockCard extends StatefulWidget {
  final bool use24h;
  const _ClockCard({required this.use24h});

  @override
  State<_ClockCard> createState() => _ClockCardState();
}

class _ClockCardState extends State<_ClockCard> {
  late Timer _t;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return AppCard(
      color: p.cardHigh,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(DateFormat(widget.use24h ? 'HH:mm' : 'hh:mm').format(_now),
                style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w800, height: 1)),
            const SizedBox(width: 8),
            Text(DateFormat('ss').format(_now),
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: p.accent)),
            if (!widget.use24h) ...[
              const SizedBox(width: 6),
              Text(DateFormat('a').format(_now), style: TextStyle(fontSize: 16, color: p.muted)),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Text(DateFormat('EEEE, d MMMM yyyy').format(_now), style: TextStyle(color: p.muted)),
      ]),
    );
  }
}
