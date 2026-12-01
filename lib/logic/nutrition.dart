import 'dart:math';

import '../app/theme.dart';
import '../data/models.dart';

class Goal {
  const Goal(this.id, this.label, this.short, this.desc, this.adj, this.proteinPerKg, this.ratePerWeek, this.why);
  final String id, label, short, desc, why;
  final int adj;
  final double proteinPerKg, ratePerWeek;
}

const goals = [
  Goal(
    'lose',
    'Lose weight',
    'Lose weight',
    'Burn fat with a steady calorie deficit.',
    -500,
    2.2,
    0.5,
    'A 500 kcal daily deficit targets about 0.5 kg of fat loss per week. High protein protects your muscle while you cut.',
  ),
  Goal(
    'gain',
    'Gain weight',
    'Gain weight',
    'Add healthy mass with a calorie surplus.',
    500,
    1.8,
    0.5,
    'A 500 kcal surplus supports steady gain of roughly 0.5 kg per week. Prioritise whole-food calories.',
  ),
  Goal(
    'muscle',
    'Build muscle',
    'Build muscle',
    'Lean bulk — grow muscle, limit fat gain.',
    300,
    2.0,
    0.25,
    'A lean 300 kcal surplus fuels muscle growth while keeping fat gain low. Pair it with progressive overload.',
  ),
  Goal(
    'maintain',
    'Maintain',
    'Maintain',
    'Hold your weight and keep performing.',
    0,
    1.6,
    0,
    'Eat at maintenance to hold your weight steady while you keep training and performing.',
  ),
  Goal(
    'recomp',
    'Body recomposition',
    'Recomp',
    'Lose fat and build muscle at the same time.',
    -200,
    2.2,
    0,
    'A small deficit with very high protein lets you lose fat and build muscle at the same time.',
  ),
];

class Activity {
  const Activity(this.id, this.label, this.desc, this.factor);
  final String id, label, desc;
  final double factor;
}

const activities = [
  Activity('sedentary', 'Mostly sitting', 'Desk job, little walking', 1.2),
  Activity('light', 'Lightly active', 'Some walking, on your feet at times', 1.375),
  Activity('moderate', 'Moderately active', 'On your feet most of the day', 1.55),
  Activity('very', 'Very active', 'Physical job or lots of movement', 1.725),
  Activity('athlete', 'Athlete', 'Twice-a-day training or heavy labour', 1.9),
];

Goal goalOf(String id) => goals.firstWhere((g) => g.id == id, orElse: () => goals[2]);
Activity activityOf(String id) => activities.firstWhere((a) => a.id == id, orElse: () => activities[2]);

/// Mifflin-St Jeor basal metabolic rate (kcal/day).
double bmr(Profile p) => 10 * p.weightKg + 6.25 * p.heightCm - 5 * p.age + (p.sex == 'male' ? 5 : -161);

class Targets {
  const Targets(this.kcal, this.protein, this.carbs, this.fat, this.maintenance, this.bmr);
  final int kcal, protein, carbs, fat, maintenance, bmr;
}

Targets targetsFor(Profile p, {String? goal}) {
  final g = goalOf(goal ?? p.goal);
  final maint = bmr(p) * activityOf(p.activity).factor;
  final floor = p.sex == 'male' ? 1500 : 1200;
  final kcal = max(floor, ((maint + g.adj) / 10).round() * 10);
  final protein = (g.proteinPerKg * p.weightKg).round();
  final fat = (kcal * 0.25 / 9).round();
  final carbs = max(0, ((kcal - protein * 4 - fat * 9) / 4).round());
  return Targets(kcal, protein, carbs, fat, maint.round(), bmr(p).round());
}

/// ~35 ml per kg body weight, rounded to a glass, minimum 1.5 L.
int waterGoalMl(double weightKg) => max(1500, (weightKg * 35 / 250).round() * 250);

String trainingSplit(int days) {
  if (days <= 3) return 'Full body';
  if (days == 4) return 'Upper / Lower split';
  if (days == 5) return 'Push / Pull / Legs + Upper / Lower';
  if (days == 6) return 'Push / Pull / Legs ×2';
  return 'Push / Pull / Legs ×2 + active recovery';
}

String timelineFor(Profile p, Units u) {
  final g = goalOf(p.goal);
  final diff = ((p.targetKg - p.weightKg) * 10).round() / 10;
  if (g.ratePerWeek == 0) {
    return g.id == 'maintain'
        ? 'Hold around ${fmtWeight(p.weightKg, u)} while you build strength.'
        : 'Expect scale weight to stay similar while body fat drops — track photos and measurements.';
  }
  final wrongWay = (g.id == 'lose' && diff >= 0) || (g.id != 'lose' && diff <= 0);
  if (wrongWay) return 'Your target weight doesn’t match this goal yet — adjust it for a timeline.';
  final weeks = (diff.abs() / g.ratePerWeek).ceil();
  return 'Reach ${fmtWeight(p.targetKg, u)} in about $weeks weeks at ${fmtWeight(g.ratePerWeek, u)} per week.';
}

// ---- units ------------------------------------------------------------------

const kgPerLb = 0.45359237;
const cmPerIn = 2.54;

String fmtWeight(double kg, Units u, {int digits = 1}) => u == Units.imperial ? '${round(kg / kgPerLb, digits)} lb' : '${round(kg, digits)} kg';

String fmtHeight(double cm, Units u) {
  if (u == Units.imperial) {
    final inches = (cm / cmPerIn).round();
    return '${inches ~/ 12}′ ${inches % 12}″';
  }
  return '${cm.round()} cm';
}

String fmtVolume(int ml, Units u) => u == Units.imperial ? '${(ml * 0.033814).round()} oz' : '${(ml / 1000).toStringAsFixed(ml % 1000 == 0 ? 1 : 2)} L';

/// Rounds and drops a trailing ".0".
String round(double n, [int digits = 0]) {
  final s = n.toStringAsFixed(digits);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

String fmtNum(num n) {
  final s = n.round().abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}
