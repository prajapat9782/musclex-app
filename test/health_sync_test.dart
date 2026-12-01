import 'package:flutter_test/flutter_test.dart';
import 'package:musclex/logic/health_sync.dart';

void main() {
  test('keeps the newest reading per day and drops impossible values', () {
    final r = latestPerDay([
      (DateTime(2026, 11, 30, 7), 80.24),
      (DateTime(2026, 11, 30, 21), 81.0),
      (DateTime(2026, 11, 28, 8), 79.6),
      (DateTime(2026, 11, 29, 8), 5.0),
    ]);
    expect(r, [('2026-11-28', 79.6), ('2026-11-30', 81.0)]);
  });

  test('imports only days without a MuscleX weigh-in', () {
    expect(weightsToImport([('2026-11-28', 79.6), ('2026-11-30', 81.0)], ['2026-11-30']), [('2026-11-28', 79.6)]);
  });
}
