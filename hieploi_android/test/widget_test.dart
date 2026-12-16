import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hieploi_android/core/config/server_config.dart';
import 'package:hieploi_android/core/theme/app_theme.dart';
import 'package:hieploi_android/core/utils/formatters.dart';
import 'package:hieploi_android/features/auth/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  test('normalizeServerUrl normalizes LAN and HTTPS URLs cleanly', () {
    expect(normalizeServerUrl('192.168.1.50:8000/'), 'http://192.168.1.50:8000');
    expect(normalizeServerUrl('https://hr.hieploi.vn/api/'), 'https://hr.hieploi.vn');
    expect(normalizeServerUrl('   '), kDefaultServerUrl);
  });

  test('Fmt formats currency, month labels, and Vietnamese roles', () {
    expect(Fmt.monthLabel('2026-04'), 'Tháng 4/2026');
    expect(Fmt.compactVnd(12500000), '12.5 tr');
    expect(Fmt.roleVn('accountant'), 'Kế toán');
  });

  testWidgets('LoginScreen renders Enterprise brand and login form', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Hiệp Lợi HR'), findsWidgets);
    expect(find.text('Đăng nhập'), findsWidgets);
  });
}
