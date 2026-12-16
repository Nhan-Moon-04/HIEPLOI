import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hiệp Lợi HR — Precision Ledger Design Tokens (Modeled on IMEX N / XNK Android)
@immutable
class HLColors extends ThemeExtension<HLColors> {
  final Color canvas;
  final Color surface;
  final Color subtle;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color textSub;
  final Color muted;
  final Color primary;
  final Color primaryDark;
  final Color onPrimary;
  final Color primarySoft;
  final Color success;
  final Color successSoft;
  final Color warn;
  final Color warnSoft;
  final Color danger;
  final Color dangerSoft;
  final Color accent;
  final Color accentSoft;
  final Color cardShadow;

  const HLColors({
    required this.canvas,
    required this.surface,
    required this.subtle,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textSub,
    required this.muted,
    required this.primary,
    required this.primaryDark,
    required this.onPrimary,
    required this.primarySoft,
    required this.success,
    required this.successSoft,
    required this.warn,
    required this.warnSoft,
    required this.danger,
    required this.dangerSoft,
    required this.accent,
    required this.accentSoft,
    required this.cardShadow,
  });

  List<Color> get heroGradient => [const Color(0xFF0C1D33), primaryDark, primary];

  static const light = HLColors(
    canvas: Color(0xFFEEF2F6),
    surface: Color(0xFFFFFFFF),
    subtle: Color(0xFFF4F7FB),
    border: Color(0xFFDBE2EB),
    borderStrong: Color(0xFFC1CCD9),
    text: Color(0xFF111827),
    textSub: Color(0xFF374151),
    muted: Color(0xFF6B7A90),
    primary: Color(0xFF154D86),
    primaryDark: Color(0xFF0E3A68),
    onPrimary: Colors.white,
    primarySoft: Color(0xFFEBF3FB),
    success: Color(0xFF0D736B),
    successSoft: Color(0xFFE9F6F4),
    warn: Color(0xFFB45309),
    warnSoft: Color(0xFFFEF6E7),
    danger: Color(0xFFBE123C),
    dangerSoft: Color(0xFFFDF0F3),
    accent: Color(0xFF6D28D9),
    accentSoft: Color(0xFFF2EDFE),
    cardShadow: Color(0x100C1D33),
  );

  static const dark = HLColors(
    canvas: Color(0xFF0B1220),
    surface: Color(0xFF111B2E),
    subtle: Color(0xFF162338),
    border: Color(0xFF22324B),
    borderStrong: Color(0xFF324766),
    text: Color(0xFFF1F5F9),
    textSub: Color(0xFFCBD5E1),
    muted: Color(0xFF8FA3BD),
    primary: Color(0xFF58AAF0),
    primaryDark: Color(0xFF1D63A8),
    onPrimary: Color(0xFF08111F),
    primarySoft: Color(0x2858AAF0),
    success: Color(0xFF2DD4BF),
    successSoft: Color(0x242DD4BF),
    warn: Color(0xFFF59E0B),
    warnSoft: Color(0x28F59E0B),
    danger: Color(0xFFFB7185),
    dangerSoft: Color(0x28FB7185),
    accent: Color(0xFFA78BFA),
    accentSoft: Color(0x28A78BFA),
    cardShadow: Color(0x4A000000),
  );

  @override
  HLColors copyWith({Color? primary}) => this;

