import 'dart:math';

import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/nutrition.dart';
import '../logic/ranks.dart';
import '../ui/game.dart';
import '../ui/kit.dart';
import '../ui/share_card.dart';
import 'body_map_section.dart';
import 'progress_sections.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  final today = todayKey();
  late final from = addDays(today, -6);
  List<FoodEntry> entries = [];
  Map<String, int> water = {};
  List<Map<String, dynamic>> workouts = [];
  List<({String exerciseId, int score, double weightKg, int reps})> scores = [];
  int? overall;
  List<Exercise> exercises = [];
  String? error;
  final weightKey = GlobalKey<WeightSectionState>();
  final photosKey = GlobalKey<PhotosSectionState>();
  final mapKey = GlobalKey<BodyMapSectionState>();

  Future<void> refresh() async {
    await Future.wait([
      load(),
      weightKey.currentState?.load() ?? Future.value(),
      photosKey.currentState?.load() ?? Future.value(),
      mapKey.currentState?.load() ?? Future.value(),
    ]);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await Future.wait([
        Repo.listEntries(from, today),
        Repo.water(from, today),
        Repo.recentWorkouts(limit: 20),
        Repo.liftScores(),
        Repo.myStats(),
        Repo.exercises(),
      ]);
      if (!mounted) return;
      setState(() {
        entries = r[0] as List<FoodEntry>;
        water = r[1] as Map<String, int>;
        workouts = r[2] as List<Map<String, dynamic>>;
        scores = r[3] as List<({String exerciseId, int score, double weightKg, int reps})>;
        overall = (r[4] as ({int xp, int xpToday, int? overall})).overall;
        exercises = r[5] as List<Exercise>;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AppState>().profile;
    if (p == null) return const SizedBox.shrink();
    final c = context.mx;
    final units = context.watch<AppSettings>().units;
    final t = targetsFor(p);
    final days = [for (var i = 0; i < 7; i++) addDays(from, i)];
    final kcal = [for (final d in days) Totals.of(entries.where((e) => e.date == d)).kcal];
    final onTarget = kcal.where((k) => k > 0 && (k - t.kcal).abs() <= t.kcal * 0.1).length;
    final wGoal = waterGoalMl(p.weightKg);
    final waterHit = days.where((d) => (water[d] ?? 0) >= wGoal).length;
    final maxK = [t.kcal * 1.3, ...kcal].reduce(max);
    final weekStart = DateTime.now().subtract(Duration(days: DateTime.now().weekday - 1));
    final thisWeek = workouts
        .where((w) => DateTime.parse(w['started_at'] as String).toLocal().isAfter(DateTime(weekStart.year, weekStart.month, weekStart.day)))
        .length;
    final names = {for (final e in exercises) e.id: e.name};

    Widget stat(String label, String value, String sub) => Expanded(
      child: Box(
        padding: const EdgeInsets.all(14),
        child: Col([Txt(label, v: TV.small, size: 11, muted: true), Txt(value, v: TV.number), Txt(sub, v: TV.small, size: 11, muted: true)], gap: 2),
      ),
    );

    return MxPage(
      onRefresh: refresh,
      children: [
        const Txt('Your journey', v: TV.title),
        ErrorNote(error),
        RowX([
          stat('Workouts', '$thisWeek/${p.daysPerWeek}', 'this week'),
          stat('On target', '$onTarget/7', 'days of food'),
          stat('Water goal', '$waterHit/7', 'days hit'),
        ], gap: 10),
        BodyMapSection(key: mapKey),
        WeightSection(key: weightKey),
        PhotosSection(key: photosKey),
        Box(
          onTap: () => context.push('/food/diary?date=$today'),
          child: Col([
            const Txt('Calories · last 7 days', v: TV.h2),
            SizedBox(
              height: 140,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, d) in days.indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            height: max(4, kcal[i] / maxK * 112),
                            decoration: BoxDecoration(
                              color: kcal[i] == 0 ? c.surface2 : ((kcal[i] - t.kcal).abs() <= t.kcal * 0.1 ? c.accentInk : c.flame),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Txt(d == today ? 'Today' : weekdayLetter(d), v: TV.small, size: 11, muted: true),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Txt('Lime = within 10% of ${fmtNum(t.kcal)} kcal · orange = under or over. Tap for the full diary.', v: TV.small, muted: true),
          ]),
        ),
        RowX([
          const Expanded(child: Txt('Strength rank', v: TV.h2)),
          TextButton(
            onPressed: () => context.go('/community?tab=ranks'),
            child: const Txt('Leaderboards', v: TV.small),
          ),
        ]),
        if (scores.isEmpty)
          const Box(child: Txt('Log a weighted set of a main lift (bench, squat, deadlift, rows, presses…) to get your first rank.', muted: true))
        else ...[
          if (overall != null) _OverallCard(overall!, lifts: scores.length),
          Builder(
            builder: (context) => Btn(
              'Share my ranks',
              kind: BtnKind.secondary,
              height: 44,
              icon: Icons.ios_share_rounded,
              onTap: () async {
                final xp = await Repo.myStats().then((s) => s.xp).catchError((_) => 0);
                if (!context.mounted) return;
                shareCard(
                  context,
                  text: overall == null ? 'My lifts on MuscleX' : 'I’m ${tierFor(overall!).name} on MuscleX 💪',
                  fileName: 'musclex-ranks.png',
                  card: StrengthShareCard(
                    accent: c.accent,
                    name: p.name.isEmpty ? 'Athlete' : p.name,
                    overall: overall,
                    level: levelFor(xp).level,
                    lifts: [for (final r in scores) (names[r.exerciseId] ?? r.exerciseId, r.score)],
                  ),
                );
              },
            ),
          ),
          for (final r in scores)
            Box(
              padding: const EdgeInsets.all(14),
              radius: 16,
              onTap: () => context.push('/exercises'),
              child: Col([
                RowX([Expanded(child: Txt(names[r.exerciseId] ?? r.exerciseId, v: TV.bodyStrong)), TierChip(r.score)]),
                Bar(value: tierProgress(r.score), color: tierFor(r.score).color, height: 6),
                Txt(
                  '${r.weightKg > 0 ? '${fmtWeight(r.weightKg, units)} × ${r.reps}' : '${r.reps} reps'}'
                  '${nextTier(r.score) == null ? ' · top tier' : ' · ${nextTier(r.score)!.min - r.score} to ${nextTier(r.score)!.name}'}',
                  v: TV.small,
                  muted: true,
                ),
              ], gap: 8),
            ),
          const Txt(
            'Scores run 1–1000 and compare your best set to your body weight and sex. Overall is the average of your top 5 lifts.',
            v: TV.small,
            muted: true,
          ),
        ],
        const Txt('Recent workouts', v: TV.h2),
        if (workouts.isEmpty) const Txt('No workouts yet. Start one from Home.', muted: true),
        for (final w in workouts.take(8))
          Box(
            padding: const EdgeInsets.all(14),
            radius: 16,
            child: RowX([
              Expanded(
                child: Col([
                  Txt(w['title'] as String, v: TV.bodyStrong),
                  Txt(
                    '${DateFormat('EEE d MMM').format(DateTime.parse(w['started_at'] as String).toLocal())} · ${((w['duration_s'] as num? ?? 0) / 60).round()} min · ${w['sets_done']} sets',
                    v: TV.small,
                    muted: true,
                  ),
                ], gap: 2),
              ),
              Txt(fmtWeight((w['volume_kg'] as num).toDouble(), units, digits: 0), v: TV.bodyStrong, size: 14),
            ]),
          ),
      ],
    );
  }
}

class _OverallCard extends StatelessWidget {
  const _OverallCard(this.score, {required this.lifts});
  final int score, lifts;

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final t = tierFor(score), n = nextTier(score);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: t.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.color, width: 2),
      ),
      child: Col([
        RowX([
          Icon(Icons.shield_rounded, size: 44, color: t.color),
          Expanded(
            child: Col([const Txt('Overall strength', v: TV.label, muted: true), Txt(t.name, v: TV.title)], gap: 2),
          ),
          Txt('$score', v: TV.number, size: 30),
        ], gap: 12),
        Bar(value: tierProgress(score), color: t.color),
        Txt(
          n == null ? 'Legend: the top tier.' : '${n.min - score} points to ${n.name}${lifts < 5 ? ' · rank $lifts of 5 lifts to raise it' : ''}',
          v: TV.small,
          color: c.text,
        ),
      ]),
    );
  }
}
