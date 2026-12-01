import 'package:flutter_test/flutter_test.dart';
import 'package:musclex/app/theme.dart';
import 'package:musclex/data/models.dart';
import 'package:musclex/logic/dates.dart';
import 'package:musclex/logic/foods.dart';
import 'package:musclex/logic/nutrition.dart';
import 'package:musclex/logic/workout_plan.dart';

void main() {
  group('calorie targets', () {
    test('Mifflin-St Jeor with activity and goal', () {
      final p = Profile(sex: 'male', age: 26, heightCm: 178, weightKg: 72, goal: 'muscle', activity: 'moderate');
      // BMR = 720 + 1112.5 - 130 + 5 = 1707.5; × 1.55 = 2646.6; + 300 = 2946.6 → 2950
      final t = targetsFor(p);
      expect(t.bmr, 1708);
      expect(t.maintenance, 2647);
      expect(t.kcal, 2950);
      expect(t.protein, 144); // 2.0 g/kg
      expect(t.fat, 82); // 25% of kcal / 9
      expect(t.kcal - (t.protein * 4 + t.fat * 9 + t.carbs * 4), lessThan(4));
    });

    test('never below the safety floor', () {
      final p = Profile(sex: 'female', age: 60, heightCm: 150, weightKg: 45, goal: 'lose', activity: 'sedentary');
      expect(targetsFor(p).kcal, 1200);
    });

    test('goal override changes the target only', () {
      final p = Profile();
      expect(targetsFor(p, goal: 'maintain').kcal, targetsFor(p).kcal - 300);
    });

    test('water goal rounds to a glass', () {
      expect(waterGoalMl(72), 2500);
      expect(waterGoalMl(30), 1500);
    });

    test('timeline matches goal direction', () {
      final p = Profile(weightKg: 80, targetKg: 75, goal: 'lose');
      expect(timelineFor(p, Units.metric), 'Reach 75 kg in about 10 weeks at 0.5 kg per week.');
      p.goal = 'gain';
      expect(timelineFor(p, Units.metric), contains('doesn’t match'));
    });
  });

  group('units', () {
    test('weight and height', () {
      expect(fmtWeight(72, Units.imperial, digits: 0), '159 lb');
      expect(fmtHeight(178, Units.imperial), '5′ 10″');
      expect(fmtVolume(2500, Units.metric), '2.50 L');
      expect(fmtNum(2946.6), '2,947');
    });
  });

  group('streaks', () {
    test('counts back from today or yesterday', () {
      final t = todayKey();
      expect(currentStreak({t, addDays(t, -1), addDays(t, -2)}, t), 3);
      expect(currentStreak({addDays(t, -1), addDays(t, -2)}, t), 2);
      expect(currentStreak({addDays(t, -2)}, t), 0);
    });

    test('best streak', () {
      expect(bestStreak({'2026-01-01', '2026-01-02', '2026-01-03', '2026-01-10', '2026-01-11'}), 3);
    });

    test('dates cross month ends', () {
      expect(addDays('2026-02-28', 1), '2026-03-01');
      expect(mondayOf('2026-12-03'), '2026-11-30');
    });
  });

  group('workout plan', () {
    test('rotation follows the split', () {
      expect(nextSession(4, 0).title, 'Upper body');
      expect(nextSession(4, 1).title, 'Lower body');
      expect(nextSession(4, 2).title, 'Upper body');
      expect(nextSession(6, 4).title, 'Pull');
      expect(nextSession(3, 1).title, 'Full body B');
    });

    test('scheme by level', () {
      expect(defaultScheme('beginner'), (3, 10));
      expect(defaultScheme('advanced'), (4, 6));
    });
  });

  group('food', () {
    test('Open Food Facts: per serving when the label has it', () {
      final f = mapOffProduct({
        'product_name': 'Protein bar',
        'brands': 'Acme, Other',
        'serving_size': '60 g',
        'nutriments': {'energy-kcal_serving': 210, 'proteins_serving': 20, 'carbohydrates_serving': 22.4, 'fat_serving': 7},
      }, code: '123')!;
      expect(f.name, 'Protein bar · Acme');
      expect(f.serving, '60 g');
      expect(f.kcal, 210);
      expect(f.carbs, 22.4);
    });

    test('Open Food Facts: falls back to per 100 g and kJ', () {
      final f = mapOffProduct({
        'product_name': 'Oats',
        'nutriments': {'energy_100g': 1548, 'proteins_100g': 13},
      })!;
      expect(f.serving, '100 g');
      expect(f.kcal, 370);
    });

    test('totals multiply by quantity', () {
      final t = Totals.of([starterFood('rice').withQty(2), starterFood('chicken')]);
      expect(t.kcal, 205 * 2 + 248);
    });
  });
}
