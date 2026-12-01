import 'package:flutter_test/flutter_test.dart';
import 'package:musclex/data/models.dart';
import 'package:musclex/logic/body_map.dart';

Exercise ex(String id, List<String> muscles) =>
    Exercise(id: id, name: id, group: 'Chest', equipment: 'Barbell', level: 'Beginner', muscles: muscles, steps: const []);

void main() {
  final all = [
    ex('bench', ['Chest', 'Front delts', 'Triceps']),
    ex('incline', ['Upper chest', 'Front delts', 'Triceps']),
    ex('row', ['Lats', 'Upper back', 'Biceps']),
    ex('seated_row', ['Mid back', 'Lats', 'Biceps']),
  ];

  test('muscle names map to regions', () {
    expect(regionOf('Upper chest'), Region.chest);
    expect(regionOf('Rear delts'), Region.shoulders);
    expect(regionOf('Mid back'), Region.upperBack);
    expect(regionOf('Adductors'), Region.quads);
    expect(regionOf('Neck'), isNull);
  });

  test('main muscle counts full sets, others half', () {
    final s = regionSets({'bench': 4, 'incline': 2, 'row': 3}, all);
    expect(s[Region.chest], 6);
    expect(s[Region.shoulders], 3);
    expect(s[Region.triceps], 3);
    expect(s[Region.lats], 3);
    expect(s[Region.upperBack], 1.5);
    expect(s[Region.quads], isNull);
  });

  test('strength uses the best lift whose main muscle is in the region', () {
    final r = regionStrength({'bench': 420, 'incline': 510, 'row': 300}, all);
    expect(r[Region.chest]!.score, 510);
    expect(r[Region.chest]!.exerciseId, 'incline');
    expect(r[Region.lats]!.score, 300);
    expect(r[Region.triceps], isNull);
  });

  test('training levels and exercises per region', () {
    expect(<double>[0, 2, 5, 9.5, 12].map(trainingLevel), [0, 1, 2, 2, 3]);
    expect(exercisesFor(Region.lats, all).map((e) => e.id), ['row', 'seated_row']);
  });
}
