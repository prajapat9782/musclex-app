import 'dart:math';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/foods.dart';
import '../logic/nutrition.dart';
import '../ui/kit.dart';

/// Suggested meals: share of the daily target, time, and foods.
const _plan = {
  Slot.breakfast: (0.25, '7:30', ['oats', 'whey', 'banana', 'pb']),
  Slot.lunch: (0.35, '13:00', ['chicken', 'rice', 'avocado', 'greens']),
  Slot.snack: (0.10, '16:30', ['yogurt', 'berries', 'honey']),
  Slot.dinner: (0.30, '20:00', ['salmon', 'sweetpotato', 'broccoli']),
};

List<Food> suggestion(Slot slot, int dailyKcal) {
  final (share, _, refs) = _plan[slot]!;
  final foods = refs.map(starterFood).toList();
  final base = foods.fold<double>(0, (a, f) => a + f.kcal);
  final factor = dailyKcal * share / base;
  return [for (final f in foods) f.withQty(max(0.5, (factor * 4).round() / 4))];
}

class MealsScreen extends StatefulWidget {
  const MealsScreen({super.key});

  @override
  State<MealsScreen> createState() => _MealsScreenState();
}

class _MealsScreenState extends State<MealsScreen> {
  final today = todayKey();
  List<FoodEntry> entries = [];
  int water = 0;
  Slot? logging;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await Future.wait([Repo.listEntries(today), Repo.water(today)]);
      if (!mounted) return;
      setState(() {
        entries = r[0] as List<FoodEntry>;
        water = (r[1] as Map<String, int>)[today] ?? 0;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  Future<void> go(String path) async {
    await context.push(path);
    load();
  }

  Future<void> logSuggested(Slot slot, int kcal) async {
    setState(() => logging = slot);
    try {
      await Repo.addEntries(today, slot, suggestion(slot, kcal));
      await load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
    if (mounted) setState(() => logging = null);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final p = app.profile;
    if (p == null) return const SizedBox.shrink();
    final c = context.mx;
    final units = context.watch<AppSettings>().units;
    final t = targetsFor(p);
    final g = goalOf(p.goal);
    final tot = Totals.of(entries);
    final left = t.kcal - tot.kcal;
    final waterGoal = waterGoalMl(p.weightKg);

    Widget macro(String label, double have, int goal, Color color) => Expanded(
      child: Col([
        RowX([
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          Txt(label, v: TV.small, muted: true),
        ], gap: 6),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '${have.round()}', style: Txt.style(context, TV.number, size: 17)),
              TextSpan(
                text: ' / $goal g',
                style: Txt.style(context, TV.small, color: c.muted),
              ),
            ],
          ),
        ),
        Bar(value: have / goal, color: color, height: 6),
      ], gap: 6),
    );

    return MxPage(
      onRefresh: load,
      children: [
        RowX([
          Expanded(
            child: Col([
              const Txt('Meal plan', v: TV.title),
              Txt(
                '${fmtWeight(p.weightKg, units)} · ${fmtHeight(p.heightCm, units)} · ${activityOf(p.activity).label} · Maintenance ≈ ${fmtNum(t.maintenance)} kcal',
                v: TV.small,
                muted: true,
              ),
            ], gap: 4),
          ),
          Btn('History', kind: BtnKind.secondary, icon: Icons.calendar_month_outlined, height: 44, expand: false, onTap: () => go('/food/diary?date=$today')),
        ], cross: CrossAxisAlignment.start),
        ErrorNote(error),
        const Txt('Your goal', v: TV.label, muted: true),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final x in goals) ChipBtn(x.short, selected: x.id == p.goal, onTap: () => app.update((p) => p.goal = x.id))],
        ),
        Box(
          padding: const EdgeInsets.all(20),
          radius: 24,
          child: Col([
            RowX([
              Expanded(
                child: Col([
                  const Txt('Daily target', v: TV.label, muted: true),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: fmtNum(t.kcal), style: Txt.style(context, TV.display, size: 46)),
                        TextSpan(
                          text: ' kcal',
                          style: Txt.style(context, TV.body, color: c.muted),
                        ),
                      ],
                    ),
                  ),
                ], gap: 4),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(10)),
                child: Txt(g.adj == 0 ? 'Maintenance' : '${g.adj > 0 ? '+' : '−'}${g.adj.abs()} kcal', v: TV.small, color: c.onAccent),
              ),
            ], cross: CrossAxisAlignment.start),
            Txt(g.why, v: TV.small, muted: true),
            RowX([
              Expanded(child: Txt('Eaten ${fmtNum(tot.kcal)} kcal', v: TV.bodyStrong, size: 13)),
              Txt(left >= 0 ? '${fmtNum(left)} left' : '${fmtNum(-left)} over', v: TV.small, muted: true),
            ]),
            Bar(value: tot.kcal / t.kcal, color: left >= 0 ? c.accentInk : c.flame, height: 10),
            RowX([
              macro('Protein', tot.protein, t.protein, c.accentInk),
              macro('Carbs', tot.carbs, t.carbs, c.sky),
              macro('Fat', tot.fat, t.fat, c.flame),
            ], gap: 10),
          ], gap: 14),
        ),
        Box(
          onTap: () => go('/water'),
          child: RowX([
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: c.surface2, shape: BoxShape.circle),
              child: Icon(Icons.water_drop_outlined, color: c.sky),
            ),
            Expanded(
              child: Col([
                RowX([
                  const Expanded(child: Txt('Water', v: TV.bodyStrong, size: 14)),
                  Txt('${fmtVolume(water, units)} of ${fmtVolume(waterGoal, units)}', v: TV.small, muted: true),
                ]),
                Bar(value: water / waterGoal, color: c.sky, height: 6),
              ], gap: 6),
            ),
            Icon(Icons.chevron_right_rounded, color: c.muted),
          ], gap: 14),
        ),
        const Txt('Today’s meals', v: TV.h2),
        for (final slot in Slot.values)
          Builder(
            builder: (context) {
              final logged = entries.where((e) => e.slot == slot).toList();
              final items = logged.isNotEmpty ? logged : suggestion(slot, t.kcal);
              final st = Totals.of(items);
              return Box(
                padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
                radius: 16,
                child: RowX([
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => go('/food/meal?date=$today&slot=${slot.name}'),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Col([
                          Txt('${slot.label} · ${logged.isNotEmpty ? 'Logged' : 'Suggested · ${_plan[slot]!.$2}'}', v: TV.small, muted: true),
                          Txt(items.map((i) => i.name).join(', '), v: TV.bodyStrong, maxLines: 1),
                          Txt('${fmtNum(st.kcal)} kcal · ${st.protein.round()} g protein', v: TV.small, muted: true),
                        ], gap: 2),
                      ),
                    ),
                  ),
                  if (logged.isNotEmpty)
                    Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(10)),
                      child: RowX([Icon(Icons.check_rounded, size: 16, color: c.accentInk), Txt('Logged', v: TV.small, color: c.accentInk)], gap: 4),
                    )
                  else
                    Btn(
                      logging == slot ? '…' : 'Log',
                      kind: BtnKind.secondary,
                      height: 44,
                      expand: false,
                      onTap: logging == null ? () => logSuggested(slot, t.kcal) : null,
                    ),
                ], gap: 10),
              );
            },
          ),
        Btn('Log something else', kind: BtnKind.secondary, icon: Icons.add_rounded, onTap: () => go('/food/log?date=$today&slot=snack')),
      ],
    );
  }
}
