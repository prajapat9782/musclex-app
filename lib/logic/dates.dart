import 'package:intl/intl.dart';

/// Days are stored as local calendar dates: YYYY-MM-DD.
String dayKey(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

DateTime fromKey(String k) {
  final p = k.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2], 12);
}

String todayKey() => dayKey(DateTime.now());

String addDays(String k, int n) {
  final d = fromKey(k);
  return dayKey(DateTime(d.year, d.month, d.day + n, 12));
}

String mondayOf(String k) => addDays(k, -(fromKey(k).weekday - 1));

String dayLabel(String k, {bool long = false}) {
  final t = todayKey();
  if (k == t) return 'Today';
  if (k == addDays(t, -1)) return 'Yesterday';
  return DateFormat(long ? 'EEEE d MMMM' : 'EEE d MMM').format(fromKey(k));
}

String weekdayLetter(String k) => DateFormat('E').format(fromKey(k)).substring(0, 1);

String timeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays == 1) return 'Yesterday';
  if (d.inDays < 7) return DateFormat('EEEE').format(t);
  return DateFormat('d MMM').format(t);
}

/// Consecutive days in [active] ending today, or yesterday if today isn't ticked yet.
int currentStreak(Set<String> active, String today) {
  var d = active.contains(today) ? today : addDays(today, -1);
  var n = 0;
  while (active.contains(d)) {
    n++;
    d = addDays(d, -1);
  }
  return n;
}

int bestStreak(Set<String> active) {
  final days = active.toList()..sort();
  var best = 0, run = 0;
  for (var i = 0; i < days.length; i++) {
    run = i > 0 && addDays(days[i - 1], 1) == days[i] ? run + 1 : 1;
    if (run > best) best = run;
  }
  return best;
}
