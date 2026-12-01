import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/body_map.dart';
import '../logic/nutrition.dart';
import '../logic/ranks.dart';
import '../ui/game.dart';
import '../ui/kit.dart';

const _groups = ['All', 'Chest', 'Back', 'Legs', 'Shoulders', 'Arms', 'Core'];
const _tints = {
  'Chest': Color(0xFFC6F432),
  'Back': Color(0xFF7CC8FF),
  'Legs': Color(0xFFFF8A4C),
  'Shoulders': Color(0xFFE9B8FF),
  'Arms': Color(0xFFF2E28A),
  'Core': Color(0xFFB9F0D8),
};

/// Exercise library; with [picking] it returns the chosen exercise.
class ExercisesScreen extends StatefulWidget {
  const ExercisesScreen({super.key, this.picking = false, this.muscle});
  final bool picking;

  /// Region name (e.g. 'lats') to open filtered by muscle.
  final String? muscle;

  @override
  State<ExercisesScreen> createState() => _ExercisesScreenState();
}

class _ExercisesScreenState extends State<ExercisesScreen> {
  List<Exercise> all = [];
  Map<String, double> best = {};
  Map<String, int> scores = {};
  String group = 'All', q = '';
  late Region? muscle = Region.byName(widget.muscle);
  bool rankedOnly = false;
  String? open, error;

  @override
  void initState() {
    super.initState();
    Future.wait([Repo.exercises(), Repo.bestWeights()])
        .then((r) {
          if (mounted) {
            setState(() {
              all = r[0] as List<Exercise>;
              best = r[1] as Map<String, double>;
            });
          }
        })
        .catchError((Object e) {
          if (mounted) setState(() => error = errorText(e));
        });
    Repo.liftScores()
        .then((l) {
          if (mounted) setState(() => scores = {for (final x in l) x.exerciseId: x.score});
        })
        .catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final units = context.watch<AppSettings>().units;
    final s = q.trim().toLowerCase();
    final list = (muscle == null ? all : exercisesFor(muscle!, all))
        .where(
          (e) =>
              (group == 'All' || e.group == group) &&
              (!rankedOnly || e.ranked) &&
              (s.isEmpty || e.name.toLowerCase().contains(s) || e.equipment.toLowerCase().contains(s) || e.muscles.any((m) => m.toLowerCase().contains(s))),
        )
        .toList();

    return MxPage(
      children: [
        Header('Exercise library', subtitle: widget.picking ? 'Pick one to add to your workout' : '${all.length} exercises', back: true),
        TextField(
          onChanged: (v) => setState(() => q = v),
          style: Txt.style(context, TV.body),
          decoration: InputDecoration(
            hintText: 'Search exercises, muscles or equipment',
            prefixIcon: Icon(Icons.search_rounded, color: c.muted),
            filled: true,
            fillColor: c.surface,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: c.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: c.accentInk, width: 2),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: RowX([for (final g in _groups) ChipBtn(g, selected: g == group, onTap: () => setState(() => group = g))], gap: 8),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: RowX([
            ChipBtn('Ranked', selected: rankedOnly, onTap: () => setState(() => rankedOnly = !rankedOnly)),
            ChipBtn('Any muscle', selected: muscle == null, onTap: () => setState(() => muscle = null)),
            for (final r in Region.values) ChipBtn(r.label, selected: muscle == r, onTap: () => setState(() => muscle = muscle == r ? null : r)),
          ], gap: 8),
        ),
        ErrorNote(error),
        if (all.isEmpty && error == null) const Center(child: CircularProgressIndicator()),
        Txt('${list.length} ${list.length == 1 ? 'exercise' : 'exercises'}', v: TV.label, muted: true),
        for (final e in list)
          Box(
            padding: EdgeInsets.zero,
            radius: 16,
            highlight: open == e.id,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => open = open == e.id ? null : e.id),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: RowX([
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: _tints[e.group], borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.fitness_center_rounded, color: Color(0xFF0E0F0C)),
                      ),
                      Expanded(
                        child: Col([Txt(e.name, v: TV.bodyStrong), Txt('${e.group} · ${e.equipment} · ${e.level}', v: TV.small, muted: true)], gap: 2),
                      ),
                      if (scores[e.id] != null) TierChip(scores[e.id]!, showScore: false),
                      Icon(open == e.id ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.muted),
                    ]),
                  ),
                ),
                if (open == e.id)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Col([
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final m in e.muscles)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(8)),
                              child: Txt(m, v: TV.small),
                            ),
                        ],
                      ),
                      for (final (i, step) in e.steps.indexed) Txt('${i + 1}. $step'),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(12)),
                        child: RowX([
                          const Expanded(child: Txt('Your best', v: TV.small)),
                          Txt(best[e.id] == null ? 'Not logged yet' : fmtWeight(best[e.id]!, units), v: TV.bodyStrong),
                        ]),
                      ),
                      if (e.ranked)
                        Txt(
                          scores[e.id] == null
                              ? 'Ranked lift: log a weighted set to get a strength rank.'
                              : '${tierFor(scores[e.id]!).name} · ${scores[e.id]} / 1000${nextTier(scores[e.id]!) == null ? '' : ' · ${nextTier(scores[e.id]!)!.min - scores[e.id]!} to ${nextTier(scores[e.id]!)!.name}'}',
                          v: TV.small,
                          muted: true,
                        ),
                      if (widget.picking) Btn('Add to workout', height: 48, onTap: () => context.pop(e)),
                    ], gap: 10),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
