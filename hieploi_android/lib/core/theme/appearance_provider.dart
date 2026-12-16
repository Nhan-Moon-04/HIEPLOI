import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Font presets matching IMEX N (XNK) Android Appearance Studio.
enum AppFontStyle {
  inter('inter', 'Inter', 'Hiện đại, sắc nét'),
  beVietnam('beVietnam', 'Be Vietnam Pro', 'Mềm mại, tối ưu tiếng Việt'),
  jakarta('jakarta', 'Plus Jakarta Sans', 'Hình học, thanh lịch');

  final String key;
  final String label;
  final String subtitle;
  const AppFontStyle(this.key, this.label, this.subtitle);

  static AppFontStyle fromKey(String? k) =>
      values.firstWhere((e) => e.key == k, orElse: () => AppFontStyle.inter);
}

/// Phone bottom navigation style matching IMEX N (XNK) Android.
enum AppNavStyle {
  floating('floating', 'Nổi (Floating Pill)', 'Thanh nổi kính mờ hiện đại'),
  docked('docked', 'Cố định (Classic)', 'Thanh đáy liền mạch gọn gàng');

  final String key;
  final String label;
  final String subtitle;
  const AppNavStyle(this.key, this.label, this.subtitle);

  static AppNavStyle fromKey(String? k) =>
      values.firstWhere((e) => e.key == k, orElse: () => AppNavStyle.floating);
}

/// Curated Fintech-Enterprise color swatches.
class AccentPreset {
  final String name;
  final Color color;
  const AccentPreset(this.name, this.color);

  static const List<AccentPreset> all = [
    AccentPreset('Xanh Fintech', Color(0xFF1A6BFF)),
    AccentPreset('Xanh Hàng Hải', Color(0xFF154D86)),
    AccentPreset('Ngọc Lục Bảo', Color(0xFF00A86B)),
    AccentPreset('Xanh Ngọc Cảng', Color(0xFF0D9488)),
    AccentPreset('Tím Hoàng Gia', Color(0xFF6D28D9)),
    AccentPreset('Hổ Phách', Color(0xFFD97706)),
    AccentPreset('Đỏ Hoa Hồng', Color(0xFFE11D48)),
    AccentPreset('Đá Xám', Color(0xFF334155)),
  ];
}

@immutable
class AppearanceState {
  static const Color defaultPrimary = Color(0xFF1A6BFF);

  final ThemeMode themeMode;
  final int primaryColorValue;
  final bool useCustomHeaderColor;
  final int headerColorValue;
  final AppFontStyle fontStyle;
  final AppNavStyle navStyle;
  final bool compactCards;
  final bool hideAmounts;

  const AppearanceState({
    this.themeMode = ThemeMode.light,
    this.primaryColorValue = 0xFF1A6BFF,
    this.useCustomHeaderColor = false,
    this.headerColorValue = 0xFF1A6BFF,
    this.fontStyle = AppFontStyle.inter,
    this.navStyle = AppNavStyle.floating,
    this.compactCards = false,
    this.hideAmounts = false,
  });

  Color get primaryColor => Color(primaryColorValue | 0xFF000000);
  Color get headerColor => Color(headerColorValue | 0xFF000000);
  String get primaryHex => formatHex(primaryColor);
  String get headerHex => formatHex(headerColor);

  List<Color> get headerGradient =>
      buildGradient3(useCustomHeaderColor ? headerColor : primaryColor);

  static String formatHex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  static List<Color> buildGradient3(Color base) {
    final hsl = HSLColor.fromColor(base);
    final dark = hsl.withLightness((hsl.lightness - 0.13).clamp(0.08, 0.68)).toColor();
    final deep = hsl.withLightness((hsl.lightness - 0.23).clamp(0.06, 0.56)).toColor();
    return [deep, dark, base];
  }

  AppearanceState copyWith({
    ThemeMode? themeMode,
    int? primaryColorValue,
    bool? useCustomHeaderColor,
    int? headerColorValue,
    AppFontStyle? fontStyle,
    AppNavStyle? navStyle,
    bool? compactCards,
    bool? hideAmounts,
  }) =>
      AppearanceState(
        themeMode: themeMode ?? this.themeMode,
        primaryColorValue: primaryColorValue ?? this.primaryColorValue,
        useCustomHeaderColor: useCustomHeaderColor ?? this.useCustomHeaderColor,
        headerColorValue: headerColorValue ?? this.headerColorValue,
        fontStyle: fontStyle ?? this.fontStyle,
        navStyle: navStyle ?? this.navStyle,
        compactCards: compactCards ?? this.compactCards,
        hideAmounts: hideAmounts ?? this.hideAmounts,
      );
}

