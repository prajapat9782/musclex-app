import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/body_map.dart';
import '../logic/ranks.dart';
import '../ui/body_figure.dart';
import '../ui/game.dart';
import '../ui/kit.dart';

/// Front/back muscle map: sets per muscle over the last 7 days, or best strength tier per muscle.
class BodyMapSection extends StatefulWidget {
  const BodyMapSection({super.key});

  @override
  State<BodyMapSection> createState() => BodyMapSectionState();
}

class BodyMapSectionState extends State<BodyMapSection> {
  String mode = 'training';
  Region? selected;
  List<Exercise> exercises = [];
  Map<Region, double> sets = {};
  Map<Region, ({int score, String exerciseId})> strength = {};
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await Future.wait([Repo.exercises(), Repo.setCountsSince(DateTime.now().subtract(const Duration(days: 7))), Repo.liftScores()]);
      if (!mounted) return;
      final ex = r[0] as List<Exercise>;
      final scores = {for (final l in r[2] as List<({String exerciseId, int score, double weightKg, int reps})>) l.exerciseId: l.score};
      setState(() {
        exercises = ex;
        sets = regionSets(r[1] as Map<String, int>, ex);
        strength = regionStrength(scores, ex);
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  Color _trainingColor(BuildContext context, int level) {
    final c = context.mx;
    return switch (level) {
      0 => c.surface,
      1 => Color.lerp(c.surface, c.accentInk, 0.35)!,
      2 => Color.lerp(c.surface, c.accentInk, 0.7)!,
      _ => c.accentInk,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final names = {for (final e in exercises) e.id: e.name};
    final trained = sets.values.where((v) => v > 0).length;
    final missed = [
      for (final r in Region.values)
        if ((sets[r] ?? 0) == 0) r,
    ];
    final sel = selected;

    Widget legendDot(Color col, String label) => RowX([
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: col,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: c.line),
        ),
      ),
      Txt(label, v: TV.small, size: 12, muted: true),
    ], gap: 6);

    return Box(
      child: Col([
        RowX([
          const Expanded(child: Txt('Muscle map', v: TV.h2)),
          Txt(mode == 'training' ? '$trained of ${Region.values.length} worked' : '${strength.length} ranked', v: TV.small, muted: true),
        ]),
        Segmented(options: const [('training', 'Last 7 days'), ('strength', 'Strength')], value: mode, onChanged: (v) => setState(() => mode = v)),
        ErrorNote(error),
        Semantics(
          label: mode == 'training'
              ? 'Muscle map. Worked in the last 7 days: ${[for (final r in Region.values)
                  if ((sets[r] ?? 0) > 0) r.label].join(', ')}.'
              : 'Strength map. ${[for (final e in strength.entries) '${e.key.label} ${tierFor(e.value.score).name}'].join(', ')}.',
          child: BodyFigure(
            selected: sel,
            onTap: (r) => setState(() => selected = selected == r ? null : r),
            colorOf: (r) => mode == 'training'
                ? _trainingColor(context, trainingLevel(sets[r] ?? 0))
                : (strength[r] == null ? c.surface : tierFor(strength[r]!.score).color),
          ),
        ),
        if (mode == 'training')
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              legendDot(_trainingColor(context, 0), 'None'),
              legendDot(_trainingColor(context, 1), '1–4 sets'),
              legendDot(_trainingColor(context, 2), '5–9'),
              legendDot(_trainingColor(context, 3), '10+'),
            ],
          )
        else
          Wrap(spacing: 14, runSpacing: 6, children: [legendDot(c.surface, 'Unranked'), for (final t in tiers.skip(1)) legendDot(t.color, t.name)]),
        if (sel != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
            child: Col([
              RowX([Expanded(child: Txt(sel.label, v: TV.bodyStrong)), if (strength[sel] != null) TierChip(strength[sel]!.score)]),
              Txt(
                '${_setsText(sets[sel] ?? 0)} in the last 7 days'
                '${strength[sel] == null ? ' · no ranked lift yet' : ' · best: ${names[strength[sel]!.exerciseId] ?? ''}'}',
                v: TV.small,
                muted: true,
              ),
              Btn(
                'See ${sel.label.toLowerCase()} exercises',
                kind: BtnKind.secondary,
                height: 42,
                icon: Icons.fitness_center_rounded,
                onTap: () => context.push('/exercises?muscle=${sel.name}'),
              ),
            ], gap: 8),
          )
        else
          Txt(
            mode == 'training'
                ? (missed.isEmpty
                      ? 'Every muscle got work this week. Tap a muscle for details.'
                      : 'Not trained this week: ${missed.map((r) => r.label.toLowerCase()).join(', ')}. Tap a muscle for details.')
                : 'Colour shows the best tier among lifts that mainly work each muscle. Tap a muscle for details.',
            v: TV.small,
            muted: true,
          ),
      ]),
    );
  }

  static String _setsText(double s) {
    if (s == 0) return 'No sets';
    final n = s == s.roundToDouble() ? s.toInt().toString() : s.toStringAsFixed(1);
    return '$n ${s == 1 ? 'set' : 'sets'}';
  }
}
