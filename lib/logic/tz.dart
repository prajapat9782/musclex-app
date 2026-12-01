import 'package:flutter_timezone/flutter_timezone.dart';

String? _zone;

/// The device's IANA time zone (e.g. 'Asia/Kolkata'), used so daily quests
/// count today's activity by the user's own clock. Falls back to UTC.
Future<String> localTimezone() async {
  if (_zone != null) return _zone!;
  try {
    _zone = (await FlutterTimezone.getLocalTimezone()).identifier;
  } catch (_) {
    _zone = 'UTC';
  }
  return _zone!;
}
