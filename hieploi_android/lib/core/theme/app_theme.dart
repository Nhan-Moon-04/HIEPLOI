import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'appearance_provider.dart';

/// Hiệp Lợi HR — Modern Fintech Harbor design tokens (exact IMEX N / XNK Android DNA).
/// Access anywhere via `context.c.<token>`.
@immutable
class HLColors extends ThemeExtension<HLColors> {
  final Color canvas; // Clean cool porcelain #F4F5F9 / Deep Obsidian #0B0E17
  final Color surface; // Crisp elevated card & sheet surface
  final Color subtle; // Recessed tracks, soft filled inputs
  final Color border; // Whisper-thin hairline border
  final Color borderStrong;
  final Color text;
  final Color textSub;
  final Color muted;
  final Color primary; // Dynamic Brand Accent (default Royal Fintech Blue #1A6BFF)
  final Color primaryDark;
  final Color primaryDeep;
  final Color onPrimary;
  final Color primarySoft;
  final Color success; // Jade Emerald
  final Color successSoft;
  final Color warn; // Warm Amber
  final Color warnSoft;
  final Color danger; // Vivid Crimson
  final Color onDanger;
  final Color dangerSoft;
  final Color accent; // Violet Indigo
  final Color accentSoft;
  final Color neutral;
  final Color neutralSoft;
  final Color heroStart;
  final Color heroMid;
  final Color heroEnd;
  final Color cardShadow;
  final bool compact;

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
    required this.primaryDeep,
    required this.onPrimary,
    required this.primarySoft,
    required this.success,
    required this.successSoft,
    required this.warn,
    required this.warnSoft,
    required this.danger,
    required this.onDanger,
    required this.dangerSoft,
    required this.accent,
    required this.accentSoft,
    required this.neutral,
    required this.neutralSoft,
    required this.heroStart,
    required this.heroMid,
    required this.heroEnd,
    required this.cardShadow,
    this.compact = false,
  });

  List<Color> get primaryGradient => [primaryDark, primary];
  List<Color> get heroGradient => [heroStart, heroMid, heroEnd];

  static final HLColors light = fromAppearance(const AppearanceState(), Brightness.light);
  static final HLColors dark = fromAppearance(const AppearanceState(), Brightness.dark);

  static HLColors fromAppearance(AppearanceState app, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final rawPrimary = app.primaryColor;
    final hsl = HSLColor.fromColor(rawPrimary);

    final effectivePrimary = isDark
        ? hsl
            .withLightness(hsl.lightness.clamp(0.56, 0.72))
            .withSaturation(hsl.saturation.clamp(0.45, 0.96))
            .toColor()
        : rawPrimary;

    final pDark = hsl.withLightness((hsl.lightness - 0.13).clamp(0.10, 0.68)).toColor();
    final pDeep = hsl.withLightness((hsl.lightness - 0.22).clamp(0.06, 0.56)).toColor();
    final onPri = effectivePrimary.computeLuminance() > 0.56 ? const Color(0xFF0A1220) : Colors.white;
    final priSoft = isDark
        ? effectivePrimary.withValues(alpha: 0.18)
        : Color.lerp(Colors.white, rawPrimary, 0.10)!;

    final hGrad = app.headerGradient;

    if (!isDark) {
      return HLColors(
        canvas: const Color(0xFFF4F5F9),
        surface: const Color(0xFFFFFFFF),
        subtle: const Color(0xFFF0F2F7),
        border: const Color(0xFFE6EAF2),
        borderStrong: const Color(0xFFD2DAE8),
        text: const Color(0xFF111827),
        textSub: const Color(0xFF4B5565),
        muted: const Color(0xFF8390A2),
        primary: effectivePrimary,
        primaryDark: pDark,
        primaryDeep: pDeep,
        onPrimary: onPri,
        primarySoft: priSoft,
        success: const Color(0xFF00A86B),
        successSoft: const Color(0xFFE7F8F1),
        warn: const Color(0xFFD97706),
        warnSoft: const Color(0xFFFEF5E7),
        danger: const Color(0xFFE53935),
        onDanger: Colors.white,
        dangerSoft: const Color(0xFFFEECEE),
        accent: const Color(0xFF6D28D9),
        accentSoft: const Color(0xFFF2EDFE),
        neutral: const Color(0xFF64748B),
        neutralSoft: const Color(0xFFF1F4F9),
        heroStart: hGrad[0],
        heroMid: hGrad[1],
        heroEnd: hGrad[2],
        cardShadow: const Color(0x0E111827),
        compact: app.compactCards,
      );
    }

    return HLColors(
      canvas: const Color(0xFF0B0E17),
      surface: const Color(0xFF141824),
      subtle: const Color(0xFF1D2335),
      border: const Color(0xFF262D42),
      borderStrong: const Color(0xFF36405C),
      text: const Color(0xFFF8FAFC),
      textSub: const Color(0xFFB4C0D3),
      muted: const Color(0xFF7D8AA1),
      primary: effectivePrimary,
      primaryDark: pDark,
      primaryDeep: pDeep,
      onPrimary: onPri,
      primarySoft: priSoft,
      success: const Color(0xFF34D399),
      successSoft: const Color(0xFF0D2E25),
      warn: const Color(0xFFFBBF24),
      warnSoft: const Color(0xFF33260E),
      danger: const Color(0xFFFB7185),
      onDanger: const Color(0xFF2A0610),
      dangerSoft: const Color(0xFF3A1622),
      accent: const Color(0xFFA78BFA),
      accentSoft: const Color(0xFF251E46),
      neutral: const Color(0xFF94A3B8),
      neutralSoft: const Color(0xFF1B2133),
      heroStart: hGrad[0],
      heroMid: hGrad[1],
      heroEnd: hGrad[2],
      cardShadow: const Color(0x52000000),
      compact: app.compactCards,
    );
  }

  @override
  HLColors copyWith({
    Color? canvas,
    Color? surface,
    Color? subtle,
    Color? border,
    Color? borderStrong,
    Color? text,
    Color? textSub,
    Color? muted,
    Color? primary,
    Color? primaryDark,
    Color? primaryDeep,
    Color? onPrimary,
    Color? primarySoft,
    Color? success,
    Color? successSoft,
    Color? warn,
    Color? warnSoft,
    Color? danger,
    Color? onDanger,
    Color? dangerSoft,
    Color? accent,
    Color? accentSoft,
    Color? neutral,
    Color? neutralSoft,
    Color? heroStart,
    Color? heroMid,
    Color? heroEnd,
    Color? cardShadow,
    bool? compact,
  }) =>
      HLColors(
        canvas: canvas ?? this.canvas,
        surface: surface ?? this.surface,
        subtle: subtle ?? this.subtle,
        border: border ?? this.border,
        borderStrong: borderStrong ?? this.borderStrong,
        text: text ?? this.text,
        textSub: textSub ?? this.textSub,
        muted: muted ?? this.muted,
        primary: primary ?? this.primary,
        primaryDark: primaryDark ?? this.primaryDark,
        primaryDeep: primaryDeep ?? this.primaryDeep,
        onPrimary: onPrimary ?? this.onPrimary,
        primarySoft: primarySoft ?? this.primarySoft,
        success: success ?? this.success,
        successSoft: successSoft ?? this.successSoft,
        warn: warn ?? this.warn,
        warnSoft: warnSoft ?? this.warnSoft,
        danger: danger ?? this.danger,
        onDanger: onDanger ?? this.onDanger,
        dangerSoft: dangerSoft ?? this.dangerSoft,
        accent: accent ?? this.accent,
        accentSoft: accentSoft ?? this.accentSoft,
        neutral: neutral ?? this.neutral,
        neutralSoft: neutralSoft ?? this.neutralSoft,
        heroStart: heroStart ?? this.heroStart,
        heroMid: heroMid ?? this.heroMid,
        heroEnd: heroEnd ?? this.heroEnd,
        cardShadow: cardShadow ?? this.cardShadow,
        compact: compact ?? this.compact,
      );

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
      primaryDeep: l(primaryDeep, other.primaryDeep),
      onPrimary: l(onPrimary, other.onPrimary),
      primarySoft: l(primarySoft, other.primarySoft),
      success: l(success, other.success),
      successSoft: l(successSoft, other.successSoft),
      warn: l(warn, other.warn),
      warnSoft: l(warnSoft, other.warnSoft),
      danger: l(danger, other.danger),
      onDanger: l(onDanger, other.onDanger),
      dangerSoft: l(dangerSoft, other.dangerSoft),
      accent: l(accent, other.accent),
      accentSoft: l(accentSoft, other.accentSoft),
      neutral: l(neutral, other.neutral),
      neutralSoft: l(neutralSoft, other.neutralSoft),
      heroStart: l(heroStart, other.heroStart),
      heroMid: l(heroMid, other.heroMid),
      heroEnd: l(heroEnd, other.heroEnd),
      cardShadow: l(cardShadow, other.cardShadow),
      compact: t < 0.5 ? compact : other.compact,
    );
  }
}

