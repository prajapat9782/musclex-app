import 'package:flutter_test/flutter_test.dart';
import 'package:musclex/logic/weight.dart';

void main() {
  final log = [('2026-06-01', 80.0), ('2026-10-01', 78.0), ('2026-11-15', 76.5), ('2026-12-01', 76.0)];

  test('range keeps only recent weigh-ins', () {
    expect(inRange(log, WeightRange.m1, '2026-12-02').map((w) => w.$1), ['2026-11-15', '2026-12-01']);
    expect(inRange(log, WeightRange.all, '2026-12-02').length, 4);
  });

  test('goal progress in either direction', () {
    expect(goalProgress(start: 80, current: 76, target: 72), 0.5);
    expect(goalProgress(start: 60, current: 63, target: 66), 0.5);
    expect(goalProgress(start: 80, current: 82, target: 72), 0); // moved the wrong way
    expect(goalProgress(start: 80, current: 70, target: 72), 1); // past the goal
    expect(goalProgress(start: 72, current: 72, target: 72), isNull);
  });

  test('weekly trend', () {
    expect(weeklyRate([('2026-11-01', 80.0), ('2026-11-29', 78.0)]), closeTo(-0.5, 0.001));
    expect(weeklyRate([('2026-11-01', 80.0), ('2026-11-03', 79.0)]), isNull); // under a week
    expect(weeklyRate([('2026-11-01', 80.0)]), isNull);
  });
}
