import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dates.dart';

const stepGoal = 10000;

/// Sync with Apple Health (iPhone) or Health Connect (Android):
/// reads steps and weight, and saves finished workouts.
class HealthSync {
  static final _health = Health();
  static bool _configured = false;
  static const _kEnabled = 'health.enabled';

  static bool get supported => !kIsWeb && (Platform.isIOS || Platform.isAndroid);
  static String get appName => !kIsWeb && Platform.isIOS ? 'Apple Health' : 'Health Connect';

  static const _types = [HealthDataType.STEPS, HealthDataType.WEIGHT, HealthDataType.WORKOUT];
  static const _access = [HealthDataAccess.READ, HealthDataAccess.READ, HealthDataAccess.WRITE];

  static Future<void> _configure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  static Future<bool> isEnabled() async {
    if (!supported) return false;
    try {
      return (await SharedPreferences.getInstance()).getBool(_kEnabled) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Turns sync on. Returns null on success, or a message saying why it couldn't.
  static Future<String?> enable() async {
    if (!supported) return 'Health sync works in the iPhone and Android apps.';
    try {
      await _configure();
      if (Platform.isAndroid) {
        final status = await _health.getHealthConnectSdkStatus();
        if (status == HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired) {
          await _health.installHealthConnect();
          return 'Install or update Health Connect from Google Play, then try again.';
        }
        if (status != HealthConnectSdkStatus.sdkAvailable) return 'Health Connect isn’t available on this phone.';
      }
      final ok = await _health.requestAuthorization(_types, permissions: _access);
      if (!ok) return 'Permission wasn’t given. You can allow MuscleX in $appName settings.';
      await (await SharedPreferences.getInstance()).setBool(_kEnabled, true);
      return null;
    } catch (e) {
      return 'Couldn’t connect to $appName: $e';
    }
  }

  static Future<void> disable() async => (await SharedPreferences.getInstance()).setBool(_kEnabled, false);

  /// Steps since midnight, or null when sync is off or unavailable.
  static Future<int?> stepsToday() async {
    if (!await isEnabled()) return null;
    try {
      await _configure();
      final now = DateTime.now();
      return await _health.getTotalStepsInInterval(DateTime(now.year, now.month, now.day), now);
    } catch (_) {
      return null;
    }
  }

  /// The last reading of each day over the past [days] days, as (date key, kg).
  static Future<List<(String, double)>> recentWeights({int days = 30}) async {
    if (!await isEnabled()) return [];
    try {
      await _configure();
      final now = DateTime.now();
      final points = await _health.getHealthDataFromTypes(
        types: const [HealthDataType.WEIGHT],
        startTime: now.subtract(Duration(days: days)),
        endTime: now,
      );
      return latestPerDay([
        for (final p in points)
          if (p.value is NumericHealthValue) (p.dateFrom, (p.value as NumericHealthValue).numericValue.toDouble()),
      ]);
    } catch (_) {
      return [];
    }
  }

  /// Saves a finished workout as strength training. Returns false if sync is off or it failed.
  static Future<bool> saveWorkout({required String id, required String title, required DateTime start, required DateTime end}) async {
    if (!await isEnabled()) return false;
    try {
      await _configure();
      return await _health.writeWorkoutData(
        activityType: Platform.isIOS ? HealthWorkoutActivityType.TRADITIONAL_STRENGTH_TRAINING : HealthWorkoutActivityType.STRENGTH_TRAINING,
        start: start,
        end: end,
        title: title,
        clientRecordId: 'musclex-$id',
        clientRecordVersion: 1,
        metadata: WorkoutMetadata(workoutBrandName: 'MuscleX', syncIdentifier: 'musclex-$id', syncVersion: 1),
      );
    } catch (_) {
      return false;
    }
  }
}

/// Keeps the newest reading of each local day, sorted by date. Ignores readings outside 30–300 kg.
List<(String, double)> latestPerDay(List<(DateTime, double)> readings) {
  final best = <String, (DateTime, double)>{};
  for (final r in readings) {
    if (r.$2 < 30 || r.$2 > 300) continue;
    final k = dayKey(r.$1.toLocal());
    if (best[k] == null || r.$1.isAfter(best[k]!.$1)) best[k] = r;
  }
  final keys = best.keys.toList()..sort();
  return [for (final k in keys) (k, double.parse(best[k]!.$2.toStringAsFixed(1)))];
}

/// Health readings for days that have no MuscleX weigh-in yet.
List<(String, double)> weightsToImport(List<(String, double)> fromHealth, Iterable<String> loggedDays) {
  final have = loggedDays.toSet();
  return [
    for (final w in fromHealth)
      if (!have.contains(w.$1)) w,
  ];
}
