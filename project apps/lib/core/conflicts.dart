import 'prayer_calc.dart';
import 'utils.dart';

const int kPrayerWindowMin = 15;

/// Light description of a routine's time window, so drafts in the editor can be checked too.
class Slot {
  final int id; // -1 = draft
  final String name;
  final int start;
  final int? end;
  final int mask;
  final DateTime? onDate;
  final bool background;
  final bool office;
  const Slot({
    required this.id,
    required this.name,
    required this.start,
    this.end,
    required this.mask,
    this.onDate,
    this.background = false,
    this.office = false,
  });

  int get stop => (end != null && end! > start) ? end! : start;

  bool appliesOn(DateTime d) => onDate != null ? ymd(onDate!) == ymd(d) : runsOn(mask, d);
}

class Conflict {
  final String text;
  final int routineId; // routine the user should adjust
  final int? otherRoutineId;
  final String? prayer;
  const Conflict(this.text, this.routineId, {this.otherRoutineId, this.prayer});
}

bool overlaps(int s1, int e1, int s2, int e2) {
  if (s1 == e1 && s2 == e2) return s1 == s2;
  if (s1 == e1) return s1 >= s2 && s1 < e2;
  if (s2 == e2) return s2 >= s1 && s2 < e1;
  return s1 < e2 && s2 < e1;
}

/// [slots] must contain only active, non-skipped routines. Prayer times are fixed
/// (dynamic), so the routine is what the user is asked to move.
List<Conflict> findConflicts({
  required DateTime day,
  required List<Slot> slots,
  required Map<String, DateTime> prayerTimes,
  required bool prayerAtOffice,
  bool use24h = false,
  int? onlyFor,
}) {
  final out = <Conflict>[];
  final today = slots.where((s) => s.appliesOn(day)).toList();

  for (var i = 0; i < today.length; i++) {
    for (var j = i + 1; j < today.length; j++) {
      final a = today[i], b = today[j];
      if (a.background || b.background) continue;
      if (overlaps(a.start, a.stop, b.start, b.stop)) {
        out.add(Conflict(
          '${a.name} (${fmtMin(a.start, use24h: use24h)}) overlaps ${b.name} (${fmtMin(b.start, use24h: use24h)})',
          a.id,
          otherRoutineId: b.id,
        ));
      }
    }
  }

  for (final e in prayerTimes.entries) {
    final pm = e.value.hour * 60 + e.value.minute;
    for (final s in today) {
      // Office hours are allowed to contain prayers when "prayer at office" is on.
      if (s.background && !(s.office && !prayerAtOffice)) continue;
      if (overlaps(pm, pm + kPrayerWindowMin, s.start, s.stop)) {
        out.add(Conflict(
          '${kPrayerEn[e.key]} (${fmtMin(pm, use24h: use24h)}) overlaps ${s.name} (${fmtMin(s.start, use24h: use24h)})',
          s.id,
          prayer: e.key,
        ));
      }
    }
  }

  if (onlyFor == null) return out;
  return out.where((c) => c.routineId == onlyFor || c.otherRoutineId == onlyFor).toList();
}
