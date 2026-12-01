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
import '../ui/kit.dart';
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
  Map<String, double> records = {};
  List<Exercise> exercises = [];
  String? error;
  final weightKey = GlobalKey<WeightSectionState>();
  final photosKey = GlobalKey<PhotosSectionState>();

  Future<void> refresh() async {
    await Future.wait([load(), weightKey.currentState?.load() ?? Future.value(), photosKey.currentState?.load() ?? Future.value()]);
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
        Repo.bestWeights(),
        Repo.exercises(),
      ]);
      if (!mounted) return;
      setState(() {
        entries = r[0] as List<FoodEntry>;
        water = r[1] as Map<String, int>;
        workouts = r[2] as List<Map<String, dynamic>>;
        records = r[3] as Map<String, double>;
        exercises = r[4] as List<Exercise>;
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
    final top = (records.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(5);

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
        const Txt('Personal records', v: TV.h2),
        if (top.isEmpty) const Txt('Finish a workout with weights to set your first records.', muted: true),
        for (final r in top)
          Box(
            padding: const EdgeInsets.all(14),
            radius: 16,
            child: RowX([
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.fitness_center_rounded, color: c.accentInk),
              ),
              Expanded(child: Txt(names[r.key] ?? r.key, v: TV.bodyStrong)),
              Txt(fmtWeight(r.value, units), v: TV.number, size: 18),
            ], gap: 14),
          ),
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
