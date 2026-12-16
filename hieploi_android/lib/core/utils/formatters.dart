import 'package:intl/intl.dart';

class Fmt {
  static final _vnd = NumberFormat('#,##0', 'vi_VN');
  static final _dec = NumberFormat('#,##0.#', 'vi_VN');

  /// Safely converts dynamic JSON values (int, double, Numeric String, null) to num.
  /// Eliminates release-mode TypeError crashes when FastAPI serializes Decimal as String.
  static num? toNum(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.isNaN || value.isInfinite ? 0 : value;
    if (value is String) {
      final cleaned = value.trim().replaceAll(',', '');
      if (cleaned.isEmpty) return null;
      return num.tryParse(cleaned);
    }
    return null;
  }

  static double toDouble(dynamic value, [double fallback = 0]) =>
      toNum(value)?.toDouble() ?? fallback;

  static int toInt(dynamic value, [int fallback = 0]) =>
      toNum(value)?.round() ?? fallback;

  static String vnd(dynamic value, {bool suffix = true}) {
    final n = toNum(value);
    if (n == null) return '0${suffix ? ' đ' : ''}';
    return '${_vnd.format(n.round())}${suffix ? ' đ' : ''}';
  }

  static String compactVnd(dynamic value) {
    final n = toNum(value);
    if (n == null) return '0';
    final v = n.toDouble();
    if (v.abs() >= 1e9) return '${(v / 1e9).toStringAsFixed(2)} tỷ';
    if (v.abs() >= 1e6) return '${(v / 1e6).toStringAsFixed(1)} tr';
    return _vnd.format(v.round());
  }

  static String numStr(dynamic value) {
    final n = toNum(value);
    if (n == null) return '0';
    return _dec.format(n);
  }

  static String monthKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}';

  static String monthLabel(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length != 2) return monthKey;
    return 'Tháng ${int.tryParse(parts[1]) ?? parts[1]}/${parts[0]}';
  }

  static String dateVn(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    try {
      final dt = DateTime.parse(iso);
      return DateFormat('dd/MM/yyyy').format(dt);
    } catch (_) {
      return iso;
    }
  }

  static String dateTimeVn(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    try {
      final s = iso.trim();
      final normalized = RegExp(r'(Z|[+-]\d{2}:?\d{2})$', caseSensitive: false).hasMatch(s) ? s : '${s}Z';
      final dt = DateTime.parse(normalized).toLocal();
      return DateFormat('dd/MM/yyyy HH:mm').format(dt);
    } catch (_) {
      return iso;
    }
  }

  static String roleVn(String? role) => switch (role?.toLowerCase()) {
        'admin' => 'Quản trị viên',
        'accountant' => 'Kế toán',
        'import_export' => 'Xuất nhập khẩu',
        'worker' => 'Nhân viên',
        _ => role ?? 'Người dùng',
      };

  static String initials(String? name) {
    final t = (name ?? '').trim();
    if (t.isEmpty) return 'HL';
    final parts = t.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  /// Diacritic-insensitive Vietnamese search normalizer.
  static String normalize(String? input) {
    if (input == null || input.isEmpty) return '';
    var s = input.toLowerCase().trim();
    const map = {
      'à': 'a', 'á': 'a', 'ạ': 'a', 'ả': 'a', 'ã': 'a',
      'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ậ': 'a', 'ẩ': 'a', 'ẫ': 'a',
      'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ặ': 'a', 'ẳ': 'a', 'ẵ': 'a',
      'è': 'e', 'é': 'e', 'ẹ': 'e', 'ẻ': 'e', 'ẽ': 'e',
      'ê': 'e', 'ề': 'e', 'ế': 'e', 'ệ': 'e', 'ể': 'e', 'ễ': 'e',
      'ì': 'i', 'í': 'i', 'ị': 'i', 'ỉ': 'i', 'ĩ': 'i',
      'ò': 'o', 'ó': 'o', 'ọ': 'o', 'ỏ': 'o', 'õ': 'o',
      'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ộ': 'o', 'ổ': 'o', 'ỗ': 'o',
      'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ợ': 'o', 'ở': 'o', 'ỡ': 'o',
      'ù': 'u', 'ú': 'u', 'ụ': 'u', 'ủ': 'u', 'ũ': 'u',
      'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ự': 'u', 'ử': 'u', 'ữ': 'u',
      'ỳ': 'y', 'ý': 'y', 'ỵ': 'y', 'ỷ': 'y', 'ỹ': 'y',
      'đ': 'd',
    };
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      buf.write(map[ch] ?? ch);
    }
    return buf.toString();
  }
}
