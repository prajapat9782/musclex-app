import 'dates.dart';

enum WeightRange { m1, m3, m6, y1, all }

extension WeightRangeX on WeightRange {
  String get label => const {WeightRange.m1: '1M', WeightRange.m3: '3M', WeightRange.m6: '6M', WeightRange.y1: '1Y', WeightRange.all: 'All'}[this]!;
  int? get days => const {WeightRange.m1: 30, WeightRange.m3: 91, WeightRange.m6: 182, WeightRange.y1: 365}[this];
}

/// Weigh-ins (oldest first) inside the range ending [today].
List<(String, double)> inRange(List<(String, double)> all, WeightRange r, String today) {
  final d = r.days;
  if (d == null) return all;
  final from = addDays(today, -d);
  return all.where((w) => w.$1.compareTo(from) >= 0).toList();
}

/// How far from the starting weight towards the target, 0 to 1.
/// Null when there is no direction to measure (target equals start).
double? goalProgress({required double start, required double current, required double target}) {
  final total = target - start;
  if (total.abs() < 0.05) return null;
  return ((current - start) / total).clamp(0, 1).toDouble();
}

/// Average change per week across the weigh-ins, or null with fewer than two.
double? weeklyRate(List<(String, double)> w) {
  if (w.length < 2) return null;
  final days = fromKey(w.last.$1).difference(fromKey(w.first.$1)).inDays;
  if (days < 7) return null;
  return (w.last.$2 - w.first.$2) / days * 7;
}