enum Tone { primary, success, warn, danger, accent, neutral }

extension HLColorsX on BuildContext {
  HLColors get c => Theme.of(this).extension<HLColors>() ?? HLColors.light;
  TextTheme get tt => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  Color toneColor(Tone t) => switch (t) {
        Tone.primary => c.primary,
        Tone.success => c.success,
        Tone.warn => c.warn,
        Tone.danger => c.danger,
        Tone.accent => c.accent,
        Tone.neutral => c.neutral,
      };

  Color toneSoft(Tone t) => switch (t) {
        Tone.primary => c.primarySoft,
        Tone.success => c.successSoft,
        Tone.warn => c.warnSoft,
        Tone.danger => c.dangerSoft,
        Tone.accent => c.accentSoft,
        Tone.neutral => c.neutralSoft,
      };
}

class Sp {
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32;
  static const double rCard = 20, rInput = 14, rChip = 10, rPill = 100, rSheet = 26;
  static bool isTablet(BuildContext context) => MediaQuery.sizeOf(context).width >= 720;
}

class AppTheme {
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  static TextStyle num({
    double size = 14,
    FontWeight weight = FontWeight.w600,
    Color? color,
    double? letterSpacing,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: letterSpacing ?? -0.2,
        fontFeatures: tabular,
      );

  static ThemeData light([AppearanceState app = const AppearanceState()]) =>
      _build(HLColors.fromAppearance(app, Brightness.light), Brightness.light, app);

  static ThemeData dark([AppearanceState app = const AppearanceState()]) =>
      _build(HLColors.fromAppearance(app, Brightness.dark), Brightness.dark, app);

  static TextStyle _font(
    AppFontStyle style, {
    double? fontSize,
    FontWeight? fontWeight,
    double? height,
    double? letterSpacing,
    Color? color,
  }) =>
      switch (style) {
        AppFontStyle.inter => GoogleFonts.inter(
            fontSize: fontSize,
            fontWeight: fontWeight,
            height: height,
            letterSpacing: letterSpacing,
            color: color,
          ),
        AppFontStyle.beVietnam => GoogleFonts.beVietnamPro(
            fontSize: fontSize,
            fontWeight: fontWeight,
            height: height,
            letterSpacing: letterSpacing,
            color: color,
          ),
        AppFontStyle.jakarta => GoogleFonts.plusJakartaSans(
            fontSize: fontSize,
            fontWeight: fontWeight,
            height: height,
            letterSpacing: letterSpacing,
            color: color,
          ),
      };

  static TextTheme _textThemeFor(AppFontStyle style, TextTheme base, HLColors x) {
    final themed = switch (style) {
      AppFontStyle.inter => GoogleFonts.interTextTheme(base),
      AppFontStyle.beVietnam => GoogleFonts.beVietnamProTextTheme(base),
      AppFontStyle.jakarta => GoogleFonts.plusJakartaSansTextTheme(base),
    };
    return themed
        .copyWith(
          headlineSmall: _font(style, fontSize: 22, fontWeight: FontWeight.w800, height: 1.24, letterSpacing: -0.45),
          titleLarge: _font(style, fontSize: 19, fontWeight: FontWeight.w800, height: 1.28, letterSpacing: -0.35),
          titleMedium: _font(style, fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.32, letterSpacing: -0.2),
          titleSmall: _font(style, fontSize: 14, fontWeight: FontWeight.w700, height: 1.32, letterSpacing: -0.15),
          bodyLarge: _font(style, fontSize: 15, fontWeight: FontWeight.w500, height: 1.48),
          bodyMedium: _font(style, fontSize: 14, fontWeight: FontWeight.w500, height: 1.44),
          bodySmall: _font(style, fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.38),
          labelLarge: _font(style, fontSize: 13.5, fontWeight: FontWeight.w600, letterSpacing: -0.1),
          labelMedium: _font(style, fontSize: 12, fontWeight: FontWeight.w600),
          labelSmall: _font(style, fontSize: 11.5, fontWeight: FontWeight.w500),
        )
        .apply(bodyColor: x.text, displayColor: x.text);
  }

  static ThemeData _build(HLColors x, Brightness b, AppearanceState app) {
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
      onError: x.onDanger,
      surface: x.surface,
      onSurface: x.text,
      onSurfaceVariant: x.textSub,
      surfaceContainerLowest: x.surface,
      surfaceContainerLow: x.surface,
      surfaceContainer: x.surface,
      surfaceContainerHigh: x.subtle,
      surfaceContainerHighest: x.subtle,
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

    final text = _textThemeFor(app.fontStyle, base.textTheme, x);

    OutlineInputBorder ob(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(Sp.rInput),
          borderSide: BorderSide(color: c, width: w),
        );

    return base.copyWith(
      textTheme: text,
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: x.canvas,
        foregroundColor: x.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleSpacing: 16,
        toolbarHeight: 56,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent)
            : SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
        titleTextStyle: text.titleLarge?.copyWith(color: x.text),
        iconTheme: IconThemeData(color: x.text, size: 21),
      ),
      cardTheme: CardThemeData(
        color: x.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Sp.rCard),
          side: BorderSide(color: x.border.withValues(alpha: isDark ? 0.9 : 0.65), width: 0.8),
        ),
      ),
      dividerTheme: DividerThemeData(color: x.border, thickness: 0.8, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: x.subtle,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        labelStyle: TextStyle(color: x.textSub, fontSize: 13.5, fontWeight: FontWeight.w500),
        floatingLabelStyle: TextStyle(color: x.primary, fontSize: 13, fontWeight: FontWeight.w700),
        hintStyle: TextStyle(color: x.muted, fontSize: 13.5),
        errorStyle: TextStyle(color: x.danger, fontSize: 11.5, fontWeight: FontWeight.w500),
        prefixIconColor: x.muted,
        suffixIconColor: x.muted,
        border: ob(Colors.transparent),
        enabledBorder: ob(x.border.withValues(alpha: 0.85), 1),
        focusedBorder: ob(x.primary, 1.6),
        errorBorder: ob(x.danger, 1.1),
        focusedErrorBorder: ob(x.danger, 1.6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: x.primary,
          foregroundColor: x.onPrimary,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Sp.rInput)),
          textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: x.text,
          backgroundColor: x.surface,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          side: BorderSide(color: x.borderStrong, width: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Sp.rInput)),
          textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: x.primary,
          minimumSize: const Size(44, 38),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: x.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: x.borderStrong,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Sp.rSheet)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: x.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? x.subtle : const Color(0xFF151C2C),
        contentTextStyle: text.bodyMedium?.copyWith(color: isDark ? x.text : Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? Colors.white : (isDark ? x.textSub : Colors.white),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? x.primary : x.borderStrong.withValues(alpha: 0.65),
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: x.primary),
    );
  }
}

final themeModeProvider = Provider<ThemeMode>((ref) {
  return ref.watch(appearanceProvider.select((s) => s.themeMode));
});