class AppearanceNotifier extends StateNotifier<AppearanceState> {
  static const _kThemeMode = 'hl_theme_mode';
  static const _kPrimaryColor = 'hl_primary_color';
  static const _kCustomHeader = 'hl_custom_header';
  static const _kHeaderColor = 'hl_header_color';
  static const _kFontStyle = 'hl_font_style';
  static const _kNavStyle = 'hl_nav_style';
  static const _kCompactCards = 'hl_compact_cards';
  static const _kHideAmounts = 'hl_hide_amounts';

  AppearanceNotifier() : super(const AppearanceState()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final modeStr = prefs.getString(_kThemeMode);
    final mode = switch (modeStr) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
    final primary = prefs.getInt(_kPrimaryColor) ?? AppearanceState.defaultPrimary.toARGB32();
    final customHeader = prefs.getBool(_kCustomHeader) ?? false;
    final headerColor = prefs.getInt(_kHeaderColor) ?? primary;

    state = AppearanceState(
      themeMode: mode,
      primaryColorValue: primary | 0xFF000000,
      useCustomHeaderColor: customHeader,
      headerColorValue: headerColor | 0xFF000000,
      fontStyle: AppFontStyle.fromKey(prefs.getString(_kFontStyle)),
      navStyle: AppNavStyle.fromKey(prefs.getString(_kNavStyle)),
      compactCards: prefs.getBool(_kCompactCards) ?? false,
      hideAmounts: prefs.getBool(_kHideAmounts) ?? false,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    HapticFeedback.selectionClick();
    state = state.copyWith(themeMode: mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeMode, mode.name);
  }

  Future<void> toggleThemeQuick(Brightness currentBrightness) async {
    await setThemeMode(currentBrightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
  }

  Future<void> setPrimaryColor(Color color) async {
    HapticFeedback.selectionClick();
    final argb = color.toARGB32() | 0xFF000000;
    state = state.copyWith(primaryColorValue: argb);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kPrimaryColor, argb);
  }

  Future<void> setHeaderSync() async {
    HapticFeedback.selectionClick();
    state = state.copyWith(useCustomHeaderColor: false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kCustomHeader, false);
  }

  Future<void> setHeaderColor(Color color) async {
    HapticFeedback.selectionClick();
    final argb = color.toARGB32() | 0xFF000000;
    state = state.copyWith(useCustomHeaderColor: true, headerColorValue: argb);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kCustomHeader, true);
    await prefs.setInt(_kHeaderColor, argb);
  }

  Future<void> setFontStyle(AppFontStyle style) async {
    HapticFeedback.selectionClick();
    state = state.copyWith(fontStyle: style);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kFontStyle, style.key);
  }

  Future<void> setNavStyle(AppNavStyle style) async {
    HapticFeedback.selectionClick();
    state = state.copyWith(navStyle: style);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kNavStyle, style.key);
  }

  Future<void> setCompactCards(bool compact) async {
    HapticFeedback.selectionClick();
    state = state.copyWith(compactCards: compact);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kCompactCards, compact);
  }

  Future<void> toggleHideAmounts() async {
    HapticFeedback.selectionClick();
    final next = !state.hideAmounts;
    state = state.copyWith(hideAmounts: next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHideAmounts, next);
  }

  Future<void> resetDefaults() async {
    HapticFeedback.mediumImpact();
    state = const AppearanceState();
    final prefs = await SharedPreferences.getInstance();
    for (final k in [
      _kThemeMode,
      _kPrimaryColor,
      _kCustomHeader,
      _kHeaderColor,
      _kFontStyle,
      _kNavStyle,
      _kCompactCards,
      _kHideAmounts,
    ]) {
      await prefs.remove(k);
    }
  }
}

final appearanceProvider = StateNotifierProvider<AppearanceNotifier, AppearanceState>((ref) {
  return AppearanceNotifier();
});
