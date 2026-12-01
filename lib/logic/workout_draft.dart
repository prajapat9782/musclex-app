import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class DraftSet {
  DraftSet({this.weight = 0, this.reps = 0, this.done = false, this.prevWeight, this.prevReps});
  double weight;
  int reps;
  bool done;
  final double? prevWeight;
  final int? prevReps;

  Map<String, dynamic> toJson() => {'w': weight, 'r': reps, 'd': done, 'pw': prevWeight, 'pr': prevReps};
  factory DraftSet.fromJson(Map<String, dynamic> j) => DraftSet(
    weight: (j['w'] as num).toDouble(),
    reps: (j['r'] as num).toInt(),
    done: j['d'] as bool,
    prevWeight: (j['pw'] as num?)?.toDouble(),
    prevReps: (j['pr'] as num?)?.toInt(),
  );
}

class DraftExercise {
  DraftExercise({required this.id, required this.name, required this.sets});
  final String id, name;
  final List<DraftSet> sets;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'sets': sets.map((s) => s.toJson()).toList()};
  factory DraftExercise.fromJson(Map<String, dynamic> j) => DraftExercise(
    id: j['id'] as String,
    name: j['name'] as String,
    sets: ((j['sets'] as List).cast<Map>()).map((s) => DraftSet.fromJson(s.cast<String, dynamic>())).toList(),
  );
}

/// A workout in progress, saved on the device after every change so it
/// survives the app being closed.
class WorkoutDraft {
  WorkoutDraft({required this.title, required this.startedAt, required this.exercises});
  final String title;
  final DateTime startedAt;
  final List<DraftExercise> exercises;

  static const _key = 'mx.workoutDraft';

  int get doneSets => exercises.fold(0, (a, e) => a + e.sets.where((s) => s.done).length);
  int get totalSets => exercises.fold(0, (a, e) => a + e.sets.length);
  double get volume => exercises.fold(0.0, (a, e) => a + e.sets.where((s) => s.done).fold(0.0, (b, s) => b + s.weight * s.reps));

  Map<String, dynamic> toJson() => {'title': title, 'started': startedAt.toIso8601String(), 'ex': exercises.map((e) => e.toJson()).toList()};

  factory WorkoutDraft.fromJson(Map<String, dynamic> j) => WorkoutDraft(
    title: j['title'] as String,
    startedAt: DateTime.parse(j['started'] as String),
    exercises: ((j['ex'] as List).cast<Map>()).map((e) => DraftExercise.fromJson(e.cast<String, dynamic>())).toList(),
  );

  Future<void> save() async => (await SharedPreferences.getInstance()).setString(_key, jsonEncode(toJson()));

  static Future<WorkoutDraft?> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return null;
    try {
      return WorkoutDraft.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_key);
}
