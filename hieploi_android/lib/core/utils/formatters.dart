import 'package:intl/intl.dart';

class Fmt {
  static final _vnd = NumberFormat('#,##0', 'vi_VN');
  static final _dec = NumberFormat('#,##0.#', 'vi_VN');

  static String vnd(num? value, {bool suffix = true}) {
    if (value == null) return '0${suffix ? ' đ' : ''}';
    return '${_vnd.format(value.round())}${suffix ? ' đ' : ''}';
  }

  static String compactVnd(num? value) {
    if (value == null) return '0';
    final v = value.toDouble();
    if (v.abs() >= 1e9) return '${(v / 1e9).toStringAsFixed(2)} tỷ';
    if (v.abs() >= 1e6) return '${(v / 1e6).toStringAsFixed(1)} tr';
    return _vnd.format(v.round());
  }

  static String numStr(num? value) {
    if (value == null) return '0';
    return _dec.format(value);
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
      final dt = DateTime.parse(iso).toLocal();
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
}
