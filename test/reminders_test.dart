import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musclex/logic/reminders.dart';

void main() {
  // Wednesday 2 December 2026, 09:00 local time.
  final wed9am = DateTime(2026, 12, 2, 9);

  test('nothing is scheduled until notifications are allowed', () {
    expect(planReminders(ReminderSettings(), now: wed9am, tickedToday: false), isEmpty);
  });

  test('workout reminders land on each training day at the chosen time', () {
    final s = ReminderSettings(allowed: true, streak: false, days: [1, 3, 5], workoutMinutes: 18 * 60);
    final plan = planReminders(s, now: wed9am, tickedToday: false, workoutTitle: 'Push');
    expect(plan.map((r) => r.first).toList(), [
      DateTime(2026, 12, 7, 18), // next Monday
      DateTime(2026, 12, 2, 18), // today (Wednesday), still ahead
      DateTime(2026, 12, 4, 18), // Friday
    ]);
    expect(plan.every((r) => r.repeat == DateTimeComponents.dayOfWeekAndTime), isTrue);
    expect(plan.first.body, contains('Push'));
    expect(plan.first.route, '/workout');
  });

  test('a time already passed today moves to next week for that day', () {
    final s = ReminderSettings(allowed: true, streak: false, days: [3], workoutMinutes: 8 * 60);
    expect(planReminders(s, now: wed9am, tickedToday: false).single.first, DateTime(2026, 12, 9, 8));
  });

  test('streak alert skips today once a habit is ticked', () {
    final s = ReminderSettings(allowed: true, workout: false, streakMinutes: 20 * 60 + 30);
    expect(planReminders(s, now: wed9am, tickedToday: false).single.first, DateTime(2026, 12, 2, 20, 30));
    expect(planReminders(s, now: wed9am, tickedToday: true).single.first, DateTime(2026, 12, 3, 20, 30));
  });

  test('water reminders every 2 hours with unique ids', () {
    final s = ReminderSettings(allowed: true, workout: false, streak: false, water: true);
    final plan = planReminders(s, now: wed9am, tickedToday: false);
    expect(plan.length, 6);
    expect(plan.first.first, DateTime(2026, 12, 2, 10));
    expect(plan.map((r) => r.id).toSet().length, 6);
  });

  test('ids never collide across kinds', () {
    final s = ReminderSettings(allowed: true, water: true, days: [1, 2, 3, 4, 5, 6, 7]);
    final ids = planReminders(s, now: wed9am, tickedToday: false).map((r) => r.id).toList();
    expect(ids.toSet().length, ids.length);
  });

  test('default training days follow workouts per week', () {
    expect(ReminderSettings.defaultDays(3), [1, 3, 5]);
    expect(ReminderSettings.defaultDays(7).length, 7);
  });
}
