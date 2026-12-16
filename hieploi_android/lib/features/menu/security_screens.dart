import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/config/server_config.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/ui_kit.dart';
import '../auth/auth_provider.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Quản lý phiên đăng nhập / Thiết bị đang hoạt động
// ─────────────────────────────────────────────────────────────────────────────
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
          .map((e) => Map<String, dynamic>.from(e as Map))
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

  Future<void> _revokeOne(String id) async {
    try {
      await ref.read(apiClientProvider).delete('/auth/sessions/$id');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã đăng xuất thiết bị')));
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _revokeOthers() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất thiết bị khác?'),
        content: const Text('Tất cả phiên đăng nhập trên thiết bị khác sẽ bị thu hồi ngay lập tức.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xác nhận')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiClientProvider).delete('/auth/sessions');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã thu hồi tất cả thiết bị khác')));
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final currentSid = ref.watch(authProvider).sessionId;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thiết bị & Phiên đăng nhập'),
        actions: [
          IconButton(
            onPressed: _revokeOthers,
            icon: const Icon(LucideIcons.logOut, size: 19),
            tooltip: 'Đăng xuất thiết bị khác',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(children: [const SizedBox(height: 60), HLErrorState(message: _error!, onRetry: _load)])
                : _sessions.isEmpty
                    ? ListView(children: const [SizedBox(height: 60), HLEmptyState(icon: LucideIcons.smartphone, title: 'Không có phiên nào')])
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                        itemCount: _sessions.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final s = _sessions[i];
                          final id = s['id']?.toString() ?? '';
                          final active = s['is_active'] == true;
                          final isCurrent = currentSid != null && id == currentSid;
                          return HLCard(
                            padding: const EdgeInsets.all(13),
                            child: Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: active ? c.primarySoft : c.subtle,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(LucideIcons.smartphone, size: 19, color: active ? c.primary : c.muted),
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
                                              s['device_name']?.toString() ?? 'Thiết bị',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: c.text),
                                            ),
                                          ),
                                          if (isCurrent)
                                            const HLChip('Thiết bị này', tone: Tone.success)
                                          else
                                            HLChip(active ? 'Hoạt động' : 'Đã thu hồi', tone: active ? Tone.primary : Tone.neutral),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'IP: ${s['ip_address'] ?? '—'} · Hoạt động: ${Fmt.dateTimeVn(s['last_active_at']?.toString())}',
                                        style: TextStyle(fontSize: 11.5, color: c.muted),
                                      ),
                                    ],
                                  ),
                                ),
                                if (active && !isCurrent)
                                  IconButton(
                                    onPressed: () => _revokeOne(id),
                                    icon: Icon(LucideIcons.trash2, size: 18, color: c.danger),
                                    tooltip: 'Thu hồi phiên',
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Đổi mật khẩu (tự động thu hồi các thiết bị khác ở Backend)
// ─────────────────────────────────────────────────────────────────────────────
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đổi mật khẩu thành công. Các thiết bị khác đã được đăng xuất.')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      appBar: AppBar(title: const Text('Đổi mật khẩu')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HLCard(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Sau khi đổi mật khẩu, hệ thống sẽ tự động đăng xuất tất cả phiên đăng nhập ở thiết bị khác để bảo vệ tài khoản.',
                    style: TextStyle(fontSize: 12.5, color: c.muted),
                  ),
                  const SizedBox(height: 16),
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
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _newCtrl,
                    obscureText: _hide,
                    decoration: const InputDecoration(
                      labelText: 'Mật khẩu mới (tối thiểu 6 ký tự)',
                      prefixIcon: Icon(LucideIcons.keyRound, size: 18),
                    ),
                    validator: (v) => (v == null || v.length < 6) ? 'Mật khẩu mới phải từ 6 ký tự' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _confirmCtrl,
                    obscureText: _hide,
                    decoration: const InputDecoration(
                      labelText: 'Nhập lại mật khẩu mới',
                      prefixIcon: Icon(LucideIcons.keyRound, size: 18),
                    ),
                    validator: (v) => v != _newCtrl.text ? 'Mật khẩu xác nhận không khớp' : null,
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Cập nhật mật khẩu'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Hộp thoại cấu hình địa chỉ Server LAN / VPS
// ─────────────────────────────────────────────────────────────────────────────
Future<void> showServerSettingsDialog(BuildContext context, WidgetRef ref) async {
  final ctrl = TextEditingController(text: ref.read(serverUrlProvider));
  bool testing = false;
  String? statusMsg;
  bool statusOk = false;

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModal) {
        final c = ctx.c;
        return Padding(
          padding: EdgeInsets.fromLTRB(18, 4, 18, MediaQuery.viewInsetsOf(ctx).bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Cấu hình địa chỉ máy chủ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
              const SizedBox(height: 4),
              Text(
                'Nhập địa chỉ IP LAN (vd: http://192.168.1.100:8000) hoặc tên miền HTTPS của máy chủ Hiệp Lợi.',
                style: TextStyle(fontSize: 12.5, color: c.muted),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Địa chỉ Server',
                  prefixIcon: Icon(LucideIcons.server, size: 18),
                ),
              ),
              if (statusMsg != null) ...[
                const SizedBox(height: 10),
                Text(statusMsg!, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: statusOk ? c.success : c.danger)),
              ],
              const SizedBox(height: 14),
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
                                  statusMsg = ok ? 'Kết nối máy chủ thành công!' : 'Máy chủ không phản hồi đúng trạng thái.';
                                });
                              } catch (e) {
                                setModal(() {
                                  testing = false;
                                  statusOk = false;
                                  statusMsg = 'Không kết nối được: $e';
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
                        if (ctx.mounted) Navigator.pop(ctx);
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
