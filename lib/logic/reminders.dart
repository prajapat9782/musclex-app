import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Tint Android applies to the small notification icon.
const brandLime = Color(0xFFC6F432);

/// Which reminders the user wants, saved on the device.
class ReminderSettings {
  ReminderSettings({
    this.allowed = false,
    this.asked = false,
    this.workout = true,
    this.workoutMinutes = 18 * 60,
    List<int>? days,
    this.streak = true,
    this.streakMinutes = 20 * 60 + 30,
    this.water = false,
  }) : days = days ?? defaultDays(4);

  /// The phone allowed notifications.
  bool allowed;

  /// We have asked once (so the Home card doesn't keep coming back).
  bool asked;
  bool workout, streak, water;
  int workoutMinutes, streakMinutes;

  /// Training days, 1 = Monday … 7 = Sunday.
  List<int> days;

  static List<int> defaultDays(int perWeek) => switch (perWeek) {
    <= 2 => [1, 4],
    3 => [1, 3, 5],
    4 => [1, 2, 4, 5],
    5 => [1, 2, 3, 4, 5],
    6 => [1, 2, 3, 4, 5, 6],
    _ => [1, 2, 3, 4, 5, 6, 7],
  };

  static const waterHours = [10, 12, 14, 16, 18, 20];
  static const _key = 'mx.reminders';

  Map<String, dynamic> toJson() => {
    'allowed': allowed,
    'asked': asked,
    'workout': workout,
    'workoutMinutes': workoutMinutes,
    'days': days,
    'streak': streak,
    'streakMinutes': streakMinutes,
    'water': water,
  };

  static Future<ReminderSettings> load({int daysPerWeek = 4}) async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return ReminderSettings(days: defaultDays(daysPerWeek));
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return ReminderSettings(
        allowed: j['allowed'] as bool? ?? false,
        asked: j['asked'] as bool? ?? false,
        workout: j['workout'] as bool? ?? true,
        workoutMinutes: (j['workoutMinutes'] as num?)?.toInt() ?? 18 * 60,
        days: ((j['days'] as List?) ?? defaultDays(daysPerWeek)).cast<int>(),
        streak: j['streak'] as bool? ?? true,
        streakMinutes: (j['streakMinutes'] as num?)?.toInt() ?? 20 * 60 + 30,
        water: j['water'] as bool? ?? false,
      );
    } catch (_) {
      return ReminderSettings(days: defaultDays(daysPerWeek));
    }
  }

  Future<void> save() async => (await SharedPreferences.getInstance()).setString(_key, jsonEncode(toJson()));
}

/// One planned reminder: when it first fires and how it repeats.
typedef PlannedReminder = ({int id, DateTime first, DateTimeComponents repeat, String title, String body, String route});

/// Works out every reminder to schedule. Pure, so it can be tested.
///
/// [now] is local time. When a habit is already ticked today, today's streak
/// alert is skipped and it starts tomorrow.
List<PlannedReminder> planReminders(ReminderSettings s, {required DateTime now, required bool tickedToday, String? workoutTitle}) {
  DateTime at(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
  DateTime next(int minutes, {int? weekday, bool skipToday = false}) {
    var day = DateTime(now.year, now.month, now.day);
    var t = at(day, minutes);
    if (skipToday || !t.isAfter(now)) {
      day = DateTime(day.year, day.month, day.day + 1);
      t = at(day, minutes);
    }
    while (weekday != null && t.weekday != weekday) {
      day = DateTime(day.year, day.month, day.day + 1);
      t = at(day, minutes);
    }
    return t;
  }

  final out = <PlannedReminder>[];
  if (!s.allowed) return out;
  if (s.workout) {
    for (final d in s.days.toSet()) {
      out.add((
        id: 100 + d,
        first: next(s.workoutMinutes, weekday: d),
        repeat: DateTimeComponents.dayOfWeekAndTime,
        title: 'Time to train',
        body: workoutTitle == null ? 'Your workout is ready. Keep the streak going.' : 'Next up: $workoutTitle. Keep the streak going.',
        route: '/workout',
      ));
    }
  }
  if (s.streak) {
    out.add((
      id: 200,
      first: next(s.streakMinutes, skipToday: tickedToday),
      repeat: DateTimeComponents.time,
      title: 'Your streak ends at midnight',
      body: 'Tick one habit today to keep it alive.',
      route: '/home',
    ));
  }
  if (s.water) {
    for (final h in ReminderSettings.waterHours) {
      out.add((
        id: 300 + h,
        first: next(h * 60),
        repeat: DateTimeComponents.time,
        title: 'Water break',
        body: 'Have a glass of water and log it.',
        route: '/water',
      ));
    }
  }
  return out;
}

/// Reminders shown by the phone itself (no server needed).
class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Called with a route when a reminder is tapped.
  static void Function(String route)? onOpen;

  /// Route from the reminder that launched the app, if any.
  static String? launchRoute;

  static bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> init() async {
    if (!supported || _ready) return;
    try {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        // Unknown zone: the package falls back to UTC.
      }
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_notify'),
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestSoundPermission: false, requestBadgePermission: false),
        ),
        onDidReceiveNotificationResponse: (r) {
          final p = r.payload;
          if (p != null) onOpen?.call(p);
        },
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) launchRoute = launch!.notificationResponse?.payload;
      _ready = true;
    } catch (e) {
      debugPrint('Reminders unavailable: $e');
    }
  }

  /// Shows the system permission prompt. Returns whether notifications are allowed.
  static Future<bool> requestPermission() async {
    if (!_ready) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return await ios.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    return false;
  }

  /// Replaces all scheduled reminders with the ones [s] asks for.
  static Future<void> apply(ReminderSettings s, {required bool tickedToday, String? workoutTitle}) async {
    if (!_ready) return;
    try {
      await _plugin.cancelAllPendingNotifications();
      const details = NotificationDetails(
        android: AndroidNotificationDetails('reminders', 'Reminders', channelDescription: 'Workout, streak and water reminders', color: brandLime),
        iOS: DarwinNotificationDetails(),
      );
      for (final r in planReminders(s, now: DateTime.now(), tickedToday: tickedToday, workoutTitle: workoutTitle)) {
        await _plugin.zonedSchedule(
          id: r.id,
          title: r.title,
          body: r.body,
          payload: r.route,
          scheduledDate: tz.TZDateTime(tz.local, r.first.year, r.first.month, r.first.day, r.first.hour, r.first.minute),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: r.repeat,
        );
      }
    } catch (e) {
      debugPrint('Could not schedule reminders: $e');
    }
  }

  static const _social = AndroidNotificationDetails(
    'social',
    'Cheers and followers',
    channelDescription: 'When athletes cheer your posts or follow you',
    importance: Importance.high,
    priority: Priority.high,
    color: brandLime,
  );

  /// Creates the Android channel that server pushes use, so they arrive with sound.
  static Future<void> createSocialChannel() async {
    if (!_ready) return;
    await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(
      const AndroidNotificationChannel(
        'social',
        'Cheers and followers',
        description: 'When athletes cheer your posts or follow you',
        importance: Importance.high,
      ),
    );
  }

  /// Shows a notification now (used for pushes that arrive while the app is open).
  static Future<void> showNow({required int id, required String title, required String body, String? route}) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: route,
        notificationDetails: const NotificationDetails(android: _social, iOS: DarwinNotificationDetails()),
      );
    } catch (e) {
      debugPrint('Could not show notification: $e');
    }
  }

  static Future<void> cancelAll() async {
    if (_ready) await _plugin.cancelAll();
  }
}
