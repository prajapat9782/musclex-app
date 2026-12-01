import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/health_sync.dart';
import '../logic/nutrition.dart';
import '../logic/workout_draft.dart';
import '../logic/workout_plan.dart';
import '../ui/kit.dart';
import 'workout_done.dart';

class WorkoutScreen extends StatefulWidget {
  const WorkoutScreen({super.key});

  @override
  State<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends State<WorkoutScreen> {
  WorkoutDraft? w;
  int? open = 0;
  DateTime? restEnds;
  Timer? ticker;
  bool finishing = false;
  String? error;
  final controllers = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    start();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> start() async {
    try {
      final draft = await WorkoutDraft.load();
      if (draft != null) {
        setState(() => w = draft);
        return;
      }
      if (!mounted) return;
      final p = context.read<AppState>().profile!;
      final r = await Future.wait([Repo.exercises(), Repo.completedWorkouts()]);
      final catalogue = {for (final e in r[0] as List<Exercise>) e.id: e};
      final session = nextSession(p.daysPerWeek, r[1] as int);
      final ids = session.exerciseIds.where(catalogue.containsKey).toList();
      final prev = await Repo.lastSets(ids);
      final (sets, reps) = defaultScheme(p.level);
      final draftNew = WorkoutDraft(
        title: session.title,
        startedAt: DateTime.now(),
        exercises: [for (final id in ids) _exercise(catalogue[id]!, prev[id], sets, reps)],
      );
      await draftNew.save();
      if (mounted) setState(() => w = draftNew);
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  DraftExercise _exercise(Exercise e, List<(double, int)>? prev, int sets, int reps) => DraftExercise(
    id: e.id,
    name: e.name,
    sets: [
      for (var i = 0; i < (prev?.length ?? sets); i++)
        DraftSet(weight: prev != null ? prev[i].$1 : 0, reps: prev != null ? prev[i].$2 : reps, prevWeight: prev?[i].$1, prevReps: prev?[i].$2),
    ],
  );

  void changed() {
    setState(() {});
    w?.save();
  }

  TextEditingController _ctl(String key, String text) => controllers.putIfAbsent(key, () => TextEditingController(text: text));

  Future<void> addExercise() async {
    final e = await context.push<Exercise>('/exercises?pick=1');
    if (e == null || w == null) return;
    final prev = (await Repo.lastSets([e.id]))[e.id];
    if (!mounted) return;
    final (sets, reps) = defaultScheme(context.read<AppState>().profile?.level ?? 'intermediate');
    w!.exercises.add(_exercise(e, prev, sets, reps));
    open = w!.exercises.length - 1;
    changed();
  }

  Future<void> finish() async {
    final draft = w!;
    final done = [
      for (final e in draft.exercises)
        for (final (i, s) in e.sets.indexed)
          if (s.done) (exercise: e, index: i, set: s),
    ];
    if (done.isEmpty) {
      final discard = await _confirm('No sets ticked yet', 'Tick the sets you completed, or discard this workout.', 'Discard workout');
      if (discard == true) {
        await WorkoutDraft.clear();
        if (mounted) context.pop();
      }
      return;
    }
    final ok = await _confirm('Finish workout?', '${done.length} sets will be saved to your history.', 'Finish');
    if (ok != true) return;
    setState(() => finishing = true);
    try {
      final ids = draft.exercises.map((e) => e.id).toSet().toList();
      final before = await Repo.bestWeights(ids);
      final game = await GameSnapshot.take();
      final ended = DateTime.now();
      final id = await Repo.saveWorkout(
        title: draft.title,
        startedAt: draft.startedAt,
        endedAt: ended,
        sets: [for (final d in done) (exerciseId: d.exercise.id, index: d.index, weight: d.set.weight, reps: d.set.reps)],
      );
      await Repo.setHabit(todayKey(), 'workout', true);
      HealthSync.saveWorkout(id: id, title: draft.title, start: draft.startedAt, end: ended);
      final prs = <(String, double, int)>[];
      for (final e in draft.exercises) {
        final top = e.sets.where((s) => s.done && s.weight > 0).fold<DraftSet?>(null, (a, s) => a == null || s.weight > a.weight ? s : a);
        if (top != null && top.weight > (before[e.id] ?? 0)) prs.add((e.name, top.weight, top.reps));
      }
      final gains = await game?.diff();
      await WorkoutDraft.clear();
      if (!mounted) return;
      context.pushReplacement(
        '/workout/done',
        extra: WorkoutSummary(
          workoutId: id,
          title: draft.title,
          duration: ended.difference(draft.startedAt),
          volumeKg: draft.volume,
          sets: done.length,
          records: prs,
          gains: gains,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          finishing = false;
          error = errorText(e);
        });
      }
    }
  }

  Future<bool?> _confirm(String title, String body, String action) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep going')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
      ],
    ),
  );

  String _clock(Duration d) {
    final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
    final mm = m.toString().padLeft(2, '0'), ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final units = context.watch<AppSettings>().units;
    final imp = units == Units.imperial;
    final draft = w;
    if (draft == null) {
      return MxPage(
        children: [
          const Header('Workout', back: true),
          if (error != null)
            ErrorNote(error)
          else
            const Center(
              child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()),
            ),
        ],
      );
    }
    final rest = restEnds == null ? 0 : restEnds!.difference(DateTime.now()).inSeconds;
    if (rest <= 0) restEnds = null;
    String fmtW(double kg) => kg == 0 ? '' : round(imp ? kg / kgPerLb : kg, 1);

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Col([
                RowX([
                  RoundButton(icon: Icons.keyboard_arrow_down_rounded, label: 'Minimise workout', onTap: () => context.pop()),
                  Expanded(
                    child: Col(
                      [
                        Txt(draft.title, v: TV.small, muted: true, align: TextAlign.center),
                        Txt(_clock(DateTime.now().difference(draft.startedAt)), v: TV.title, size: 24, align: TextAlign.center),
                      ],
                      gap: 2,
                      cross: CrossAxisAlignment.center,
                    ),
                  ),
                  Btn('Finish', height: 44, expand: false, loading: finishing, onTap: finish),
                ]),
                RowX([
                  Expanded(child: Txt('${draft.doneSets} of ${draft.totalSets} sets', v: TV.small, muted: true)),
                  Txt('${fmtWeight(draft.volume, units, digits: 0)} volume', v: TV.small, muted: true),
                ]),
                Bar(value: draft.totalSets == 0 ? 0 : draft.doneSets / draft.totalSets, height: 6),
              ], gap: 10),
            ),
            if (restEnds != null)
              Container(
                margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                decoration: BoxDecoration(color: c.strong, borderRadius: BorderRadius.circular(16)),
                child: Semantics(
                  liveRegion: true,
                  child: RowX([
                    Icon(Icons.timer_outlined, color: c.onStrong),
                    Expanded(
                      child: Col([
                        Txt('Rest', v: TV.small, color: c.onStrong),
                        Txt(
                          _clock(Duration(seconds: rest)),
                          v: TV.h2,
                          color: c.onStrong,
                        ),
                      ], gap: 0),
                    ),
                    TextButton(
                      onPressed: () => setState(() => restEnds = restEnds!.subtract(const Duration(seconds: 15))),
                      child: Txt('−15', v: TV.bodyStrong, color: c.onStrong),
                    ),
                    TextButton(
                      onPressed: () => setState(() => restEnds = restEnds!.add(const Duration(seconds: 15))),
                      child: Txt('+15', v: TV.bodyStrong, color: c.onStrong),
                    ),
                    Btn('Skip', height: 40, expand: false, onTap: () => setState(() => restEnds = null)),
                  ], gap: 4),
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: ErrorNote(error)),
                  for (final (ei, ex) in draft.exercises.indexed) ...[
                    Box(
                      padding: EdgeInsets.zero,
                      radius: 18,
                      highlight: open == ei,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => setState(() => open = open == ei ? null : ei),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: RowX([
                                Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: ex.sets.isNotEmpty && ex.sets.every((s) => s.done) ? c.accentInk : c.surface2,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: ex.sets.isNotEmpty && ex.sets.every((s) => s.done)
                                      ? Icon(Icons.check_rounded, color: c.bg, size: 20)
                                      : Txt('${ei + 1}', v: TV.number, size: 15),
                                ),
                                Expanded(
                                  child: Col([
                                    Txt(ex.name, v: TV.bodyStrong, size: 16),
                                    Txt('${ex.sets.where((s) => s.done).length} / ${ex.sets.length} sets', v: TV.small, muted: true),
                                  ], gap: 2),
                                ),
                                PopupMenuButton<String>(
                                  tooltip: 'Exercise options',
                                  icon: Icon(Icons.more_horiz_rounded, color: c.muted),
                                  onSelected: (_) {
                                    draft.exercises.removeAt(ei);
                                    open = null;
                                    controllers.clear();
                                    changed();
                                  },
                                  itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Remove exercise'))],
                                ),
                                Icon(open == ei ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.muted),
                              ], gap: 10),
                            ),
                          ),
                          if (open == ei)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              child: Col([
                                Row(
                                  children: [
                                    const SizedBox(width: 32, child: Txt('SET', v: TV.label, size: 11, muted: true)),
                                    const Expanded(child: Txt('PREVIOUS', v: TV.label, size: 11, muted: true)),
                                    SizedBox(
                                      width: 72,
                                      child: Txt(imp ? 'LB' : 'KG', v: TV.label, size: 11, muted: true, align: TextAlign.center),
                                    ),
                                    const SizedBox(width: 8),
                                    const SizedBox(
                                      width: 60,
                                      child: Txt('REPS', v: TV.label, size: 11, muted: true, align: TextAlign.center),
                                    ),
                                    const SizedBox(width: 52),
                                  ],
                                ),
                                for (final (si, s) in ex.sets.indexed)
                                  Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(color: s.done ? c.accentSoft : null, borderRadius: BorderRadius.circular(12)),
                                    child: Row(
                                      children: [
                                        SizedBox(width: 28, child: Txt('${si + 1}', v: TV.bodyStrong)),
                                        Expanded(
                                          child: Txt(
                                            s.prevWeight == null ? '—' : '${fmtW(s.prevWeight!).isEmpty ? '0' : fmtW(s.prevWeight!)} × ${s.prevReps}',
                                            v: TV.small,
                                            muted: true,
                                          ),
                                        ),
                                        _numField(
                                          context,
                                          _ctl('$ei:$si:w', fmtW(s.weight)),
                                          (v) {
                                            final x = double.tryParse(v.replaceAll(',', '.')) ?? 0;
                                            s.weight = imp ? x * kgPerLb : x;
                                            changed();
                                          },
                                          width: 72,
                                          label: 'Weight for set ${si + 1}',
                                        ),
                                        const SizedBox(width: 8),
                                        _numField(
                                          context,
                                          _ctl('$ei:$si:r', s.reps == 0 ? '' : '${s.reps}'),
                                          (v) {
                                            s.reps = int.tryParse(v) ?? 0;
                                            changed();
                                          },
                                          width: 60,
                                          decimal: false,
                                          label: 'Reps for set ${si + 1}',
                                        ),
                                        const SizedBox(width: 8),
                                        Semantics(
                                          checked: s.done,
                                          label: 'Set ${si + 1} done',
                                          child: Material(
                                            color: s.done ? c.accentInk : c.surface2,
                                            borderRadius: BorderRadius.circular(12),
                                            child: InkWell(
                                              borderRadius: BorderRadius.circular(12),
                                              onTap: () {
                                                s.done = !s.done;
                                                if (s.done) restEnds = DateTime.now().add(const Duration(seconds: 90));
                                                changed();
                                              },
                                              child: SizedBox.square(dimension: 44, child: Icon(Icons.check_rounded, color: s.done ? c.bg : c.muted)),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                RowX([
                                  Expanded(
                                    child: Btn(
                                      'Add set',
                                      kind: BtnKind.secondary,
                                      height: 44,
                                      icon: Icons.add_rounded,
                                      onTap: () {
                                        final last = ex.sets.isEmpty ? null : ex.sets.last;
                                        ex.sets.add(DraftSet(weight: last?.weight ?? 0, reps: last?.reps ?? 8));
                                        changed();
                                      },
                                    ),
                                  ),
                                  if (ex.sets.isNotEmpty)
                                    Expanded(
                                      child: Btn(
                                        'Remove last',
                                        kind: BtnKind.ghost,
                                        height: 44,
                                        onTap: () {
                                          ex.sets.removeLast();
                                          controllers.removeWhere((k, _) => k.startsWith('$ei:${ex.sets.length}:'));
                                          changed();
                                        },
                                      ),
                                    ),
                                ], gap: 8),
                              ], gap: 6),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Btn('Add exercise', kind: BtnKind.secondary, icon: Icons.add_rounded, onTap: addExercise),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _numField(
    BuildContext context,
    TextEditingController ctl,
    ValueChanged<String> onChanged, {
    required double width,
    required String label,
    bool decimal = true,
  }) {
    final c = context.mx;
    return SizedBox(
      width: width,
      height: 40,
      child: TextField(
        controller: ctl,
        onChanged: onChanged,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        style: Txt.style(context, TV.bodyStrong),
        decoration: InputDecoration(
          hintText: '0',
          semanticCounterText: label,
          contentPadding: EdgeInsets.zero,
          filled: true,
          fillColor: c.surface2,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        ),
      ),
    );
  }
}
