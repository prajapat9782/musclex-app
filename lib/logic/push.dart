// Uses FCM registration tokens (getToken/onTokenRefresh), which the `push` Edge Function
// sends to with the HTTP v1 API. The newer installation-ID API is not used yet.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../data/repo.dart';
import 'reminders.dart';

/// Server push through Firebase Cloud Messaging.
///
/// Works once google-services.json (Android) and GoogleService-Info.plist (iOS)
/// are added. Until then [init] quietly does nothing and the app runs as before.
/// Pushes that arrive while the app is open are shown with flutter_local_notifications;
/// when it's closed, the system shows them.
class Push {
  static bool _available = false, _registered = false;
  static String? _token;
  static StreamSubscription<String>? _refresh;

  static bool get available => _available;
  static bool get _platformOk => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> init() async {
    if (!_platformOk || _available) return;
    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('Firebase not configured yet: $e');
      return;
    }
    _available = true;
    await Reminders.createSocialChannel();
    // We show foreground pushes ourselves, so iOS shouldn't add a second banner.
    await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(alert: false, badge: true, sound: false);

    FirebaseMessaging.onMessage.listen((m) {
      final title = m.notification?.title ?? m.data['title'] as String?;
      if (title == null) return;
      Reminders.showNow(
        id: 900000 + (m.messageId ?? title).hashCode.abs() % 99999,
        title: title,
        body: m.notification?.body ?? (m.data['body'] as String? ?? ''),
        route: m.data['route'] as String?,
      );
    });
    FirebaseMessaging.onMessageOpenedApp.listen((m) {
      final route = m.data['route'] as String?;
      if (route != null) Reminders.onOpen?.call(route);
    });
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    final route = initial?.data['route'] as String?;
    if (route != null) Reminders.launchRoute ??= route;
  }

  /// Saves this phone's token for the signed-in athlete. Only asks for permission when [ask] is true.
  static Future<void> register({bool ask = false}) async {
    if (!_available || (_registered && !ask)) return;
    try {
      final m = FirebaseMessaging.instance;
      final status = ask ? await m.requestPermission() : await m.getNotificationSettings();
      if (status.authorizationStatus == AuthorizationStatus.denied || status.authorizationStatus == AuthorizationStatus.notDetermined) return;
      final token = await m.getToken();
      if (token == null) return;
      _token = token;
      await Repo.registerDevice(token, defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');
      _registered = true;
      _refresh ??= m.onTokenRefresh.listen((t) {
        _token = t;
        Repo.registerDevice(t, defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android').catchError((_) {});
      });
    } catch (e) {
      debugPrint('Push registration failed: $e');
    }
  }

  /// Stops pushes to this phone (on sign-out).
  static Future<void> unregister() async {
    if (!_available) return;
    try {
      final t = _token ?? await FirebaseMessaging.instance.getToken();
      if (t != null) await Repo.unregisterDevice(t);
      await _refresh?.cancel();
      _refresh = null;
      _token = null;
      _registered = false;
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      debugPrint('Push unregister failed: $e');
    }
  }
}
