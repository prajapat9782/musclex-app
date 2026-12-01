import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/nutrition.dart';
import '../ui/kit.dart';

class WaterScreen extends StatefulWidget {
  const WaterScreen({super.key});

  @override
  State<WaterScreen> createState() => _WaterScreenState();
}

class _WaterScreenState extends State<WaterScreen> {
  final today = todayKey();
  late final from = addDays(today, -6);
  Map<String, int> days = {};
  final undo = <int>[];
  String? error;

  @override
  void initState() {
    super.initState();
    Repo.water(from, today)
        .then((v) {
          if (mounted) setState(() => days = v);
        })
        .catchError((Object e) {
          if (mounted) setState(() => error = errorText(e));
        });
  }

  Future<void> change(int delta) async {
    final next = max(0, (days[today] ?? 0) + delta);
    setState(() => days[today] = next);
    try {
      await Repo.setWater(today, next);
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final units = context.watch<AppSettings>().units;
    final goal = waterGoalMl(context.watch<AppState>().profile?.weightKg ?? 72);
    final ml = days[today] ?? 0;
    String small(int v) => units == Units.imperial ? '${(v * 0.033814).round()} oz' : '$v ml';
    final week = [for (var i = 0; i < 7; i++) addDays(from, i)];
    final hit = week.where((d) => (days[d] ?? 0) >= goal).length;

    return MxPage(
      children: [
        const Header('Water', subtitle: 'Today · goal based on your body weight', back: true),
        ErrorNote(error),
        Center(
          child: Semantics(
            label: '${fmtVolume(ml, units)} of ${fmtVolume(goal, units)} today',
            excludeSemantics: true,
            child: SizedBox.square(
              dimension: 220,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(value: min(1, ml / goal), strokeWidth: 18, color: c.sky, backgroundColor: c.surface2, strokeCap: StrokeCap.round),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.water_drop_outlined, color: c.sky, size: 26),
                      Txt(fmtVolume(ml, units), v: TV.display),
                      Txt('of ${fmtVolume(goal, units)}', v: TV.small, muted: true),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: ml >= goal ? c.accentSoft : c.surface, borderRadius: BorderRadius.circular(10)),
            child: Txt(
              ml >= goal ? 'Goal reached — nice work' : '${fmtVolume(goal - ml, units)} to go',
              v: TV.bodyStrong,
              color: ml >= goal ? c.accentInk : c.text,
            ),
          ),
        ),
        RowX([
          for (final (v, name) in [(250, 'Glass'), (500, 'Bottle'), (750, 'Shaker')])
            Expanded(
              child: Box(
                padding: const EdgeInsets.symmetric(vertical: 18),
                radius: 18,
                onTap: () {
                  undo.add(v);
                  change(v);
                },
                child: Col([Txt('+${small(v)}', v: TV.number, align: TextAlign.center), Txt(name, v: TV.small, muted: true, align: TextAlign.center)], gap: 4),
              ),
            ),
        ], gap: 10),
        Btn(
          undo.isEmpty ? 'Undo last' : 'Undo last (−${small(undo.last)})',
          kind: BtnKind.secondary,
          height: 48,
          onTap: undo.isEmpty ? null : () => change(-undo.removeLast()),
        ),
        Box(
          child: Col([
            RowX([const Expanded(child: Txt('Last 7 days', v: TV.h2)), Txt('Goal hit $hit of 7 days', v: TV.small, muted: true)]),
            SizedBox(
              height: 130,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, d) in week.indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            height: max(4, min(100, (days[d] ?? 0) / goal * 90)).toDouble(),
                            decoration: BoxDecoration(
                              color: (days[d] ?? 0) >= goal ? c.sky : c.surface2,
                              borderRadius: BorderRadius.circular(6),
                              border: d == today && (days[d] ?? 0) < goal ? Border.all(color: c.sky, width: 2) : null,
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
            Txt('Full bar = daily goal of ${fmtVolume(goal, units)}', v: TV.small, muted: true),
          ]),
        ),
      ],
    );
  }
}
