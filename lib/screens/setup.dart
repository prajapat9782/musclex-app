import 'dart:math';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../logic/nutrition.dart';
import '../ui/game.dart';
import '../ui/kit.dart';

/// Six-step profile setup; also used to edit the profile later.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, this.edit = false});
  final bool edit;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  static const steps = 6;
  late final Profile p = context.read<AppState>().profile?.copy() ?? Profile();
  late final name = TextEditingController(text: p.name);
  int step = 1;
  bool saving = false;
  String? error;

  double clamp(double v, double lo, double hi) => min(hi, max(lo, v));

  Future<void> finish() async {
    final units = context.read<AppSettings>().units;
    setState(() {
      saving = true;
      error = null;
    });
    p
      ..name = name.text.trim()
      ..units = units.name;
    try {
      await context.read<AppState>().save(p);
      if (mounted && widget.edit) context.pop();
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final units = context.watch<AppSettings>().units;
    final imp = units == Units.imperial;
    final t = targetsFor(p);

    Widget weight(String label, bool target) {
      final v = target ? p.targetKg : p.weightKg;
      void set(double x) => setState(() => target ? p.targetKg = x : p.weightKg = x);
      final step = imp ? kgPerLb : 0.5;
      return Stepper2(
        label: label,
        value: imp ? '${(v / kgPerLb).round()}' : v.toStringAsFixed(1),
        unit: imp ? 'lb' : 'kg',
        onDec: () => set(clamp(v - step, 35, 250)),
        onInc: () => set(clamp(v + step, 35, 250)),
      );
    }

    final body = switch (step) {
      1 => [
        _intro('Let’s get to know you', 'We use this to calculate your calories. You can change it anytime.'),
        Field(label: 'What should we call you?', controller: name, hint: 'Your first name', autofill: const [AutofillHints.givenName]),
        const Txt('Sex (for the calorie formula)', v: TV.small, muted: true),
        Segmented(options: const [('male', 'Male'), ('female', 'Female')], value: p.sex, onChanged: (v) => setState(() => p.sex = v)),
        Stepper2(
          label: 'Age',
          value: '${p.age}',
          unit: 'years',
          onDec: () => setState(() => p.age = max(14, p.age - 1)),
          onInc: () => setState(() => p.age = min(90, p.age + 1)),
        ),
        CountryField(value: p.country, onChanged: (v) => setState(() => p.country = v)),
      ],
      2 => [
        _intro('Your body today', 'Your starting point. Progress is measured from here.'),
        Segmented(
          options: const [(Units.metric, 'Metric · kg, cm'), (Units.imperial, 'Imperial · lb, ft')],
          value: units,
          onChanged: (u) => context.read<AppSettings>().setUnits(u),
        ),
        Stepper2(
          label: 'Height',
          value: imp ? fmtHeight(p.heightCm, units) : '${p.heightCm.round()}',
          unit: imp ? null : 'cm',
          onDec: () => setState(() => p.heightCm = clamp(p.heightCm - (imp ? cmPerIn : 1), 120, 230)),
          onInc: () => setState(() => p.heightCm = clamp(p.heightCm + (imp ? cmPerIn : 1), 120, 230)),
        ),
        weight('Current weight', false),
        weight('Target weight', true),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(16)),
          child: Txt(
            'BMI ${(p.weightKg / pow(p.heightCm / 100, 2)).toStringAsFixed(1)} · '
            '${(p.targetKg - p.weightKg).abs() < 0.05 ? 'Target equals current weight' : '${p.targetKg > p.weightKg ? '+' : '−'}${fmtWeight((p.targetKg - p.weightKg).abs(), units)} to your target'}',
          ),
        ),
      ],
      3 => [
        _intro('What’s your goal?', 'This sets your calories, protein and training focus.'),
        for (final g in goals) OptionCard(title: g.label, desc: g.desc, selected: p.goal == g.id, onTap: () => setState(() => p.goal = g.id)),
      ],
      4 => [
        _intro('How do you train?', 'Your daily activity outside the gym matters too.'),
        const Txt('Daily activity', v: TV.small, muted: true),
        for (final a in activities) OptionCard(title: a.label, desc: a.desc, selected: p.activity == a.id, onTap: () => setState(() => p.activity = a.id)),
        const Txt('Experience', v: TV.small, muted: true),
        Segmented(
          options: const [('beginner', 'Beginner'), ('intermediate', 'Intermediate'), ('advanced', 'Advanced')],
          value: p.level,
          onChanged: (v) => setState(() => p.level = v),
        ),
        const Txt('Workouts per week', v: TV.small, muted: true),
        Segmented(options: [for (var d = 2; d <= 7; d++) (d, '$d')], value: p.daysPerWeek, onChanged: (v) => setState(() => p.daysPerWeek = v)),
      ],
      5 => [
        _intro('Stay in the know', 'Pick the gym & health news you care about. We’ll save it for your feed.'),
        RowX([
          Expanded(child: Txt('${p.newsTopics.length} selected', v: TV.small, muted: true)),
          TextButton(
            onPressed: () => setState(() => p.newsTopics = p.newsTopics.length == kNewsTopics.length ? [] : [...kNewsTopics]),
            child: Txt(p.newsTopics.length == kNewsTopics.length ? 'Clear all' : 'Select all', v: TV.bodyStrong, color: c.accentInk),
          ),
        ]),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final topic in kNewsTopics)
              ChipBtn(
                topic,
                selected: p.newsTopics.contains(topic),
                onTap: () => setState(() {
                  p.newsTopics.contains(topic) ? p.newsTopics.remove(topic) : p.newsTopics.add(topic);
                }),
              ),
          ],
        ),
      ],
      _ => [
        _intro(
          name.text.trim().isEmpty ? 'Your plan is ready' : '${name.text.trim()}, your plan is ready',
          'Built from your answers. Adjust anytime in Profile.',
        ),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(24)),
          child: Col([
            Txt('Daily calories · ${goalOf(p.goal).label}', v: TV.label, color: c.onAccent),
            Txt(fmtNum(t.kcal), v: TV.display, size: 52, color: c.onAccent),
            Txt('Maintenance ${fmtNum(t.maintenance)} kcal · BMR ${fmtNum(t.bmr)} kcal', v: TV.small, color: c.onAccent),
          ], gap: 6),
        ),
        RowX([
          for (final m in [('Protein', t.protein), ('Carbs', t.carbs), ('Fat', t.fat)])
            Expanded(
              child: Box(
                padding: const EdgeInsets.all(14),
                child: Col([Txt(m.$1, v: TV.small, muted: true), Txt('${m.$2} g', v: TV.number)], gap: 2),
              ),
            ),
        ], gap: 10),
        Box(
          child: Col([
            _line(context, Icons.schedule_rounded, timelineFor(p, units)),
            _line(context, Icons.fitness_center_rounded, '${p.daysPerWeek} workouts a week · ${trainingSplit(p.daysPerWeek)} · ${p.level} program'),
            _line(
              context,
              Icons.water_drop_outlined,
              'Daily habits: ${fmtVolume(waterGoalMl(p.weightKg), units)} water, 8 h sleep, ${t.protein} g protein, 10,000 steps',
            ),
          ]),
        ),
        const Txt('Calories use the Mifflin-St Jeor formula. General guidance, not medical advice.', v: TV.small, muted: true),
      ],
    };

    return PopScope(
      canPop: step == 1 && widget.edit,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && step > 1) setState(() => step--);
      },
      child: MxPage(
        footer: Footer(
          child: Col([
            ErrorNote(error),
            step < steps
                ? Btn('Continue', onTap: () => setState(() => step++))
                : Btn(widget.edit ? 'Save changes' : 'Start training', onTap: finish, loading: saving),
          ]),
        ),
        children: [
          RowX([
            RoundButton(
              icon: Icons.arrow_back_rounded,
              label: 'Back',
              onTap: () {
                if (step > 1) {
                  setState(() => step--);
                } else if (widget.edit) {
                  context.pop();
                } else {
                  context.read<AppState>().signOut();
                }
              },
            ),
            Expanded(
              child: Semantics(
                label: 'Step $step of $steps',
                child: Row(
                  children: [
                    for (var i = 0; i < steps; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(color: i < step ? c.accentInk : c.line, borderRadius: BorderRadius.circular(3)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Txt('$step / $steps', v: TV.small, muted: true),
          ]),
          ...body,
        ],
      ),
    );
  }

  Widget _intro(String title, String sub) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Col([Txt(title, v: TV.title, size: 30), Txt(sub, muted: true)], gap: 8),
  );

  Widget _line(BuildContext context, IconData icon, String text) =>
      RowX([Icon(icon, size: 20, color: context.mx.accentInk), Expanded(child: Txt(text))], cross: CrossAxisAlignment.start);
}
