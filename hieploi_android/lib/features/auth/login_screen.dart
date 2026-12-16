import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/config/server_config.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/appearance_provider.dart';
import '../../core/widgets/app_header_backdrop.dart';
import '../../core/widgets/ui_kit.dart';
import '../menu/security_screens.dart';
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
  String? _errorTitle;
  String? _errorMsg;
  int? _attemptsLeft;
  int _lockoutSecs = 0;
  Timer? _lockTimer;

  @override
  void dispose() {
    _lockTimer?.cancel();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _startLockCountdown(int seconds) {
    _lockTimer?.cancel();
    setState(() => _lockoutSecs = seconds);
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_lockoutSecs <= 1) {
        t.cancel();
        setState(() {
          _lockoutSecs = 0;
          _errorTitle = null;
          _errorMsg = null;
        });
      } else {
        setState(() => _lockoutSecs -= 1);
      }
    });
  }

  String _fmtCountdown(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  Future<void> _submit() async {
    if (_lockoutSecs > 0) return;
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _errorTitle = null;
      _errorMsg = null;
      _attemptsLeft = null;
    });

    final res = await ref.read(authProvider.notifier).login(_userCtrl.text.trim(), _passCtrl.text);
    if (!mounted) return;

    if (res.otpRequired && res.otpSessionId != null) {
      _openOtpSheet(res.otpSessionId!, res.emailHint ?? '', res.resendCooldownSecs);
      return;
    }

    if (!res.success) {
      HapticFeedback.mediumImpact();
      if (res.lockoutSeconds != null && res.lockoutSeconds! > 0) {
        _startLockCountdown(res.lockoutSeconds!);
        setState(() {
          _errorTitle = 'Tài khoản tạm khóa bảo mật';
          _errorMsg = res.error ?? 'Nhập sai quá nhiều lần. Vui lòng thử lại sau khi hết thời gian chờ.';
        });
      } else {
        setState(() {
          _errorTitle = 'Không đăng nhập được';
          _errorMsg = res.error ?? 'Tên đăng nhập hoặc mật khẩu không chính xác.';
          _attemptsLeft = res.attemptsRemaining;
        });
      }
    }
  }

  Future<void> _openOtpSheet(String otpSessionId, String emailHint, int cooldownInit) async {
    final otpCtrl = TextEditingController();
    int cooldown = cooldownInit;
    String? err;
    bool busy = false;
    Timer? timer;

    await showXSheet<void>(
      context,
      title: 'Xác thực thiết bị mới (2FA)',
      subtitle: emailHint.isNotEmpty
          ? 'Mã OTP 6 chữ số đã gửi tới $emailHint'
          : 'Nhập mã OTP 6 chữ số được gửi về email tài khoản',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          timer ??= Timer.periodic(const Duration(seconds: 1), (t) {
            if (cooldown <= 0) {
              t.cancel();
            } else {
              try {
                setModal(() => cooldown -= 1);
              } catch (_) {
                t.cancel();
              }
            }
          });

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (err != null) ...[
                  XBanner(tone: Tone.danger, title: 'Mã OTP chưa hợp lệ', message: err!),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: otpCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: AppTheme.num(size: 24, weight: FontWeight.w800, letterSpacing: 10),
                  decoration: const InputDecoration(
                    hintText: '• • • • • •',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          if (otpCtrl.text.trim().length < 6) {
                            setModal(() => err = 'Vui lòng nhập đủ 6 chữ số OTP');
                            return;
                          }
                          setModal(() {
                            busy = true;
                            err = null;
                          });
                          final r = await ref.read(authProvider.notifier).verifyOtp(otpSessionId, otpCtrl.text);
                          if (r.success) {
                            timer?.cancel();
                            if (ctx.mounted) Navigator.pop(ctx);
                          } else {
                            setModal(() {
                              busy = false;
                              err = r.error ?? 'Mã OTP không đúng hoặc đã hết hạn';
                            });
                          }
                        },
                  child: busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                      : const Text('Xác nhận đăng nhập'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: cooldown > 0 || busy
                      ? null
                      : () async {
                          final e = await ref.read(authProvider.notifier).resendOtp(otpSessionId);
                          if (e == null) {
                            setModal(() => cooldown = 120);
                          } else {
                            setModal(() => err = e);
                          }
                        },
                  child: Text(cooldown > 0 ? 'Gửi lại mã sau ${cooldown}s' : 'Gửi lại mã OTP'),
                ),
              ],
            ),
          );
        },
      ),
    );
    timer?.cancel();
    otpCtrl.dispose();
  }

  Future<void> _openForgotSheet() async {
    final userCtrl = TextEditingController(text: _userCtrl.text.trim());
    bool busy = false;
    String? msg;
    bool ok = false;

    await showXSheet<void>(
      context,
      title: 'Quên mật khẩu',
      subtitle: 'Nhập tên đăng nhập để nhận liên kết đặt lại mật khẩu qua Gmail',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (msg != null) ...[
                XBanner(
                  tone: ok ? Tone.success : Tone.danger,
                  title: ok ? 'Đã gửi yêu cầu' : 'Không gửi được yêu cầu',
                  message: msg!,
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: userCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tên đăng nhập',
                  hintText: 'Nhập tài khoản nội bộ...',
                  prefixIcon: Icon(LucideIcons.user, size: 18),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (userCtrl.text.trim().isEmpty) {
                          setModal(() {
                            ok = false;
                            msg = 'Vui lòng nhập tên đăng nhập';
                          });
                          return;
                        }
                        setModal(() {
                          busy = true;
                          msg = null;
                        });
                        try {
                          final res = await ref.read(apiClientProvider).post(
                            '/auth/forgot-password',
                            data: {'username': userCtrl.text.trim()},
                          );
                          final detail = (res is Map ? res['detail']?.toString() : null) ??
                              'Nếu tài khoản có liên kết Gmail, hệ thống đã gửi hướng dẫn đặt lại mật khẩu.';
                          setModal(() {
                            busy = false;
                            ok = true;
                            msg = detail;
                          });
                        } catch (e) {
                          setModal(() {
                            busy = false;
                            ok = false;
                            msg = e.toString();
                          });
                        }
                      },
                child: busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                    : const Text('Gửi liên kết đặt lại'),
              ),
            ],
          ),
        ),
      ),
    );
    userCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final dark = context.isDark;
    final auth = ref.watch(authProvider);
    final serverUrl = ref.watch(serverUrlProvider);
    final host = Uri.tryParse(serverUrl)?.host ?? serverUrl;
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: c.canvas,
        body: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.only(bottom: bottomPad + 24),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Curved brand hero header backdrop (exact XNK Android layout)
              AppHeaderBackdrop(
                height: topPad + 238,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
              ),

              Padding(
                padding: EdgeInsets.fromLTRB(20, topPad + 18, 20, 0),
                child: XConstrainedBody(
                  maxWidth: 460,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Brand Identity Row + Theme & Server Controls
                      Row(children: [
                        const BrandBadge(size: 46, translucent: true),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(
                              'Hiệp Lợi HR',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.tt.titleLarge?.copyWith(color: Colors.white, letterSpacing: -0.2),
                            ),
                            Text(
                              'Quản trị Nhân sự · Chấm công · Lương',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.tt.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.82)),
                            ),
                          ]),
                        ),
                        PressScale(
                          onTap: () => ref.read(appearanceProvider.notifier).toggleThemeQuick(Theme.of(context).brightness),
                          child: Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              dark ? LucideIcons.sun : LucideIcons.moon,
                              size: 17,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PressScale(
                          onTap: () => showServerSettingsDialog(context, ref),
                          child: Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(LucideIcons.server, size: 17, color: Colors.white),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 22),
                      Text(
                        'Chào mừng trở lại',
                        style: context.tt.headlineSmall?.copyWith(color: Colors.white, fontSize: 25),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Theo dõi chấm công, tăng ca, tiền ăn & bảng lương đồng bộ thời gian thực.',
                        style: context.tt.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.84)),
                      ),
                      const SizedBox(height: 22),

                      // Floating Elevated Login Card (exact XNK r=26 soft shadow)
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: c.border.withValues(alpha: 0.7), width: 0.8),
                          boxShadow: [
                            BoxShadow(
                              color: c.primaryDark.withValues(alpha: dark ? 0.28 : 0.12),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: AutofillGroup(
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text('Đăng nhập hệ thống', style: context.tt.titleLarge),
                                const SizedBox(height: 4),
                                Text(
                                  'Sử dụng tài khoản nội bộ Công ty TNHH Hiệp Lợi.',
                                  style: context.tt.bodySmall?.copyWith(color: c.muted),
                                ),
                                const SizedBox(height: 18),

                                if (_errorMsg != null) ...[
                                  XBanner(
                                    tone: _lockoutSecs > 0 ? Tone.warn : Tone.danger,
                                    title: _errorTitle ?? 'Không đăng nhập được',
                                    message: _lockoutSecs > 0
                                        ? '$_errorMsg\nMở khóa sau: ${_fmtCountdown(_lockoutSecs)}'
                                        : _attemptsLeft != null
                                            ? '$_errorMsg\nCòn $_attemptsLeft lần thử trước khi tạm khóa.'
                                            : _errorMsg!,
                                  ),
                                  const SizedBox(height: 16),
                                ],

                                TextFormField(
                                  controller: _userCtrl,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.username],
                                  decoration: const InputDecoration(
                                    labelText: 'Tên đăng nhập',
                                    hintText: 'Nhập tên đăng nhập...',
                                    prefixIcon: Icon(LucideIcons.user, size: 18),
                                  ),
                                  validator: (v) =>
                                      (v == null || v.trim().isEmpty) ? 'Vui lòng nhập tên đăng nhập' : null,
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _passCtrl,
                                  obscureText: _obscure,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [AutofillHints.password],
                                  onFieldSubmitted: (_) => _submit(),
                                  decoration: InputDecoration(
                                    labelText: 'Mật khẩu',
                                    hintText: 'Nhập mật khẩu...',
                                    prefixIcon: const Icon(LucideIcons.lock, size: 18),
                                    suffixIcon: IconButton(
                                      tooltip: _obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                                      icon: Icon(_obscure ? LucideIcons.eye : LucideIcons.eyeOff, size: 18),
                                      onPressed: () => setState(() => _obscure = !_obscure),
                                    ),
                                  ),
                                  validator: (v) => (v == null || v.isEmpty) ? 'Vui lòng nhập mật khẩu' : null,
                                ),
                                const SizedBox(height: 6),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: _openForgotSheet,
                                    child: const Text('Quên mật khẩu?'),
                                  ),
                                ),
                                const SizedBox(height: 10),

                                // Primary Gradient CTA Button
                                PressScale(
                                  onTap: (auth.loading || _lockoutSecs > 0) ? null : _submit,
                                  child: Container(
                                    height: 52,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: _lockoutSecs > 0
                                            ? [c.muted, c.muted]
                                            : c.primaryGradient,
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                      boxShadow: _lockoutSecs > 0
                                          ? null
                                          : [
                                              BoxShadow(
                                                color: c.primary.withValues(alpha: 0.34),
                                                blurRadius: 16,
                                                offset: const Offset(0, 6),
                                              ),
                                            ],
                                    ),
                                    child: auth.loading
                                        ? SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(strokeWidth: 2.4, color: c.onPrimary),
                                          )
                                        : Row(mainAxisSize: MainAxisSize.min, children: [
                                            Icon(
                                              _lockoutSecs > 0 ? LucideIcons.lock : LucideIcons.logIn,
                                              size: 18,
                                              color: c.onPrimary,
                                            ),
                                            const SizedBox(width: 9),
                                            Text(
                                              _lockoutSecs > 0
                                                  ? 'Tạm khóa (${_fmtCountdown(_lockoutSecs)})'
                                                  : 'Đăng nhập',
                                              style: TextStyle(
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w700,
                                                color: c.onPrimary,
                                              ),
                                            ),
                                          ]),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 18),
                      // Subtle Server Connection Footer Pill
                      Center(
                        child: PressScale(
                          onTap: () => showServerSettingsDialog(context, ref),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: c.surface,
                              borderRadius: BorderRadius.circular(Sp.rPill),
                              border: Border.all(color: c.border, width: 0.8),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(color: c.success, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  'Máy chủ: $host',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.textSub),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Icon(LucideIcons.slidersHorizontal, size: 12.5, color: c.muted),
                            ]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
