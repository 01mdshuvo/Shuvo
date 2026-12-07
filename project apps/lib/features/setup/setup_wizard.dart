import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/app_theme.dart';
import '../../core/prayer_calc.dart';
import '../../core/providers.dart';
import '../../core/utils.dart';
import '../../core/widgets.dart';
import '../../data/app_database.dart';
import '../../data/seed.dart';
import '../../platform/alarm_channel.dart';
import '../../services/alarm_planner.dart';
import '../../services/ops.dart';
import '../../services/schedule_config.dart';
import '../../services/schedule_view.dart';

const _cities = <String, List<double>>{
  'Dhaka': [23.8103, 90.4125],
  'Chattogram': [22.3569, 91.7832],
  'Sylhet': [24.8949, 91.8687],
  'Rajshahi': [24.3745, 88.6042],
  'Khulna': [22.8456, 89.5403],
  'Barishal': [22.7010, 90.3535],
  'Rangpur': [25.7439, 89.2752],
  'Mymensingh': [24.7471, 90.4203],
  'Cumilla': [23.4607, 91.1809],
  "Cox's Bazar": [21.4272, 92.0058],
  'Gazipur': [23.9999, 90.4203],
  'Narayanganj': [23.6238, 90.5000],
};

class SetupWizard extends ConsumerStatefulWidget {
  final bool rerun;
  const SetupWizard({super.key, this.rerun = false});

  @override
  ConsumerState<SetupWizard> createState() => _SetupWizardState();
}

class _SetupWizardState extends ConsumerState<SetupWizard> with WidgetsBindingObserver {
  static const _titles = ['Welcome', 'Location', 'Prayer times', 'Daily schedule', 'Permissions', 'All set'];
  int _step = 0;
  bool _busy = false;
  UserSetting? _base; // settings before schedule edits, for diff-apply
  final _name = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();

