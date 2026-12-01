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

class FoodDiaryScreen extends StatefulWidget {
  const FoodDiaryScreen({super.key, required this.date});
  final String date;

  @override
  State<FoodDiaryScreen> createState() => _FoodDiaryScreenState();
}

class _FoodDiaryScreenState extends State<FoodDiaryScreen> {
  final today = todayKey();
  late String sel = widget.date.compareTo(today) <= 0 ? widget.date : today;
  late String anchor = mondayOf(sel);
  List<FoodEntry> week = [], prevDay = [];
  Map<String, int> water = {};
  String? copied, error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final end = addDays(anchor, 6);
      final r = await Future.wait([Repo.listEntries(anchor, end), Repo.listEntries(addDays(sel, -1)), Repo.water(anchor, end)]);
      if (!mounted) return;
      setState(() {
        week = r[0] as List<FoodEntry>;
        prevDay = r[1] as List<FoodEntry>;
        water = r[2] as Map<String, int>;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  void select(String d) {
    setState(() => sel = d);
    load();
  }

  void moveWeek(int dir) {
    final a = addDays(anchor, 7 * dir);
    setState(() {
      anchor = a;
      sel = dir < 0 ? addDays(a, 6) : (a.compareTo(today) > 0 ? today : a);
    });
    load();
  }

  Future<void> go(String path) async {
    await context.push(path);
    load();
  }

  Future<void> copyPrev() async {
    try {
      await Repo.copyDay(addDays(sel, -1), sel);
      setState(() => copied = sel);
      await load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AppState>().profile;
    if (p == null) return const SizedBox.shrink();
    final c = context.mx;
    final units = context.watch<AppSettings>().units;
    final t = targetsFor(p);
    final day = week.where((e) => e.date == sel).toList();
    final tot = Totals.of(day);
    final diff = (tot.kcal - t.kcal).round();
    final within = diff.abs() <= t.kcal * 0.1;
    final status = day.isEmpty
        ? 'Not logged'
        : within
        ? 'On target'
        : diff < 0
        ? '${fmtNum(-diff)} under'
        : '${fmtNum(diff)} over';
    final days = [for (var i = 0; i < 7; i++) addDays(anchor, i)];
    final logged = days.where((d) => d.compareTo(today) <= 0 && week.any((e) => e.date == d)).toList();
    final avg = logged.isEmpty ? 0 : logged.map((d) => Totals.of(week.where((e) => e.date == d)).kcal).reduce((a, b) => a + b) / logged.length;
    final noNext = addDays(anchor, 7).compareTo(today) > 0;
    final canCopy = prevDay.isNotEmpty && copied != sel;
    final fmt = DateFormat('d MMM');

    return MxPage(
      onRefresh: load,
      children: [
        Header(
          'Food diary',
          back: true,
          trailing: Btn(
            'Today',
            kind: BtnKind.secondary,
            height: 44,
            expand: false,
            onTap: () {
              setState(() {
                sel = today;
                anchor = mondayOf(today);
              });
              load();
            },
          ),
        ),
        RowX([
          RoundButton(icon: Icons.chevron_left_rounded, label: 'Previous week', onTap: () => moveWeek(-1)),
          Expanded(
            child: Txt(
              '${fmt.format(fromKey(anchor))} – ${DateFormat('d MMM y').format(fromKey(addDays(anchor, 6)))}',
              v: TV.bodyStrong,
              size: 14,
              align: TextAlign.center,
            ),
          ),
          Opacity(
            opacity: noNext ? 0.3 : 1,
            child: RoundButton(icon: Icons.chevron_right_rounded, label: 'Next week', onTap: noNext ? null : () => moveWeek(1)),
          ),
        ]),
        Row(
          children: [
            for (final (i, d) in days.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final future = d.compareTo(today) > 0, on = d == sel;
                    final list = week.where((e) => e.date == d);
                    final pct = Totals.of(list).kcal / t.kcal;
                    final dot = list.isEmpty ? Colors.transparent : (pct >= 0.9 && pct <= 1.1 ? c.accentInk : c.flame);
                    return Opacity(
                      opacity: future ? 0.35 : 1,
                      child: Semantics(
                        button: true,
                        selected: on,
                        label: DateFormat('EEEE d MMMM').format(fromKey(d)),
                        excludeSemantics: true,
                        child: Material(
                          color: on ? c.strong : c.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: on ? BorderSide.none : BorderSide(color: c.line),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: future ? null : () => select(d),
                            child: SizedBox(
                              height: 72,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Txt(weekdayLetter(d), v: TV.small, size: 11, color: on ? c.onStrong : c.muted),
                                  Txt('${fromKey(d).day}', v: TV.number, size: 17, color: on ? c.onStrong : c.text),
                                  const SizedBox(height: 2),
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
        ErrorNote(error),
        Box(
          radius: 22,
          child: Col([
            RowX([
              Expanded(
                child: Col([
                  Txt(dayLabel(sel, long: true), v: TV.label, muted: true),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: fmtNum(tot.kcal), style: Txt.style(context, TV.title, size: 32)),
                        TextSpan(
                          text: ' / ${fmtNum(t.kcal)} kcal',
                          style: Txt.style(context, TV.small, color: c.muted),
                        ),
                      ],
                    ),
                  ),
                ], gap: 4),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: day.isEmpty
                      ? c.surface2
                      : within
                      ? c.accentSoft
                      : c.flameSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Txt(
                  status,
                  v: TV.small,
                  color: day.isEmpty
                      ? c.muted
                      : within
                      ? c.accentInk
                      : c.flame,
                ),
              ),
            ], cross: CrossAxisAlignment.start),
            Bar(value: tot.kcal / t.kcal, color: within ? c.accentInk : c.flame, height: 10),
            RowX([
              for (final m in [('Protein', tot.protein, t.protein), ('Carbs', tot.carbs, t.carbs), ('Fat', tot.fat, t.fat)])
                Expanded(
                  child: Col([
                    Txt(m.$1, v: TV.small, muted: true),
                    Txt('${m.$2.round()} / ${m.$3} g', v: TV.bodyStrong, size: 14),
                    Bar(value: m.$2 / m.$3, height: 5),
                  ], gap: 4),
                ),
            ], gap: 10),
            Txt(logged.isEmpty ? 'No days logged this week' : 'Week average ${fmtNum(avg)} kcal · ${logged.length} of 7 days logged', v: TV.small, muted: true),
          ]),
        ),
        RowX([
          Expanded(
            child: Box(
              padding: const EdgeInsets.all(14),
              onTap: () => go('/water'),
              child: RowX([
                Icon(Icons.water_drop_outlined, color: c.sky),
                Expanded(
                  child: Col([
                    const Txt('Water', v: TV.small, muted: true),
                    Txt('${fmtVolume(water[sel] ?? 0, units)} / ${fmtVolume(waterGoalMl(p.weightKg), units)}', v: TV.bodyStrong, size: 14),
                  ], gap: 2),
                ),
              ], gap: 10),
            ),
          ),
          Expanded(
            child: Box(
              padding: const EdgeInsets.all(14),
              color: canCopy ? c.surface : c.surface2,
              onTap: canCopy ? copyPrev : null,
              child: RowX([
                Icon(Icons.content_copy_rounded, size: 20, color: canCopy ? c.text : c.muted),
                Expanded(
                  child: Col([
                    Txt(
                      prevDay.isEmpty ? 'Nothing the day before' : '${fmtNum(Totals.of(prevDay).kcal)} kcal day before',
                      v: TV.small,
                      muted: true,
                      maxLines: 1,
                    ),
                    Txt(copied == sel ? 'Copied' : 'Copy previous day', v: TV.bodyStrong, size: 14, color: canCopy ? c.text : c.muted),
                  ], gap: 2),
                ),
              ], gap: 10),
            ),
          ),
        ], gap: 10),
        for (final slot in Slot.values)
          Builder(
            builder: (context) {
              final list = day.where((e) => e.slot == slot).toList();
              return Box(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      onTap: () => go('/food/meal?date=$sel&slot=${slot.name}'),
                      child: Container(
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: c.line)),
                        ),
                        child: RowX([
                          Expanded(child: Txt(slot.label, v: TV.bodyStrong, size: 16)),
                          Txt('${fmtNum(Totals.of(list).kcal)} kcal', v: TV.bodyStrong, size: 14),
                          Icon(Icons.chevron_right_rounded, color: c.muted, size: 18),
                        ], gap: 6),
                      ),
                    ),
                    if (list.isEmpty)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Txt('Nothing logged', v: TV.small, muted: true),
                      ),
                    for (final e in list)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: RowX([
                          Expanded(
                            child: Col([
                              Txt(e.name, v: TV.bodyStrong, size: 14),
                              Txt('${e.quantity != 1 ? '${round(e.quantity, 2)} × ' : ''}${e.serving}', v: TV.small, muted: true),
                            ], gap: 2),
                          ),
                          Txt('${fmtNum(e.kcal * e.quantity)} kcal', v: TV.small, muted: true),
                        ]),
                      ),
                    InkWell(
                      onTap: () => go('/food/log?date=$sel&slot=${slot.name}'),
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: RowX([
                          Icon(Icons.add_rounded, size: 18, color: c.accentInk),
                          Txt('Add food', v: TV.bodyStrong, size: 14, color: c.accentInk),
                        ], gap: 8),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
