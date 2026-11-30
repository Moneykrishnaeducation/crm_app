double? parseFinancialNumber(dynamic value) {
  if (value is num) {
    final number = value.toDouble();
    return number.isFinite ? number : null;
  }
  if (value == null) return null;
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;

  final accountingNegative =
      RegExp(r'^\\s*[^0-9(]*\\([^)]*\\)\\s*$').hasMatch(raw);
  final normalized = raw
      .replaceAll(',', '')
      .replaceAll(RegExp(r'[^0-9.+-]'), '');
  final parsed = double.tryParse(normalized);
  if (parsed == null || !parsed.isFinite) return null;
  return accountingNegative ? -parsed.abs() : parsed;
}
