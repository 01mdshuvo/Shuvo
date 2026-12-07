import 'dart:math' as math;

/// Offline solar prayer-time calculation (no network, no GPS needed once location is known).
class PrayerMethod {
  final String label;
  final double fajr, isha;
  final int ishaAfterMaghribMin; // > 0 replaces the Isha angle
  const PrayerMethod(this.label, this.fajr, this.isha, [this.ishaAfterMaghribMin = 0]);
}

const kPrayerMethods = <String, PrayerMethod>{
  'karachi': PrayerMethod('Karachi, Univ. of Islamic Sciences (used in Bangladesh)', 18, 18),
  'mwl': PrayerMethod('Muslim World League', 18, 17),
  'egypt': PrayerMethod('Egyptian General Authority', 19.5, 17.5),
  'isna': PrayerMethod('ISNA (North America)', 15, 15),
  'makkah': PrayerMethod('Umm al-Qura (Makkah)', 18.5, 0, 90),
};

const kPrayers = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
const kPrayerEn = {'fajr': 'Fajr', 'dhuhr': 'Dhuhr', 'asr': 'Asr', 'maghrib': 'Maghrib', 'isha': 'Isha'};
const kPrayerBn = {
  'fajr': 'ফজরের নামাজ',
  'dhuhr': 'যোহরের নামাজ',
  'asr': 'আসরের নামাজ',
  'maghrib': 'মাগরিবের নামাজ',
  'isha': 'এশার নামাজ',
};

class DayPrayers {
  final DateTime fajr, sunrise, dhuhr, asr, maghrib, isha;
  const DayPrayers(this.fajr, this.sunrise, this.dhuhr, this.asr, this.maghrib, this.isha);

  DateTime of(String prayer) {
    switch (prayer) {
      case 'fajr':
        return fajr;
      case 'dhuhr':
        return dhuhr;
      case 'asr':
        return asr;
      case 'maghrib':
        return maghrib;
      default:
        return isha;
    }
  }

  Map<String, DateTime> get map => {for (final p in kPrayers) p: of(p)};
}

double _rad(double d) => d * math.pi / 180;
double _deg(double r) => r * 180 / math.pi;
double _sin(double d) => math.sin(_rad(d));
double _cos(double d) => math.cos(_rad(d));
double _tan(double d) => math.tan(_rad(d));
double _arcsin(double x) => _deg(math.asin(x));
double _arccos(double x) => _deg(math.acos(x.clamp(-1.0, 1.0).toDouble()));
double _arctan2(double y, double x) => _deg(math.atan2(y, x));
double _arccot(double x) => _deg(math.atan(1 / x));
double _fixAngle(double a) => a - 360 * (a / 360).floorToDouble();
double _fixHour(double h) => h - 24 * (h / 24).floorToDouble();

double _julian(int y, int m, int d) {
  if (m <= 2) {
    y -= 1;
    m += 12;
  }
  final a = (y / 100).floor();
  final b = 2 - a + (a / 4).floor();
  return (365.25 * (y + 4716)).floor() + (30.6001 * (m + 1)).floor() + d + b - 1524.5;
}

/// [adjust] = manual minutes per prayer (e.g. {'fajr': 2, 'dhuhr': 4}).
DayPrayers computePrayers({
  required DateTime date,
  required double lat,
  required double lng,
  String method = 'karachi',
  bool hanafi = true,
  Map<String, int> adjust = const {},
}) {
  final m = kPrayerMethods[method] ?? kPrayerMethods['karachi']!;
  final tz = DateTime(date.year, date.month, date.day, 12).timeZoneOffset.inMinutes / 60.0;
  final jd = _julian(date.year, date.month, date.day) - lng / (15 * 24);

  // returns [declination, equationOfTime]
  List<double> sun(double t) {
    final d = jd + t - 2451545.0;
    final g = _fixAngle(357.529 + 0.98560028 * d);
    final q = _fixAngle(280.459 + 0.98564736 * d);
    final l = _fixAngle(q + 1.915 * _sin(g) + 0.020 * _sin(2 * g));
    final e = 23.439 - 0.00000036 * d;
    final ra = _arctan2(_cos(e) * _sin(l), _cos(l)) / 15;
    return [_arcsin(_sin(e) * _sin(l)), q / 15 - _fixHour(ra)];
  }

  double midDay(double t) => _fixHour(12 - sun(t)[1]);

  double angleTime(double angle, double t, {bool ccw = false}) {
    final decl = sun(t)[0];
    final x = (-_sin(angle) - _sin(decl) * _sin(lat)) / (_cos(decl) * _cos(lat));
    final hh = _arccos(x) / 15;
    return midDay(t) + (ccw ? -hh : hh);
  }

  double asrTime(int factor, double t) {
    final decl = sun(t)[0];
    final angle = -_arccot(factor + _tan((lat - decl).abs()));
    return angleTime(angle, t);
  }

  final fajr = angleTime(m.fajr, 5 / 24, ccw: true);
  final sunrise = angleTime(0.833, 6 / 24, ccw: true);
  final dhuhr = midDay(12 / 24);
  final asr = asrTime(hanafi ? 2 : 1, 13 / 24);
  final maghrib = angleTime(0.833, 18 / 24);
  final isha = m.ishaAfterMaghribMin > 0
      ? maghrib + m.ishaAfterMaghribMin / 60
      : angleTime(m.isha, 18 / 24);

  final shift = tz - lng / 15;
  final midnight = DateTime(date.year, date.month, date.day);
  DateTime at(double h, [String? prayer]) => midnight.add(
      Duration(minutes: ((h + shift) * 60).round() + (prayer == null ? 0 : (adjust[prayer] ?? 0))));

  return DayPrayers(at(fajr, 'fajr'), at(sunrise), at(dhuhr, 'dhuhr'), at(asr, 'asr'),
      at(maghrib, 'maghrib'), at(isha, 'isha'));
}
