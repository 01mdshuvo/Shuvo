/// Repeat-day bitmask: bit0 = Monday ... bit6 = Sunday (matches DateTime.weekday - 1).
const int kAllDays = 127;

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime atMinutes(DateTime day, int minutes) =>
    DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

bool runsOn(int mask, DateTime d) => ((mask >> (d.weekday - 1)) & 1) == 1;

String fmtMin(int minutes, {bool use24h = false}) {
  final m = ((minutes % 1440) + 1440) % 1440;
  final h = m ~/ 60, mm = m % 60;
  final mmS = mm.toString().padLeft(2, '0');
  if (use24h) return '${h.toString().padLeft(2, '0')}:$mmS';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '${h12.toString().padLeft(2, '0')}:$mmS ${h < 12 ? 'AM' : 'PM'}';
}

String fmtTime(DateTime t, {bool use24h = false}) => fmtMin(t.hour * 60 + t.minute, use24h: use24h);

String fmtDur(int minutes) => '${minutes ~/ 60}h ${(minutes % 60).toString().padLeft(2, '0')}m';

const kWeekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
