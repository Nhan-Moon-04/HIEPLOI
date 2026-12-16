import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/config/server_config.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';

// ═════════════════════════ Quản lý phiên đăng nhập ═════════════════════════

class SessionsScreen extends ConsumerStatefulWidget {
  const SessionsScreen({super.key});

  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _sessions = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).get('/auth/sessions');
      final list = (res as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _sessions = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _revokeOne(String id, String deviceName) async {
    final ok = await confirmAction(
      context,
      title: 'Thu hồi phiên thiết bị?',
      message: 'Thiết bị "$deviceName" sẽ bị đăng xuất ngay lập tức.',
      confirmLabel: 'Thu hồi',
      danger: true,
    );
    if (!ok) return;
    try {
      await ref.read(apiClientProvider).delete('/auth/sessions/$id');
      if (!mounted) return;
      showSnack(context, 'Đã đăng xuất thiết bị "$deviceName"');
      _load();
    } catch (e) {
      if (!mounted) return;
      showSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _revokeOthers() async {
    final ok = await confirmAction(
      context,
      title: 'Đăng xuất thiết bị khác?',
      message: 'Tất cả phiên đăng nhập trên thiết bị khác sẽ bị thu hồi ngay lập tức.',
      confirmLabel: 'Đăng xuất tất cả',
      danger: true,
    );
    if (!ok) return;
    try {
      await ref.read(apiClientProvider).delete('/auth/sessions');
      if (!mounted) return;
      showSnack(context, 'Đã thu hồi tất cả thiết bị khác');
      _load();
    } catch (e) {
      if (!mounted) return;
      showSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final currentSid = ref.watch(authProvider).sessionId;
    final otherActiveCount = _sessions.where((s) => s['is_active'] == true && s['id']?.toString() != currentSid).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thiết bị & Phiên'),
        actions: [
          if (otherActiveCount > 0)
            TextButton.icon(
              onPressed: _revokeOthers,
              style: TextButton.styleFrom(foregroundColor: c.danger),
              icon: const Icon(LucideIcons.logOut, size: 15),
              label: const Text('Thoát khác'),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: XConstrainedBody(
        maxWidth: 720,
        child: RefreshIndicator(
          onRefresh: _load,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [const SizedBox(height: 60), XError(message: _error!, onRetry: _load)],
                    )
                  : _sessions.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 60),
                            XEmpty(icon: LucideIcons.smartphone, title: 'Không có phiên đăng nhập nào'),
                          ],
                        )
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                          children: [
                            XBanner(
                              tone: Tone.primary,
                              title: 'Giám sát thiết bị truy cập',
                              message: 'Nếu thấy thiết bị lạ, bạn có thể thu hồi ngay lập tức và đổi mật khẩu.',
                            ),
                            const SizedBox(height: 12),
                            for (final s in _sessions) ...[
                              Builder(builder: (_) {
                                final id = s['id']?.toString() ?? '';
                                final device = s['device_name']?.toString() ?? 'Thiết bị';
                                final active = s['is_active'] == true;
                                final isCurrent = currentSid != null && id == currentSid;
                                return XCard(
                                  accent: isCurrent ? c.success : null,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(
                                          color: isCurrent
                                              ? c.successSoft
                                              : (active ? c.primarySoft : c.subtle),
                                          borderRadius: BorderRadius.circular(13),
                                        ),
                                        child: Icon(
                                          LucideIcons.smartphone,
                                          size: 20,
                                          color: isCurrent ? c.success : (active ? c.primary : c.muted),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    device,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                if (isCurrent)
                                                  const StatusChip('Thiết bị này', tone: Tone.success, dense: true)
                                                else
                                                  StatusChip(
                                                    active ? 'Hoạt động' : 'Đã thu hồi',
                                                    tone: active ? Tone.primary : Tone.neutral,
                                                    dense: true,
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              'IP: ${s['ip_address'] ?? '—'} · ${Fmt.dateTimeVn(s['last_active_at']?.toString())}',
                                              style: TextStyle(fontSize: 12, color: c.muted),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (active && !isCurrent) ...[
                                        const SizedBox(width: 6),
                                        IconButton(
                                          onPressed: () => _revokeOne(id, device),
                                          icon: Icon(LucideIcons.trash2, size: 18, color: c.danger),
                                          tooltip: 'Thu hồi phiên',
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),
                              const SizedBox(height: 9),
                            ],
                          ],
                        ),
        ),
      ),
    );
  }
}

// ═════════════════════════ Đổi mật khẩu ═════════════════════════

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _oldCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _busy = false;
  bool _hide = true;

  @override
  void dispose() {
    _oldCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).put('/auth/change-password', data: {
        'old_password': _oldCtrl.text,
        'new_password': _newCtrl.text,
        'confirm_password': _confirmCtrl.text,
      });
      if (!mounted) return;
      showSnack(context, 'Đổi mật khẩu thành công. Các thiết bị khác đã được đăng xuất.');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Đổi mật khẩu')),
      body: XConstrainedBody(
        maxWidth: 560,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
          children: [
            const XBanner(
              tone: Tone.warn,
              title: 'Bảo mật tài khoản',
              message: 'Sau khi đổi mật khẩu, toàn bộ phiên đăng nhập trên các thiết bị khác sẽ tự động đăng xuất.',
            ),
            const SizedBox(height: 14),
            XCard(
              padding: const EdgeInsets.all(18),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _oldCtrl,
                      obscureText: _hide,
                      decoration: InputDecoration(
                        labelText: 'Mật khẩu hiện tại',
                        prefixIcon: const Icon(LucideIcons.lock, size: 18),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _hide = !_hide),
                          icon: Icon(_hide ? LucideIcons.eye : LucideIcons.eyeOff, size: 18),
                        ),
                      ),
                      validator: (v) => (v == null || v.isEmpty) ? 'Vui lòng nhập mật khẩu hiện tại' : null,
                    ),
                    const SizedBox(height: 13),
                    TextFormField(
                      controller: _newCtrl,
                      obscureText: _hide,
                      decoration: const InputDecoration(
                        labelText: 'Mật khẩu mới (tối thiểu 6 ký tự)',
                        prefixIcon: Icon(LucideIcons.keyRound, size: 18),
                      ),
                      validator: (v) => (v == null || v.length < 6) ? 'Mật khẩu mới phải từ 6 ký tự' : null,
                    ),
                    const SizedBox(height: 13),
                    TextFormField(
                      controller: _confirmCtrl,
                      obscureText: _hide,
                      decoration: const InputDecoration(
                        labelText: 'Nhập lại mật khẩu mới',
                        prefixIcon: Icon(LucideIcons.shieldCheck, size: 18),
                      ),
                      validator: (v) => v != _newCtrl.text ? 'Mật khẩu xác nhận không khớp' : null,
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Cập nhật mật khẩu'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════ Cấu hình máy chủ VPS / LAN ═════════════════════════

Future<void> showServerSettingsDialog(BuildContext context, WidgetRef ref) async {
  final ctrl = TextEditingController(text: ref.read(serverUrlProvider));
  bool testing = false;
  String? statusMsg;
  bool statusOk = false;

  await showXSheet(
    context,
    title: 'Cấu hình địa chỉ máy chủ',
    subtitle: 'Trỏ tới VPS Hiệp Lợi (HTTPS) hoặc IP nội bộ LAN',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModal) {
        final c = ctx.c;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Địa chỉ Server',
                  hintText: kDefaultServerUrl,
                  prefixIcon: Icon(LucideIcons.server, size: 18),
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  avatar: Icon(LucideIcons.globe, size: 14, color: c.primary),
                  label: const Text('Dùng VPS mặc định (HTTPS)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  backgroundColor: c.primarySoft,
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Sp.rPill)),
                  onPressed: () {
                    ctrl.text = kDefaultServerUrl;
                    setModal(() => statusMsg = null);
                  },
                ),
              ),
              if (statusMsg != null) ...[
                const SizedBox(height: 12),
                XBanner(
                  tone: statusOk ? Tone.success : Tone.danger,
                  title: statusOk ? 'Kết nối thành công' : 'Không thể kết nối',
                  message: statusMsg!,
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: testing
                          ? null
                          : () async {
                              setModal(() {
                                testing = true;
                                statusMsg = null;
                              });
                              try {
                                final ok = await ref.read(apiClientProvider).testHealth(ctrl.text);
                                setModal(() {
                                  testing = false;
                                  statusOk = ok;
                                  statusMsg = ok
                                      ? 'Máy chủ Hiệp Lợi phản hồi bình thường!'
                                      : 'Máy chủ không phản hồi đúng trạng thái /health.';
                                });
                              } catch (e) {
                                setModal(() {
                                  testing = false;
                                  statusOk = false;
                                  statusMsg = '$e';
                                });
                              }
                            },
                      child: testing
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Kiểm tra'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        await ref.read(serverUrlProvider.notifier).setServerUrl(ctrl.text);
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          showSnack(context, 'Đã lưu địa chỉ máy chủ');
                        }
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
