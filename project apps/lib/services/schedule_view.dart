import '../core/conflicts.dart';
import '../core/prayer_calc.dart';
import '../core/utils.dart';
import '../data/app_database.dart';

DayPrayers prayersFor(UserSetting s, List<PrayerSetting> ps, DateTime day) => computePrayers(
      date: day,
      lat: s.latitude,
      lng: s.longitude,
      method: s.calcMethod,
      hanafi: s.asrMethod == 'hanafi',
      adjust: {for (final p in ps) p.prayer: p.adjustMinutes},
    );

class NextPrayer {
  final String name;
  final DateTime time;
  const NextPrayer(this.name, this.time);
}

NextPrayer nextPrayer(UserSetting s, List<PrayerSetting> ps, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final t = prayersFor(s, ps, today);
  for (final p in kPrayers) {
    if (t.of(p).isAfter(now)) return NextPrayer(p, t.of(p));
  }
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  return NextPrayer('fajr', prayersFor(s, ps, tomorrow).fajr);
}

bool appliesOn(Routine r, DateTime day) =>
    r.onDate != null ? ymd(r.onDate!) == ymd(day) : runsOn(r.repeatDays, day);

class DayItem {
  final bool isPrayer;
  final int id; // routine id, or prayer_settings id
  final String title;
  final int start;
  final int? end;
  final String category;
  final bool alarmOn;
  final bool paused;
  final bool background;
  final bool skipped;
  final Routine? routine;
  final String? prayer;
  const DayItem({
    required this.isPrayer,
    required this.id,
    required this.title,
    required this.start,
    this.end,
    required this.category,
    required this.alarmOn,
    this.paused = false,
    this.background = false,
    this.skipped = false,
    this.routine,
    this.prayer,
  });

  String get type => isPrayer ? 'prayer' : 'routine';
  String get key => '$type:$id';
  bool get tracked => !paused && !background;
}

List<DayItem> buildDay(DateTime day, List<Routine> routines, List<PrayerSetting> ps, UserSetting s) {
  final items = <DayItem>[];
  for (final r in routines) {
    if (!appliesOn(r, day)) continue;
    items.add(DayItem(
      isPrayer: false,
      id: r.id,
      title: r.name,
      start: r.startMinutes,
      end: r.endMinutes,
      category: r.category,
      alarmOn: r.alarmEnabled,
      paused: !r.isActive,
      background: r.isBackground,
      skipped: r.skipDate == ymd(day),
      routine: r,
    ));
  }
  final t = prayersFor(s, ps, day);
  for (final p in ps) {
    final dt = t.of(p.prayer);
    items.add(DayItem(
      isPrayer: true,
      id: p.id,
      title: kPrayerEn[p.prayer] ?? p.prayer,
      start: dt.hour * 60 + dt.minute,
      category: 'prayer',
      alarmOn: p.alarmEnabled,
      prayer: p.prayer,
    ));
  }
  items.sort((a, b) => a.start.compareTo(b.start));
  return items;
}

enum ItemStatus { done, skipped, missed, upcoming }

Map<String, CompletionEntry> compMap(List<CompletionEntry> list) =>
    {for (final c in list) '${c.itemType}:${c.itemId}': c};

ItemStatus statusOf(DayItem it, DateTime day, DateTime now, Map<String, CompletionEntry> comp) {
  final c = comp[it.key];
  if (c != null) return c.status == 'skipped' ? ItemStatus.skipped : ItemStatus.done;
  if (it.skipped) return ItemStatus.skipped;
  final d0 = DateTime(day.year, day.month, day.day);
  final t0 = DateTime(now.year, now.month, now.day);
  if (d0.isBefore(t0)) return ItemStatus.missed;
  if (d0.isAfter(t0)) return ItemStatus.upcoming;
  final nowMin = now.hour * 60 + now.minute;
  final limit = it.end ?? (it.start + (it.isPrayer ? 60 : 30));
  return nowMin > limit ? ItemStatus.missed : ItemStatus.upcoming;
}

class DayStats {
  int total = 0, done = 0, missed = 0, pending = 0, skipped = 0, prayersDone = 0, gymDone = 0;
  double get percent => total == 0 ? 0 : done / total;
}

DayStats dayStats(List<DayItem> items, DateTime day, DateTime now, Map<String, CompletionEntry> comp) {
  final s = DayStats();
  for (final it in items) {
    if (!it.tracked) continue;
    final st = statusOf(it, day, now, comp);
    if (st == ItemStatus.skipped) {
      s.skipped++;
      continue;
    }
    s.total++;
    if (st == ItemStatus.done) {
      s.done++;
      if (it.isPrayer) s.prayersDone++;
      if (it.category == 'gym') s.gymDone++;
    } else if (st == ItemStatus.missed) {
      s.missed++;
    } else {
      s.pending++;
    }
  }
  return s;
}

Slot slotOfRoutine(Routine r) => Slot(
      id: r.id,
      name: r.name,
      start: r.startMinutes,
      end: r.endMinutes,
      mask: r.repeatDays,
      onDate: r.onDate,
      background: r.isBackground,
      office: r.category == 'office',
    );
