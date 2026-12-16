import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/server_config.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final Map<String, String> headers;

  ApiException(this.message, {this.statusCode, this.headers = const {}});

  @override
  String toString() => message;
}

/// Encrypted Android Keystore storage for JWT tokens & persistent Device ID
class TokenStore {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _kAccess = 'hl_access_token';
  static const _kRefresh = 'hl_refresh_token';
  static const _kSessionId = 'hl_session_id';
  static const _kDeviceId = 'hl_device_id';

  static String? _memAccess;
  static String? _memRefresh;
  static String? _memSession;
  static String? _memDevice;
  static bool _loaded = false;

  static Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _memAccess = await _storage.read(key: _kAccess);
    _memRefresh = await _storage.read(key: _kRefresh);
    _memSession = await _storage.read(key: _kSessionId);
    _memDevice = await _storage.read(key: _kDeviceId);
    _loaded = true;
  }

  static Future<String?> getAccessToken() async {
    await _ensureLoaded();
    return _memAccess;
  }

  static Future<String?> getRefreshToken() async {
    await _ensureLoaded();
    return _memRefresh;
  }

  static Future<String?> getSessionId() async {
    await _ensureLoaded();
    return _memSession;
  }

  static Future<String> getOrCreateDeviceId() async {
    await _ensureLoaded();
    if (_memDevice != null && _memDevice!.isNotEmpty) return _memDevice!;
    final rng = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final randPart = List.generate(14, (_) => chars[rng.nextInt(chars.length)]).join();
    final id = 'apk_${randPart}_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    _memDevice = id;
    await _storage.write(key: _kDeviceId, value: id);
    return id;
  }

  static Future<void> saveTokens(String access, String refresh, {String? sessionId}) async {
    _memAccess = access;
    _memRefresh = refresh;
    if (sessionId != null) _memSession = sessionId;
    _loaded = true;
    await _storage.write(key: _kAccess, value: access);
    await _storage.write(key: _kRefresh, value: refresh);
    if (sessionId != null) {
      await _storage.write(key: _kSessionId, value: sessionId);
    }
  }

  static Future<void> clearAuth() async {
    _memAccess = null;
    _memRefresh = null;
    _memSession = null;
    _loaded = true;
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
    await _storage.delete(key: _kSessionId);
  }
}

class ApiClient {
  late final Dio _dio;
  Future<bool>? _refreshFuture;
  VoidCallback? onUnauthorized;

  ApiClient(String initialBaseUrl) {
    _dio = Dio(BaseOptions(
      baseUrl: '$initialBaseUrl/api',
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    ));

    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await TokenStore.getAccessToken();
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (err, handler) async {
        final code = err.response?.statusCode;
        final path = err.requestOptions.path;
        final alreadyRetried = err.requestOptions.extra['_retried'] == true;

        if (code == 401 &&
            !alreadyRetried &&
            !path.contains('/auth/login') &&
            !path.contains('/auth/refresh') &&
            !path.contains('/auth/otp/')) {
          final ok = await _tryRefresh();
          if (ok) {
            final newToken = await TokenStore.getAccessToken();
            final req = err.requestOptions;
            req.extra['_retried'] = true;
            req.headers['Authorization'] = 'Bearer $newToken';
            try {
              final retryResp = await _dio.fetch(req);
              return handler.resolve(retryResp);
            } on DioException catch (e) {
              return handler.next(e);
            }
          } else {
            await TokenStore.clearAuth();
            onUnauthorized?.call();
          }
        }
        handler.next(err);
      },
    ));
  }

  void updateBaseUrl(String serverRoot) {
    _dio.options.baseUrl = '$serverRoot/api';
  }

  String get serverRoot => _dio.options.baseUrl.replaceFirst(RegExp(r'/api$'), '');

  Future<bool> _tryRefresh() {
    return _refreshFuture ??= _doRefresh().whenComplete(() {
      _refreshFuture = null;
    });
  }

  Future<bool> _doRefresh() async {
    try {
      final refreshTok = await TokenStore.getRefreshToken();
      if (refreshTok == null || refreshTok.isEmpty) return false;
      final bare = Dio(BaseOptions(
        baseUrl: _dio.options.baseUrl,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 15),
      ));
      final res = await bare.post('/auth/refresh', data: {'refresh_token': refreshTok});
      if (res.data is Map && res.data['access_token'] != null) {
        await TokenStore.saveTokens(
          res.data['access_token'].toString(),
          (res.data['refresh_token'] ?? refreshTok).toString(),
          sessionId: res.data['session_id']?.toString(),
        );
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  ApiException _toApiException(DioException e) {
    final code = e.response?.statusCode;
    final data = e.response?.data;
    final flatHeaders = <String, String>{};
    e.response?.headers.forEach((k, vals) {
      if (vals.isNotEmpty) flatHeaders[k.toLowerCase()] = vals.first;
    });

    if (data is Map && data['detail'] != null) {
      final d = data['detail'];
      if (d is String && d.trim().isNotEmpty) {
        return ApiException(d.trim(), statusCode: code, headers: flatHeaders);
      }
      if (d is List && d.isNotEmpty) {
        final msg = d.map((item) => item is Map ? (item['msg'] ?? item.toString()) : item.toString()).join('\n');
        return ApiException(msg, statusCode: code, headers: flatHeaders);
      }
    }
    if (code == 403) return ApiException('Bạn không có quyền xem mục này.', statusCode: code, headers: flatHeaders);
    if (code == 429) return ApiException('Quá nhiều yêu cầu. Vui lòng chờ giây lát.', statusCode: code, headers: flatHeaders);

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return ApiException('Quá thời gian kết nối máy chủ. Kiểm tra lại Wi-Fi/mạng hoặc địa chỉ Server.', statusCode: code);
      case DioExceptionType.connectionError:
        return ApiException('Không thể kết nối máy chủ ($serverRoot). Hãy kiểm tra địa chỉ Server và mạng.', statusCode: code);
      default:
        return ApiException('Lỗi kết nối (HTTP ${code ?? "?"}).', statusCode: code, headers: flatHeaders);
    }
  }

  Future<bool> testHealth(String rawServerUrl) async {
    final clean = normalizeServerUrl(rawServerUrl);
    final bare = Dio(BaseOptions(
      baseUrl: '$clean/api',
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
    ));
    final res = await bare.get('/health');
    return res.statusCode == 200 && res.data is Map && res.data['status'] == 'ok';
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.get(path, queryParameters: query);
      return res.data;
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<dynamic> post(String path, {dynamic data, Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.post(path, data: data, queryParameters: query);
      return res.data;
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<dynamic> put(String path, {dynamic data, Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.put(path, data: data, queryParameters: query);
      return res.data;
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<dynamic> delete(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.delete(path, queryParameters: query);
      return res.data;
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<Uint8List> getBytes(String path) async {
    try {
      final normalizedPath = path.startsWith('/api/') ? path.substring(4) : path;
      final res = await _dio.get<List<int>>(
        normalizedPath,
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(res.data ?? const <int>[]);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final initialUrl = ref.read(serverUrlProvider);
  final client = ApiClient(initialUrl);
  ref.listen<String>(serverUrlProvider, (_, next) {
    client.updateBaseUrl(next);
  });
  return client;
});
