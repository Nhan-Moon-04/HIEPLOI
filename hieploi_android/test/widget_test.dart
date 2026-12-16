import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hieploi_android/core/config/server_config.dart';
import 'package:hieploi_android/core/theme/app_theme.dart';
import 'package:hieploi_android/core/theme/appearance_provider.dart';
import 'package:hieploi_android/core/utils/formatters.dart';
import 'package:hieploi_android/features/auth/login_screen.dart';
import 'package:hieploi_android/features/menu/appearance_screen.dart';
import 'package:hieploi_android/features/menu/menu_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  test('normalizeServerUrl normalizes LAN and HTTPS VPS URLs cleanly', () {
    expect(kDefaultServerUrl, 'https://hieploivn.duckdns.org:444');
    expect(normalizeServerUrl('192.168.1.50:8000/'), 'http://192.168.1.50:8000');
    expect(normalizeServerUrl('https://hieploivn.duckdns.org:444/api/'), 'https://hieploivn.duckdns.org:444');
    expect(normalizeServerUrl('   '), kDefaultServerUrl);
  });

  test('Fmt safely parses FastAPI String-encoded Decimals without TypeError', () {
    expect(Fmt.toNum('5800000.00'), 5800000.0);
    expect(Fmt.toDouble('12500000.50'), 12500000.5);
    expect(Fmt.toInt('27'), 27);
    expect(Fmt.toInt('27.00'), 27);
    expect(Fmt.toNum(null), isNull);
    expect(Fmt.toDouble('invalid', 99), 99);
    expect(Fmt.toDouble(double.nan), 0);

    expect(Fmt.vnd('5800000.00'), '5.800.000 đ');
    expect(Fmt.compactVnd('12500000.00'), '12.5 tr');
    expect(Fmt.numStr('216.50'), '216,5');
    expect(Fmt.monthLabel('2026-12'), 'Tháng 12/2026');
    expect(Fmt.roleVn('accountant'), 'Kế toán');
    expect(Fmt.initials('TRIEU HUE KIEU'), 'TK');
    expect(Fmt.normalize('Nguyễn Thiện Nhân'), 'nguyen thien nhan');
  });

  test('AppearanceState produces valid 3-stop gradients and HEX codes', () {
    const state = AppearanceState();
    expect(state.primaryHex, '#1A6BFF');
    expect(state.headerGradient.length, 3);
    final darkColors = HLColors.fromAppearance(state, Brightness.dark);
    final lightColors = HLColors.fromAppearance(state, Brightness.light);
    expect(darkColors.canvas, const Color(0xFF0B0E17));
    expect(lightColors.canvas, const Color(0xFFF4F5F9));
  });

  testWidgets('LoginScreen renders cleanly in Light and Dark themes without overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: theme,
            home: const LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hiệp Lợi HR'), findsWidgets);
      expect(find.text('Đăng nhập'), findsWidgets);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('AppearanceScreen and MenuScreen render cleanly without errors', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AppearanceScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Giao diện & Cá nhân hóa'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const MenuScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tiện ích & Cài đặt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
