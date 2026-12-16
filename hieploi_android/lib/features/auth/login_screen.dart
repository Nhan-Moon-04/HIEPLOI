import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/config/server_config.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import 'auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  String? _errorMsg;
  int? _attemptsLeft;

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _errorMsg = null;
      _attemptsLeft = null;
    });

    final res = await ref.read(authProvider.notifier).login(_userCtrl.text, _passCtrl.text);
    if (!mounted) return;

    if (res.success) return;

    if (res.otpRequired && res.otpSessionId != null) {
      await _showOtpSheet(res.otpSessionId!, res.emailHint ?? '');
      return;
    }

    setState(() {
      _errorMsg = res.error ?? 'Đăng nhập thất bại';
      _attemptsLeft = res.attemptsRemaining;
    });
  }

  Future<void> _showOtpSheet(String otpSessionId, String emailHint) async {
    final otpCtrl = TextEditingController();
    String? otpErr;
    bool busy = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final c = ctx.c;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.viewInsetsOf(ctx).bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: c.primarySoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(LucideIcons.shieldCheck, color: c.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Xác thực thiết bị mới', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
                          Text(
                            emailHint.isNotEmpty ? 'Mã OTP 6 số đã gửi về $emailHint' : 'Nhập mã OTP 6 số từ email',
                            style: TextStyle(fontSize: 12.5, color: c.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: otpCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: AppTheme.num(size: 24, weight: FontWeight.w800, color: c.text),
                  decoration: const InputDecoration(
                    hintText: '• • • • • •',
                    counterText: '',
                    labelText: 'Mã xác thực OTP (6 chữ số)',
                  ),
                ),
                if (otpErr != null) ...[
                  const SizedBox(height: 8),
                  Text(otpErr!, style: TextStyle(color: c.danger, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          if (otpCtrl.text.trim().length != 6) {
                            setSheetState(() => otpErr = 'Vui lòng nhập đủ 6 chữ số OTP.');
                            return;
                          }
                          setSheetState(() {
                            busy = true;
                            otpErr = null;
                          });
                          final r = await ref.read(authProvider.notifier).verifyOtp(otpSessionId, otpCtrl.text);
                          if (!ctx.mounted) return;
                          if (r.success) {
                            Navigator.of(ctx).pop();
                          } else {
                            setSheetState(() {
                              busy = false;
                              otpErr = r.error ?? 'Mã OTP không đúng';
                            });
                          }
                        },
                  child: busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Xác nhận đăng nhập'),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: busy ? null : () => Navigator.of(ctx).pop(),
                      child: const Text('Huỷ'),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              final err = await ref.read(authProvider.notifier).resendOtp(otpSessionId);
                              if (!ctx.mounted) return;
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text(err ?? 'Đã gửi lại mã OTP về email của bạn.')),
                              );
                            },
                      child: const Text('Gửi lại OTP'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
    otpCtrl.dispose();
  }

  Future<void> _openServerDialog() async {
    final current = ref.read(serverUrlProvider);
    final ctrl = TextEditingController(text: current);
    bool testing = false;
    String? testMsg;
    bool? testOk;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final c = ctx.c;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.viewInsetsOf(ctx).bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Cấu hình địa chỉ máy chủ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
                const SizedBox(height: 4),
                Text(
                  'Nhập IP LAN (VD: http://192.168.1.100:8000) hoặc tên miền VPS HTTPS của công ty.',
                  style: TextStyle(fontSize: 12.5, color: c.muted),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: ctrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Server URL',
                    hintText: 'http://192.168.1.100:8000',
                    prefixIcon: Icon(LucideIcons.server, size: 18),
                  ),
                ),
                if (testMsg != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: testOk == true ? c.successSoft : c.dangerSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      testMsg!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: testOk == true ? c.success : c.danger,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: testing
                            ? null
                            : () async {
                                setS(() {
                                  testing = true;
                                  testMsg = null;
                                });
                                try {
                                  final ok = await ref.read(apiClientProvider).testHealth(ctrl.text);
                                  setS(() {
                                    testing = false;
                                    testOk = ok;
                                    testMsg = ok ? 'Kết nối thành công tới Hiệp Lợi HR!' : 'Máy chủ phản hồi không hợp lệ.';
                                  });
                                } catch (e) {
                                  setS(() {
                                    testing = false;
                                    testOk = false;
                                    testMsg = 'Không thể kết nối: kiểm tra IP / Wi-Fi / cổng 8000.';
                                  });
                                }
                              },
                        icon: testing
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(LucideIcons.wifi, size: 16),
                        label: const Text('Kiểm tra'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          await ref.read(serverUrlProvider.notifier).setServerUrl(ctrl.text);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        },
                        child: const Text('Lưu địa chỉ'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final auth = ref.watch(authProvider);
    final serverUrl = ref.watch(serverUrlProvider);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Server Pill Header
                  Align(
                    alignment: Alignment.centerRight,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: _openServerDialog,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: c.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.server, size: 13.5, color: c.primary),
                            const SizedBox(width: 6),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 200),
                              child: Text(
                                serverUrl,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.textSub),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(LucideIcons.settings2, size: 13, color: c.muted),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Maritime Brand Hero Banner
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: c.heroGradient,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: c.primary.withValues(alpha: 0.24), blurRadius: 18, offset: const Offset(0, 8))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
                              ),
                              child: const Text('HL', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Hiệp Lợi HR',
                                    style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                                  ),
                                  Text(
                                    'CÔNG TY TNHH HIỆP LỢI',
                                    style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.6),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Theo dõi chấm công, tăng ca, tiền ăn, phép năm, bảng lương và tin nhắn nội bộ mọi lúc mọi nơi.',
                          style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Login Form Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: c.border),
                      boxShadow: [BoxShadow(color: c.cardShadow, blurRadius: 14, offset: const Offset(0, 4))],
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Đăng nhập tài khoản', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.text)),
                          const SizedBox(height: 4),
                          Text('Dùng tài khoản Web Hiệp Lợi HR của bạn', style: TextStyle(fontSize: 12.5, color: c.muted)),
                          const SizedBox(height: 16),

                          if (_errorMsg != null) ...[
                            Container(
                              padding: const EdgeInsets.all(11),
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: c.dangerSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: c.danger.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                children: [
                                  Icon(LucideIcons.circleAlert, size: 17, color: c.danger),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _attemptsLeft != null ? '$_errorMsg (còn $_attemptsLeft lần thử)' : _errorMsg!,
                                      style: TextStyle(color: c.danger, fontSize: 12.5, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          TextFormField(
                            controller: _userCtrl,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            decoration: const InputDecoration(
                              labelText: 'Tên đăng nhập',
                              prefixIcon: Icon(LucideIcons.user, size: 18),
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Nhập tên đăng nhập' : null,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _passCtrl,
                            obscureText: _obscure,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: 'Mật khẩu',
                              prefixIcon: const Icon(LucideIcons.lock, size: 18),
                              suffixIcon: IconButton(
                                onPressed: () => setState(() => _obscure = !_obscure),
                                icon: Icon(_obscure ? LucideIcons.eye : LucideIcons.eyeOff, size: 18),
                              ),
                            ),
                            validator: (v) => (v == null || v.isEmpty) ? 'Nhập mật khẩu' : null,
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: auth.loading ? null : _submit,
                            child: auth.loading
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Text('Đăng nhập'),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(LucideIcons.shieldCheck, size: 14, color: c.success),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Bảo mật JWT · Keystore · OTP thiết bị mới',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 11.5, color: c.muted),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
