/// Workout templates that follow the split chosen in setup.
class Session {
  const Session(this.title, this.focus, this.exerciseIds);
  final String title, focus;
  final List<String> exerciseIds;
}

const _fullA = Session('Full body A', 'Squat, press, row', ['squat', 'bench', 'row', 'ohp', 'plank']);
const _fullB = Session('Full body B', 'Hinge, incline, pull', ['rdl', 'incline_db', 'pulldown', 'lunge', 'curl']);
const _upper = Session('Upper body', 'Chest, back, shoulders & arms', ['bench', 'row', 'ohp', 'pulldown', 'curl', 'pushdown']);
const _lower = Session('Lower body', 'Quads, hamstrings, glutes & calves', ['squat', 'rdl', 'leg_press', 'leg_curl', 'calf_raise']);
const _push = Session('Push', 'Chest, shoulders & triceps', ['bench', 'ohp', 'incline_db', 'lateral', 'pushdown']);
const _pull = Session('Pull', 'Back & biceps', ['pulldown', 'row', 'seated_row', 'face_pull', 'curl']);
const _legs = Session('Legs', 'Quads, hamstrings, glutes & calves', ['squat', 'rdl', 'leg_press', 'lunge', 'calf_raise']);

List<Session> rotationFor(int daysPerWeek) {
  if (daysPerWeek <= 3) return const [_fullA, _fullB];
  if (daysPerWeek == 4) return const [_upper, _lower];
  if (daysPerWeek == 5) return const [_push, _pull, _legs, _upper, _lower];
  return const [_push, _pull, _legs];
}

/// The next session in the rotation, based on how many workouts are done.
Session nextSession(int daysPerWeek, int completedWorkouts) {
  final r = rotationFor(daysPerWeek);
  return r[completedWorkouts % r.length];
}

/// Default sets × reps by experience.
(int sets, int reps) defaultScheme(String level) => switch (level) {
  'beginner' => (3, 10),
  'advanced' => (4, 6),
  _ => (3, 8),
};

/// Epley estimated one-rep max.
double estimated1rm(double weight, int reps) => reps <= 1 ? weight : weight * (1 + reps / 30);
