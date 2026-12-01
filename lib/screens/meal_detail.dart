import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/nutrition.dart';
import '../ui/kit.dart';

class MealDetailScreen extends StatefulWidget {
  const MealDetailScreen({super.key, required this.date, required this.slot});
  final String date;
  final Slot slot;

  @override
  State<MealDetailScreen> createState() => _MealDetailScreenState();
}

class _MealDetailScreenState extends State<MealDetailScreen> {
  final today = todayKey();
  late Slot slot = widget.slot;
  List<FoodEntry> entries = [], yesterday = [];
  bool saving = false;
  final mealName = TextEditingController();
  final done = <String>{};
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await Future.wait([Repo.listEntries(widget.date), Repo.listEntries(addDays(widget.date, -1))]);
      if (!mounted) return;
      setState(() {
        entries = r[0];
        yesterday = r[1];
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  Future<void> change(FoodEntry e, double q) async {
    try {
      await Repo.updateQuantity(e.id, q);
    } catch (err) {
      if (mounted) showSnack(context, errorText(err));
    }
    load();
  }

  Future<void> remove(FoodEntry e) async {
    setState(() => entries.removeWhere((x) => x.id == e.id));
    try {
      await Repo.deleteEntry(e.id);
    } catch (err) {
      if (mounted) showSnack(context, errorText(err));
      load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final p = context.watch<AppState>().profile;
    final list = entries.where((e) => e.slot == slot).toList();
    final prev = yesterday.where((e) => e.slot == slot).toList();
    final tot = Totals.of(list);
    final kp = tot.protein * 4, kc = tot.carbs * 4, kf = tot.fat * 9;
    final ks = (kp + kc + kf) == 0 ? 1 : kp + kc + kf;
    int pct(double k) => tot.kcal == 0 ? 0 : (k / ks * 100).round();
    final key = '${widget.date}:${slot.name}';
    final isToday = widget.date == today;
    final fromPrev = list.isEmpty || isToday;
    final copied = done.contains('$key:copied');
    final canCopy = !copied && (!fromPrev || prev.isNotEmpty);
    final label = slot.label;

    Future<void> copy() async {
      try {
        if (fromPrev) {
          await Repo.copyDay(addDays(widget.date, -1), widget.date, slot: slot);
        } else {
          await Repo.copyDay(widget.date, today, slot: slot);
        }
        setState(() => done.add('$key:copied'));
        load();
      } catch (e) {
        if (context.mounted) showSnack(context, errorText(e));
      }
    }

    Future<void> confirmSave() async {
      try {
        await Repo.saveMeal(mealName.text.trim().isEmpty ? 'My ${label.toLowerCase()}' : mealName.text.trim(), list);
        setState(() {
          saving = false;
          done.add('$key:saved');
        });
      } catch (e) {
        if (context.mounted) showSnack(context, errorText(e));
      }
    }

    final copyLabel = copied
        ? 'Copied'
        : fromPrev
        ? (prev.isNotEmpty ? 'Repeat yesterday’s' : 'Nothing yesterday')
        : 'Copy to today';

    return MxPage(
      footer: Footer(
        child: Btn(
          'Add food to ${label.toLowerCase()}',
          icon: Icons.add_rounded,
          onTap: () async {
            await context.push('/food/log?date=${widget.date}&slot=${slot.name}');
            load();
          },
        ),
      ),
      children: [
        Header(label, subtitle: dayLabel(widget.date, long: true), back: true),
        Segmented(
          options: [for (final s in Slot.values) (s, s.label)],
          value: slot,
          onChanged: (s) => setState(() {
            slot = s;
            saving = false;
          }),
        ),
        ErrorNote(error),
        Box(
          radius: 22,
          child: Col([
            RowX([
              Expanded(
                child: Col([
                  const Txt('Meal total', v: TV.label, muted: true),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: fmtNum(tot.kcal), style: Txt.style(context, TV.display)),
                        TextSpan(
                          text: ' kcal',
                          style: Txt.style(context, TV.body, color: c.muted),
                        ),
                      ],
                    ),
                  ),
                ], gap: 4),
              ),
              if (p != null) Txt('${(tot.kcal / targetsFor(p).kcal * 100).round()}% of your daily target', v: TV.small, muted: true),
            ], cross: CrossAxisAlignment.end),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 12,
                child: Row(
                  children: [
                    if (tot.kcal == 0) Expanded(child: Container(color: c.surface2)),
                    for (final s in [(kp, c.accentInk), (kc, c.sky), (kf, c.flame)])
                      if (s.$1 > 0)
                        Expanded(
                          flex: (s.$1 * 10).round(),
                          child: Container(color: s.$2),
                        ),
                  ],
                ),
              ),
            ),
            RowX([
              for (final m in [('Protein', tot.protein, kp, c.accentInk), ('Carbs', tot.carbs, kc, c.sky), ('Fat', tot.fat, kf, c.flame)])
                Expanded(
                  child: Col([
                    RowX([
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: m.$4, shape: BoxShape.circle),
                      ),
                      Txt(m.$1, v: TV.small, muted: true),
                    ], gap: 6),
                    Txt('${round(m.$2, 1)} g', v: TV.number),
                    Txt('${pct(m.$3)}% of kcal', v: TV.small, muted: true),
                  ], gap: 2),
                ),
            ], gap: 10),
          ]),
        ),
        if (list.isNotEmpty)
          RowX([
            Expanded(
              child: Btn(
                done.contains('$key:saved') ? 'Saved to My meals' : 'Save as my meal',
                kind: BtnKind.secondary,
                height: 48,
                onTap: done.contains('$key:saved')
                    ? null
                    : () => setState(() {
                        saving = true;
                        if (mealName.text.isEmpty) mealName.text = 'My ${label.toLowerCase()}';
                      }),
              ),
            ),
            Expanded(
              child: Btn(copyLabel, kind: BtnKind.secondary, height: 48, onTap: canCopy ? copy : null),
            ),
          ], gap: 10),
        if (list.isEmpty && prev.isNotEmpty)
          Btn(copied ? 'Copied' : 'Repeat yesterday’s ${label.toLowerCase()}', kind: BtnKind.secondary, onTap: canCopy ? copy : null),
        if (saving)
          Box(
            highlight: true,
            child: Col([
              Field(label: 'Name this meal', controller: mealName, hint: 'e.g. Usual lunch', autofocus: true),
              RowX([
                Expanded(
                  child: Btn('Cancel', kind: BtnKind.secondary, height: 44, onTap: () => setState(() => saving = false)),
                ),
                Expanded(child: Btn('Save', height: 44, onTap: confirmSave)),
              ], gap: 10),
            ]),
          ),
        RowX([const Expanded(child: Txt('Foods', v: TV.h2)), Txt('${list.length} ${list.length == 1 ? 'food' : 'foods'}', v: TV.small, muted: true)]),
        if (list.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.line),
            ),
            child: Col([
              Txt('Nothing logged for ${label.toLowerCase()}', v: TV.bodyStrong, align: TextAlign.center),
              const Txt('Add foods and the totals update on their own.', v: TV.small, muted: true, align: TextAlign.center),
            ], gap: 6),
          ),
        for (final e in list)
          Box(
            padding: const EdgeInsets.all(12),
            child: Col([
              RowX([
                Expanded(
                  child: Col([
                    Txt(e.name, v: TV.bodyStrong),
                    Txt(
                      'P ${round(e.protein * e.quantity, 1)} g · C ${round(e.carbs * e.quantity, 1)} g · F ${round(e.fat * e.quantity, 1)} g',
                      v: TV.small,
                      muted: true,
                    ),
                  ], gap: 2),
                ),
                Txt('${fmtNum(e.kcal * e.quantity)} kcal', v: TV.bodyStrong),
              ], cross: CrossAxisAlignment.start),
              RowX([
                SquareButton(label: 'Less ${e.name}', text: '−', size: 44, onTap: () => change(e, (e.quantity - 0.25).clamp(0.25, 50))),
                Expanded(
                  child: Txt('${round(e.quantity, 2)} × ${e.serving}', v: TV.small, align: TextAlign.center),
                ),
                SquareButton(label: 'More ${e.name}', text: '+', size: 44, onTap: () => change(e, e.quantity + 0.25)),
                SquareButton(label: 'Remove ${e.name}', icon: Icons.delete_outline_rounded, size: 44, danger: true, onTap: () => remove(e)),
              ], gap: 8),
            ]),
          ),
      ],
    );
  }
}
