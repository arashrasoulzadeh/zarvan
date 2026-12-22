/// Pure-Dart calendar date keys and Solar Hijri (Jalali) conversion helpers.
///
/// Useful for daily rewards, daily challenges, and streak tracking across
/// games without pulling in external calendar packages.
library;

/// Returns `YYYY-MM-DD` for [date]'s calendar day.
String dayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Parses a `YYYY-MM-DD` [dayKey] into a UTC midnight [DateTime], or returns
/// `null` if [key] is null or does not match the format.
DateTime? parseDayKey(String? key) {
  if (key == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
  if (m == null) return null;
  return DateTime.utc(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
  );
}

/// Returns whole calendar days from [from] to [to] (negative when [to] is
/// earlier than [from]).
int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Formats [date] as a Solar Hijri (Jalali) `YYYY/MM/DD` string without
/// external dependencies.
String jalaliDayKey(DateTime date) {
  final gy = date.year - 1600;
  final gm = date.month - 1;
  final gd = date.day - 1;
  var gDayNo =
      365 * gy +
      ((gy + 3) ~/ 4) -
      ((gy + 99) ~/ 100) +
      ((gy + 399) ~/ 400);
  const gDaysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  for (var i = 0; i < gm; i++) {
    gDayNo += gDaysInMonth[i];
  }
  if (gm > 1 &&
      ((date.year % 4 == 0 && date.year % 100 != 0) ||
          (date.year % 400 == 0))) {
    gDayNo++;
  }
  gDayNo += gd;
  var jDayNo = gDayNo - 79;
  final jNp = jDayNo ~/ 12053;
  jDayNo %= 12053;
  var jy = 979 + 33 * jNp + 4 * (jDayNo ~/ 1461);
  jDayNo %= 1461;
  if (jDayNo >= 366) {
    jy += (jDayNo - 1) ~/ 365;
    jDayNo = (jDayNo - 1) % 365;
  }
  const jDaysInMonth = [31, 31, 31, 31, 31, 31, 30, 30, 30, 30, 30, 29];
  var jm = 0;
  while (jm < 11 && jDayNo >= jDaysInMonth[jm]) {
    jDayNo -= jDaysInMonth[jm];
    jm++;
  }
  final jd = jDayNo + 1;
  return '${jy.toString().padLeft(4, '0')}/'
      '${(jm + 1).toString().padLeft(2, '0')}/'
      '${jd.toString().padLeft(2, '0')}';
}
