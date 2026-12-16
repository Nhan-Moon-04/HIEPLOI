import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Default server URL (can be overridden at build time with --dart-define=API_BASE_URL=...
/// or changed live inside the app's Server Settings dialog for LAN Wi-Fi / VPS).
const String kDefaultServerUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://hieploivn.duckdns.org:444',
);

const _kServerUrlPref = 'hl_server_base_url';

String normalizeServerUrl(String raw) {
  var u = raw.trim();
  if (u.isEmpty) return kDefaultServerUrl;
  if (!u.startsWith('http://') && !u.startsWith('https://')) {
    u = 'http://$u';
  }
  while (u.endsWith('/')) {
    u = u.substring(0, u.length - 1);
  }
  if (u.endsWith('/api')) {
    u = u.substring(0, u.length - 4);
  }
  return u;
}

class ServerConfigNotifier extends StateNotifier<String> {
  ServerConfigNotifier() : super(kDefaultServerUrl) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kServerUrlPref);
    if (saved != null && saved.trim().isNotEmpty) {
      state = normalizeServerUrl(saved);
    }
  }

  Future<void> setServerUrl(String rawUrl) async {
    final normalized = normalizeServerUrl(rawUrl);
    state = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrlPref, normalized);
  }
}

final serverUrlProvider = StateNotifierProvider<ServerConfigNotifier, String>(
  (ref) => ServerConfigNotifier(),
);