  @override
  HLColors lerp(ThemeExtension<HLColors>? other, double t) {
    if (other is! HLColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return HLColors(
      canvas: l(canvas, other.canvas),
      surface: l(surface, other.surface),
      subtle: l(subtle, other.subtle),
      border: l(border, other.border),
      borderStrong: l(borderStrong, other.borderStrong),
      text: l(text, other.text),
      textSub: l(textSub, other.textSub),
      muted: l(muted, other.muted),
      primary: l(primary, other.primary),
      primaryDark: l(primaryDark, other.primaryDark),
      onPrimary: l(onPrimary, other.onPrimary),
      primarySoft: l(primarySoft, other.primarySoft),
      success: l(success, other.success),
      successSoft: l(successSoft, other.successSoft),
      warn: l(warn, other.warn),
      warnSoft: l(warnSoft, other.warnSoft),
      danger: l(danger, other.danger),
      dangerSoft: l(dangerSoft, other.dangerSoft),
      accent: l(accent, other.accent),
      accentSoft: l(accentSoft, other.accentSoft),
      cardShadow: l(cardShadow, other.cardShadow),
    );
  }
}

enum Tone { primary, success, warn, danger, neutral }

extension HLColorsX on BuildContext {
  HLColors get c => Theme.of(this).extension<HLColors>() ?? HLColors.light;
  TextTheme get tt => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  Color toneColor(Tone t) => switch (t) {
        Tone.primary => c.primary,
        Tone.success => c.success,
        Tone.warn => c.warn,
        Tone.danger => c.danger,
        Tone.neutral => c.muted,
      };

  Color toneSoft(Tone t) => switch (t) {
        Tone.primary => c.primarySoft,
        Tone.success => c.successSoft,
        Tone.warn => c.warnSoft,
        Tone.danger => c.dangerSoft,
        Tone.neutral => c.subtle,
      };
}

class Sp {
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24;
  static const double rCard = 16, rInput = 12, rChip = 8, rSheet = 24;
  static bool isTablet(BuildContext context) => MediaQuery.sizeOf(context).width >= 720;
}

class AppTheme {
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  static TextStyle num({
    double size = 14,
    FontWeight weight = FontWeight.w700,
    Color? color,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: -0.2,
        fontFeatures: tabular,
      );

  static ThemeData light() => _build(HLColors.light, Brightness.light);
  static ThemeData dark() => _build(HLColors.dark, Brightness.dark);

  static ThemeData _build(HLColors x, Brightness b) {
    final isDark = b == Brightness.dark;
    final scheme = ColorScheme(
      brightness: b,
      primary: x.primary,
      onPrimary: x.onPrimary,
      primaryContainer: x.primarySoft,
      onPrimaryContainer: x.primary,
      secondary: x.success,
      onSecondary: isDark ? x.canvas : Colors.white,
      secondaryContainer: x.successSoft,
      onSecondaryContainer: x.success,
      error: x.danger,
      onError: Colors.white,
      surface: x.surface,
      onSurface: x.text,
      onSurfaceVariant: x.textSub,
      outline: x.borderStrong,
      outlineVariant: x.border,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: x.canvas,
      dividerColor: x.border,
      extensions: [x],
    );

    final text = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: x.text,
      displayColor: x.text,
    );

    OutlineInputBorder ob(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(Sp.rInput),
          borderSide: BorderSide(color: c, width: w),
        );

    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: x.canvas,
        foregroundColor: x.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent)
            : SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
        titleTextStyle: GoogleFonts.inter(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: x.text,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: x.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Sp.rCard),
          side: BorderSide(color: x.border, width: 0.9),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: x.subtle,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: ob(x.border),
        enabledBorder: ob(x.border),
        focusedBorder: ob(x.primary, 1.6),
        errorBorder: ob(x.danger, 1.2),
        focusedErrorBorder: ob(x.danger, 1.6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: x.primary,
          foregroundColor: x.onPrimary,
          minimumSize: const Size(64, 46),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Sp.rInput)),
          textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: x.text,
          side: BorderSide(color: x.borderStrong),
          minimumSize: const Size(64, 44),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Sp.rInput)),
          textStyle: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? x.subtle : const Color(0xFF0C1D33),
        contentTextStyle: GoogleFonts.inter(color: isDark ? x.text : Colors.white, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: x.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Sp.rSheet)),
        ),
      ),
    );
  }
}

const _kThemeModePref = 'hl_theme_mode';

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.system) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_kThemeModePref);
    if (v == 'light') state = ThemeMode.light;
    if (v == 'dark') state = ThemeMode.dark;
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeModePref, switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
  (ref) => ThemeModeNotifier(),
);
