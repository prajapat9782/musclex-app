import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ThemePref { dark, light, system }

enum Units { metric, imperial }

class Accent {
  const Accent(this.color, this.name);
  final Color color;
  final String name;
}

const accents = [
  Accent(Color(0xFFC6F432), 'Volt lime'),
  Accent(Color(0xFFFF8A4C), 'Ember orange'),
  Accent(Color(0xFF7CC8FF), 'Sky blue'),
  Accent(Color(0xFFE9B8FF), 'Lilac'),
  Accent(Color(0xFF5EEAD4), 'Mint'),
  Accent(Color(0xFFFFD43B), 'Gold'),
];

/// App colours, available as `context.mx`.
@immutable
class MxColors extends ThemeExtension<MxColors> {
  const MxColors({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.line,
    required this.text,
    required this.muted,
    required this.nav,
    required this.strong,
    required this.onStrong,
    required this.flame,
    required this.flameSoft,
    required this.sky,
    required this.accent,
    required this.accentInk,
    required this.accentSoft,
    required this.onAccent,
    required this.isLight,
  });

  final Color bg, surface, surface2, line, text, muted, nav, strong, onStrong, flame, flameSoft, sky;
  final Color accent;

  /// Accent safe for text and lines on the background (darker in light mode).
  final Color accentInk;
  final Color accentSoft, onAccent;
  final bool isLight;

  factory MxColors.build({required bool light, required Color accent}) {
    Color darken(Color c) => Color.from(alpha: 1, red: c.r * 0.48, green: c.g * 0.48, blue: c.b * 0.48);
    return light
        ? MxColors(
            bg: const Color(0xFFF5F5F0),
            surface: const Color(0xFFFFFFFF),
            surface2: const Color(0xFFECEDE6),
            line: const Color(0xFFDEDFD6),
            text: const Color(0xFF141512),
            muted: const Color(0xFF5E6158),
            nav: const Color(0xFFFFFFFF),
            strong: const Color(0xFF141512),
            onStrong: const Color(0xFFFFFFFF),
            flame: const Color(0xFFC2410C),
            flameSoft: const Color(0xFFFDE7DA),
            sky: const Color(0xFF1D5FA3),
            accent: accent,
            accentInk: darken(accent),
            accentSoft: accent.withValues(alpha: 0.18),
            onAccent: const Color(0xFF0E0F0C),
            isLight: true,
          )
        : MxColors(
            bg: const Color(0xFF0E0F0C),
            surface: const Color(0xFF1A1C17),
            surface2: const Color(0xFF24271F),
            line: const Color(0xFF2A2D25),
            text: const Color(0xFFF2F2EE),
            muted: const Color(0xFFA3A69C),
            nav: const Color(0xFF121310),
            strong: const Color(0xFFF2F2EE),
            onStrong: const Color(0xFF0E0F0C),
            flame: const Color(0xFFFF8A4C),
            flameSoft: const Color(0xFF2A1A10),
            sky: const Color(0xFF7CC8FF),
            accent: accent,
            accentInk: accent,
            accentSoft: accent.withValues(alpha: 0.14),
            onAccent: const Color(0xFF0E0F0C),
            isLight: false,
          );
  }

  @override
  MxColors copyWith() => this;

  @override
  MxColors lerp(ThemeExtension<MxColors>? other, double t) => other is MxColors && t > 0.5 ? other : this;
}

extension MxContext on BuildContext {
  MxColors get mx => Theme.of(this).extension<MxColors>()!;
}

ThemeData buildTheme(MxColors c) {
  final base = ThemeData(
    useMaterial3: true,
    brightness: c.isLight ? Brightness.light : Brightness.dark,
    scaffoldBackgroundColor: c.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: c.isLight ? Brightness.light : Brightness.dark,
      primary: c.accentInk,
      surface: c.surface,
      onSurface: c.text,
      error: c.flame,
    ),
    extensions: [c],
  );
  final inter = GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: c.text, displayColor: c.text);
  return base.copyWith(
    textTheme: inter,
    dividerColor: c.line,
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.strong,
      contentTextStyle: TextStyle(color: c.onStrong),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accentInk),
  );
}

/// Theme, accent and units, saved on the device.
class AppSettings extends ChangeNotifier {
  ThemePref theme = ThemePref.dark;
  Color accent = accents.first.color;
  Units units = Units.metric;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    theme = ThemePref.values.asNameMap()[p.getString('theme')] ?? ThemePref.dark;
    final a = p.getInt('accent');
    if (a != null) accent = Color(a);
    units = Units.values.asNameMap()[p.getString('units')] ?? Units.metric;
  }

  Future<void> setTheme(ThemePref v) async {
    theme = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('theme', v.name);
  }

  Future<void> setAccent(Color v) async {
    accent = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setInt('accent', v.toARGB32());
  }

  Future<void> setUnits(Units v) async {
    units = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('units', v.name);
  }

  bool isLight(Brightness platform) => theme == ThemePref.light || (theme == ThemePref.system && platform == Brightness.light);
}
