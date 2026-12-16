import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/formatters.dart';

const _kUserCacheKey = 'hl_cached_user';

class AuthUser {
  final int id;
  final String username;
  final String? fullName;
  final String? email;
  final String role;
  final int? employeeId;
  final bool isActive;
  final bool isSetupCompleted;

  const AuthUser({
    required this.id,
    required this.username,
    this.fullName,
    this.email,
    required this.role,
    this.employeeId,
    required this.isActive,
    required this.isSetupCompleted,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';
  bool get isAccountant => role.toLowerCase() == 'accountant';
  bool get isWorker => role.toLowerCase() == 'worker';
  bool get isManager => isAdmin || isAccountant;

  String get displayName => (fullName != null && fullName!.trim().isNotEmpty) ? fullName!.trim() : username;
  String get initials => Fmt.initials(displayName);

  factory AuthUser.fromJson(Map<String, dynamic> j) => AuthUser(
        id: Fmt.toInt(j['id']),
        username: j['username']?.toString() ?? '',
        fullName: j['full_name']?.toString(),
        email: j['email']?.toString(),
        role: j['role']?.toString() ?? 'worker',
        employeeId: Fmt.toNum(j['employee_id'])?.toInt(),
        isActive: j['is_active'] == true,
        isSetupCompleted: j['is_setup_completed'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'full_name': fullName,
        'email': email,
        'role': role,
        'employee_id': employeeId,
        'is_active': isActive,
        'is_setup_completed': isSetupCompleted,
      };
}

class LoginResult {
  final bool success;
  final bool otpRequired;
  final String? otpSessionId;
  final String? emailHint;
  final int resendCooldownSecs;
  final String? error;
  final int? lockoutSeconds;
  final int? attemptsRemaining;

  const LoginResult({
    this.success = false,
    this.otpRequired = false,
    this.otpSessionId,
    this.emailHint,
    this.resendCooldownSecs = 120,
    this.error,
    this.lockoutSeconds,
    this.attemptsRemaining,
  });
}

class AuthState {
  final bool initializing;
  final bool loading;
  final AuthUser? user;
  final String? sessionId;

  const AuthState({
    this.initializing = true,
    this.loading = false,
    this.user,
    this.sessionId,
  });

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    bool? initializing,
    bool? loading,
    AuthUser? user,
    bool clearUser = false,
    String? sessionId,
  }) =>
      AuthState(
        initializing: initializing ?? this.initializing,
        loading: loading ?? this.loading,
        user: clearUser ? null : (user ?? this.user),
        sessionId: clearUser ? null : (sessionId ?? this.sessionId),
      );
}

class AuthNotifier extends StateNotifier<AuthState> {
  final ApiClient _api;

  AuthNotifier(this._api) : super(const AuthState()) {
    _api.onUnauthorized = () {
      _clearLocalOnly();
    };
    bootstrap();
  }

  Future<void> _clearLocalOnly() async {
    await TokenStore.clearAuth();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kUserCacheKey);
    if (mounted) {
      state = const AuthState(initializing: false);
    }
  }

  Future<void> bootstrap() async {
    try {
      final token = await TokenStore.getAccessToken();
      if (token == null || token.isEmpty) {
        state = const AuthState(initializing: false);
        return;
      }

      // Restore cached user immediately, then validate with /auth/me
      final prefs = await SharedPreferences.getInstance();
      final cachedRaw = prefs.getString(_kUserCacheKey);
      AuthUser? cachedUser;
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        try {
          cachedUser = AuthUser.fromJson(Map<String, dynamic>.from(jsonDecode(cachedRaw) as Map));
        } catch (_) {}
      }

      final sid = await TokenStore.getSessionId();
      try {
        final me = await _api.get('/auth/me');
        final user = AuthUser.fromJson(Map<String, dynamic>.from(me as Map));
        await prefs.setString(_kUserCacheKey, jsonEncode(user.toJson()));
        state = AuthState(initializing: false, user: user, sessionId: sid);
      } on ApiException catch (e) {
        if (e.statusCode == 401) {
          await _clearLocalOnly();
        } else if (cachedUser != null) {
          // Offline / temporary network blip: keep cached user so app opens cleanly
          state = AuthState(initializing: false, user: cachedUser, sessionId: sid);
        } else {
          state = const AuthState(initializing: false);
        }
      }
    } catch (_) {
      state = const AuthState(initializing: false);
    }
  }

  Future<LoginResult> login(String username, String password) async {
    state = state.copyWith(loading: true);
    try {
      final deviceId = await TokenStore.getOrCreateDeviceId();
      final res = await _api.post('/auth/login', data: {
        'username': username.trim(),
        'password': password,
        'device_id': deviceId,
        'device_name': 'Hiệp Lợi HR Android',
      });
      final map = Map<String, dynamic>.from(res as Map);

      if (map['otp_required'] == true) {
        state = state.copyWith(loading: false);
        return LoginResult(
          otpRequired: true,
          otpSessionId: map['otp_session_id']?.toString(),
          emailHint: map['email_hint']?.toString(),
          resendCooldownSecs: Fmt.toInt(map['resend_cooldown_secs'], 120),
        );
      }

      await _applyTokenPayload(map);
      return const LoginResult(success: true);
    } on ApiException catch (e) {
      state = state.copyWith(loading: false);
      final lockSecs = int.tryParse(e.headers['x-lockout-seconds'] ?? '');
      final attemptsLeft = int.tryParse(e.headers['x-attempts-remaining'] ?? '');
      return LoginResult(
        error: e.message,
        lockoutSeconds: e.statusCode == 429 ? (lockSecs ?? 900) : null,
        attemptsRemaining: attemptsLeft,
      );
    } catch (e) {
      state = state.copyWith(loading: false);
      return LoginResult(error: e.toString());
    }
  }

  Future<LoginResult> verifyOtp(String otpSessionId, String code) async {
    state = state.copyWith(loading: true);
    try {
      final deviceId = await TokenStore.getOrCreateDeviceId();
      final res = await _api.post('/auth/otp/verify', data: {
        'otp_session_id': otpSessionId,
        'code': code.trim(),
        'device_id': deviceId,
      });
      await _applyTokenPayload(Map<String, dynamic>.from(res as Map));
      return const LoginResult(success: true);
    } on ApiException catch (e) {
      state = state.copyWith(loading: false);
      return LoginResult(error: e.message);
    } catch (e) {
      state = state.copyWith(loading: false);
      return LoginResult(error: e.toString());
    }
  }

  Future<String?> resendOtp(String otpSessionId) async {
    try {
      await _api.post('/auth/otp/resend', data: {'otp_session_id': otpSessionId});
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> _applyTokenPayload(Map<String, dynamic> map) async {
    final access = map['access_token']?.toString() ?? '';
    final refresh = map['refresh_token']?.toString() ?? '';
    final sid = map['session_id']?.toString();
    final user = AuthUser.fromJson(Map<String, dynamic>.from(map['user'] as Map));

    await TokenStore.saveTokens(access, refresh, sessionId: sid);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserCacheKey, jsonEncode(user.toJson()));

    state = AuthState(initializing: false, loading: false, user: user, sessionId: sid);
  }

  Future<void> logout() async {
    try {
      await _api.post('/auth/logout');
    } catch (_) {}
    await _clearLocalOnly();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final api = ref.read(apiClientProvider);
  return AuthNotifier(api);
});
