import '../data/models.dart';

/// Body regions drawn on the muscle map.
enum Region {
  chest('Chest'),
  shoulders('Shoulders'),
  biceps('Biceps'),
  triceps('Triceps'),
  forearms('Forearms'),
  abs('Abs'),
  obliques('Obliques'),
  traps('Traps'),
  upperBack('Upper back'),
  lats('Lats'),
  lowerBack('Lower back'),
  glutes('Glutes'),
  quads('Quads'),
  hamstrings('Hamstrings'),
  calves('Calves');

  const Region(this.label);
  final String label;

  static Region? byName(String? n) => Region.values.where((r) => r.name == n).firstOrNull;
}

/// Maps the muscle names used in the exercise library to a map region.
Region? regionOf(String muscle) => switch (muscle.toLowerCase()) {
  'chest' || 'upper chest' => Region.chest,
  'front delts' || 'side delts' || 'rear delts' => Region.shoulders,
  'biceps' => Region.biceps,
  'triceps' => Region.triceps,
  'forearms' => Region.forearms,
  'abs' || 'core' || 'hip flexors' => Region.abs,
  'obliques' => Region.obliques,
  'traps' => Region.traps,
  'upper back' || 'mid back' => Region.upperBack,
  'lats' => Region.lats,
  'lower back' => Region.lowerBack,
  'glutes' => Region.glutes,
  'quads' || 'adductors' => Region.quads,
  'hamstrings' => Region.hamstrings,
  'calves' => Region.calves,
  _ => null,
};

/// Weighted sets per region: the first-listed (main) muscle counts a full set,
/// the others half a set. Each region counts once per exercise.
Map<Region, double> regionSets(Map<String, int> setsByExercise, Iterable<Exercise> exercises) {
  final byId = {for (final e in exercises) e.id: e};
  final out = <Region, double>{};
  setsByExercise.forEach((id, n) {
    final e = byId[id];
    if (e == null || n <= 0) return;
    final seen = <Region>{};
    for (final (i, m) in e.muscles.indexed) {
      final r = regionOf(m);
      if (r == null || !seen.add(r)) continue;
      out[r] = (out[r] ?? 0) + n * (i == 0 ? 1 : 0.5);
    }
  });
  return out;
}

/// Best lift score per region, counting only lifts whose main muscle is in that region.
Map<Region, ({int score, String exerciseId})> regionStrength(Map<String, int> scores, Iterable<Exercise> exercises) {
  final out = <Region, ({int score, String exerciseId})>{};
  for (final e in exercises) {
    final s = scores[e.id];
    if (s == null || e.muscles.isEmpty) continue;
    final r = regionOf(e.muscles.first);
    if (r == null) continue;
    if ((out[r]?.score ?? -1) < s) out[r] = (score: s, exerciseId: e.id);
  }
  return out;
}

/// 0 = not trained, 1 = light (under 5 sets), 2 = good (5–9), 3 = high (10+).
int trainingLevel(double sets) => sets <= 0
    ? 0
    : sets < 5
    ? 1
    : sets < 10
    ? 2
    : 3;

/// Exercises that work a region, main-muscle matches first.
List<Exercise> exercisesFor(Region r, Iterable<Exercise> all) {
  final main = <Exercise>[], other = <Exercise>[];
  for (final e in all) {
    final rs = e.muscles.map(regionOf).toList();
    if (rs.isNotEmpty && rs.first == r) {
      main.add(e);
    } else if (rs.contains(r)) {
      other.add(e);
    }
  }
  return [...main, ...other];
}