  AppDatabase get _db => ref.read(databaseProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _db.select(_db.userSettings).getSingle().then((s) {
      if (!mounted) return;
      setState(() {
        _base = s;
        _name.text = s.userName;
        _lat.text = s.latitude.toString();
        _lng.text = s.longitude.toString();
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _name.dispose();
    _lat.dispose();
    _lng.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(engineStatusProvider);
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _save(UserSettingsCompanion c) => Ops.saveSettings(_db, c);

  Future<void> _next(UserSetting s) async {
    if (_step == 0) await _save(UserSettingsCompanion(userName: Value(_name.text.trim())));
    if (_step == 3 && _base != null) {
      final cur = await _db.select(_db.userSettings).getSingle();
      await applyScheduleConfig(_db, _base!, cur);
      _base = cur;
    }
    if (_step < _titles.length - 1) {
      setState(() => _step++);
    } else {
      await _save(const UserSettingsCompanion(setupDone: Value(true)));
      await AlarmPlanner.rebuild(_db);
      if (mounted && widget.rerun) Navigator.of(context).pop();
    }
  }

  Future<void> _detect() async {
    setState(() => _busy = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _toast('Location permission was not given. Choose your city below.');
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        _toast('Turn on GPS, or choose your city below.');
        return;
      }
      final p = await Geolocator.getCurrentPosition(timeLimit: const Duration(seconds: 25));
      await _save(UserSettingsCompanion(
        latitude: Value(p.latitude),
        longitude: Value(p.longitude),
        useGps: const Value(true),
        locationName: Value('Detected (${p.latitude.toStringAsFixed(2)}, ${p.longitude.toStringAsFixed(2)})'),
      ));
      _lat.text = p.latitude.toString();
      _lng.text = p.longitude.toString();
    } catch (e) {
      _toast('Could not get location. Choose your city below.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useCity(String name) async {
    final c = _cities[name]!;
    await _save(UserSettingsCompanion(
      latitude: Value(c[0]),
      longitude: Value(c[1]),
      locationName: Value('$name, Bangladesh'),
      useGps: const Value(false),
    ));
    _lat.text = c[0].toString();
    _lng.text = c[1].toString();
  }

  Future<void> _useCustom() async {
    final la = double.tryParse(_lat.text.trim());
    final lo = double.tryParse(_lng.text.trim());
    if (la == null || lo == null || la.abs() > 66 || lo.abs() > 180) {
      _toast('Enter valid latitude (-66 to 66) and longitude.');
      return;
    }
    await _save(UserSettingsCompanion(
      latitude: Value(la),
      longitude: Value(lo),
      locationName: Value('Custom (${la.toStringAsFixed(2)}, ${lo.toStringAsFixed(2)})'),
      useGps: const Value(false),
    ));
    _toast('Location saved.');
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = ref.watch(settingsProvider).valueOrNull;
    final ps = ref.watch(prayerSettingsProvider).valueOrNull ?? const <PrayerSetting>[];
    return Scaffold(
      body: GlowBackground(
        child: SafeArea(
          child: s == null
              ? const Center(child: CircularProgressIndicator())
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                    child: Row(children: [
                      for (var i = 0; i < _titles.length; i++)
                        Expanded(
                          child: Container(
                            height: 4,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: i <= _step ? p.accent : p.outline,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Step ${_step + 1} of ${_titles.length}  ${_titles[_step]}',
                          style: TextStyle(color: p.muted)),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                      children: [_body(s, ps, p)],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Row(children: [
                      if (_step > 0 || widget.rerun)
                        OutlinedButton(
                          onPressed: () {
                            if (_step > 0) {
                              setState(() => _step--);
                            } else {
                              Navigator.of(context).pop();
                            }
                          },
                          child: Text(_step > 0 ? 'Back' : 'Cancel'),
                        ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () => _next(s),
                        child: Text(_step == _titles.length - 1 ? 'Finish' : 'Next'),
                      ),
                    ]),
                  ),
                ]),
        ),
      ),
    );
  }

  Widget _h(String t, [String? sub]) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        if (sub != null) ...[const SizedBox(height: 6), Text(sub, style: TextStyle(color: p.muted))],
      ]),
    );
  }

  Widget _body(UserSetting s, List<PrayerSetting> ps, Palette p) {
    switch (_step) {
      case 0:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('Welcome to LifePilot', 'Your routine, prayers and alarms in one place. Everything stays on this phone.'),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Your name', border: OutlineInputBorder()),
          ),
        ]);
      case 1:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('Location', 'Used only to calculate prayer times. Nothing is uploaded.'),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.locationName, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('${s.latitude.toStringAsFixed(4)}, ${s.longitude.toStringAsFixed(4)}  ${s.useGps ? '(GPS)' : '(manual)'}',
                  style: TextStyle(color: p.muted)),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _detect,
                  icon: _busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.my_location_rounded),
                  label: const Text('Detect with GPS'),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          const Text('Or choose a city', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in _cities.keys)
              ActionChip(label: Text(c), onPressed: () => _useCity(c)),
          ]),
          const SizedBox(height: 16),
          const Text('Or enter coordinates', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _lat,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(labelText: 'Latitude', border: OutlineInputBorder()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _lng,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(labelText: 'Longitude', border: OutlineInputBorder()),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _useCustom, child: const Text('Use these coordinates')),
        ]);
      case 2:
        final t = prayersFor(s, ps, DateTime.now());
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('Prayer times', 'Calculated on your phone every day, no internet needed. Compare with the Islamic Foundation timetable and fix any difference with the minute buttons.'),
          for (final e in kPrayerMethods.entries)
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              value: e.key,
              groupValue: s.calcMethod,
              title: Text(e.value.label),
              onChanged: (v) => _save(UserSettingsCompanion(calcMethod: Value(v ?? 'karachi'))),
            ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'hanafi', label: Text('Asr: Hanafi')),
              ButtonSegment(value: 'shafi', label: Text('Asr: Shafi')),
            ],
            selected: {s.asrMethod},
            onSelectionChanged: (v) => _save(UserSettingsCompanion(asrMethod: Value(v.first))),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('I can pray at the office'),
            subtitle: const Text('Prayer times inside office hours are not shown as conflicts'),
            value: s.prayerAtOffice,
            onChanged: (v) => _save(UserSettingsCompanion(prayerAtOffice: Value(v))),
          ),
          const SizedBox(height: 8),
          for (final pr in ps)
            StepperTile(
              label: '${kPrayerEn[pr.prayer]}  ${fmtTime(t.of(pr.prayer), use24h: s.use24h)}',
              value: '${pr.adjustMinutes >= 0 ? '+' : ''}${pr.adjustMinutes} min',
              onMinus: () => Ops.adjustPrayer(_db, pr, -1),
              onPlus: () => Ops.adjustPrayer(_db, pr, 1),
            ),
        ]);
      case 3:
        final sleepMin = ((s.wakeMinutes - s.sleepMinutes) % 1440 + 1440) % 1440;
        final low = sleepMin < s.sleepGoalHours * 60;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('Daily schedule', 'Your times drive the built-in routines. You can edit every routine later.'),
          ValueTile(
              label: 'Wake up', value: fmtMin(s.wakeMinutes, use24h: s.use24h), icon: Icons.wb_sunny_rounded,
              onTap: () async {
                final m = await pickMinutes(context, s.wakeMinutes);
                if (m != null) _save(UserSettingsCompanion(wakeMinutes: Value(m)));
              }),
          ValueTile(
              label: 'Sleep target', value: fmtMin(s.sleepMinutes, use24h: s.use24h), icon: Icons.bedtime_rounded,
              onTap: () async {
                final m = await pickMinutes(context, s.sleepMinutes);
                if (m != null) _save(UserSettingsCompanion(sleepMinutes: Value(m)));
              }),
          ValueTile(
              label: 'Office start', value: fmtMin(s.officeStartMinutes, use24h: s.use24h), icon: Icons.business_rounded,
              onTap: () async {
                final m = await pickMinutes(context, s.officeStartMinutes);
                if (m != null) _save(UserSettingsCompanion(officeStartMinutes: Value(m)));
              }),
          ValueTile(
              label: 'Office end', value: fmtMin(s.officeEndMinutes, use24h: s.use24h), icon: Icons.home_work_rounded,
              onTap: () async {
                final m = await pickMinutes(context, s.officeEndMinutes);
                if (m != null) _save(UserSettingsCompanion(officeEndMinutes: Value(m)));
              }),
          StepperTile(
            label: 'Travel each way',
            value: '${s.travelMinutes} min',
            onMinus: () => _save(UserSettingsCompanion(travelMinutes: Value((s.travelMinutes - 5).clamp(0, 240).toInt()))),
            onPlus: () => _save(UserSettingsCompanion(travelMinutes: Value((s.travelMinutes + 5).clamp(0, 240).toInt()))),
          ),
          AppCard(
            color: low ? const Color(0x33FF5A5F) : null,
            child: Row(children: [
              Icon(low ? Icons.warning_amber_rounded : Icons.check_circle_rounded,
                  color: low ? AppColors.danger : p.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(low
                    ? 'Sleep ${fmtDur(sleepMin)} is below your ${s.sleepGoalHours}h goal. Sleep earlier or wake later.'
                    : 'Sleep ${fmtDur(sleepMin)}. Good, you meet your ${s.sleepGoalHours}h goal.'),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.playlist_add_rounded),
            label: const Text('Add missing routines from my schedule'),
            onPressed: () async {
              final n = await addMissingDefaults(_db);
              _toast(n == 0 ? 'All schedule routines already exist.' : 'Added $n routines. Existing ones were not changed.');
            },
          ),
        ]);
      case 4:
        final st = ref.watch(engineStatusProvider);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('Permissions', 'Alarms only work reliably when these are on. LifePilot never changes them silently.'),
          AppCard(
            child: st.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('$e'),
              data: (m) => Column(children: [
                StatusRow(
                    label: 'Notifications', ok: m['notificationsEnabled'] == true, fixLabel: 'Allow',
                    onFix: () async {
                      final r = await Permission.notification.request();
                      if (r.isPermanentlyDenied) await NativeAlarm.openNotificationSettings();
                      ref.invalidate(engineStatusProvider);
                    }),
                StatusRow(
                    label: 'Exact alarms', ok: m['canExact'] == true, fixLabel: 'Allow',
                    onFix: () => NativeAlarm.openExactAlarmSettings()),
                StatusRow(
                    label: 'Battery: unrestricted', ok: m['ignoringBattery'] == true, fixLabel: 'Fix',
                    onFix: () => NativeAlarm.openBatterySettings()),
                StatusRow(
                    label: 'Lock-screen alerts', ok: m['fullScreenIntent'] == true, fixLabel: 'Open',
                    onFix: () => NativeAlarm.openNotificationSettings()),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Text(
              'অ্যালার্ম ঠিকমতো বাজাতে:\n\n'
              '• ব্যাটারি: Settings → Apps → LifePilot → Battery → "Unrestricted" দিন।\n'
              '• Xiaomi, Oppo, Vivo, Realme, Samsung: Autostart চালু করুন এবং LifePilot-কে "Never sleeping apps"-এ রাখুন।\n'
              '• Force Stop করলে Android সব অ্যালার্ম বন্ধ করে দেয়। অ্যাপ আবার একবার খুললে অ্যালার্ম ফিরে আসে। তাই Force Stop করবেন না।\n'
              '• Do Not Disturb বা Silent মোড LifePilot নিজে বাইপাস করে না। ফোনের DND-তে "Alarms" অনুমতি থাকলে অ্যালার্ম বাজবে।\n'
              '• ফোন রিস্টার্ট বা আপডেট হলে অ্যালার্ম নিজে থেকেই ফিরে আসে।',
              style: TextStyle(color: p.muted, height: 1.45),
            ),
          ),
        ]);
      default:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('All set', 'Your schedule is ready. Alarms for the next ${AlarmPlanner.horizonDays} days are created when you tap Finish.'),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.locationName, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(kPrayerMethods[s.calcMethod]?.label ?? '', style: TextStyle(color: p.muted)),
              const SizedBox(height: 8),
              Text('Wake ${fmtMin(s.wakeMinutes, use24h: s.use24h)}   Sleep ${fmtMin(s.sleepMinutes, use24h: s.use24h)}'),
              Text('Office ${fmtMin(s.officeStartMinutes, use24h: s.use24h)} to ${fmtMin(s.officeEndMinutes, use24h: s.use24h)}'),
              Text('Repeat every ${s.repeatIntervalMin} min, up to ${s.repeatCount == 0 ? 'unlimited' : s.repeatCount} times'),
            ]),
          ),
        ]);
    }
  }
}
