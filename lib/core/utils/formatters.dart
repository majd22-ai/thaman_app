String formatMoney(double value) => value.toStringAsFixed(3);
String money(double value) => formatMoney(value);
String dateTimeLabel(DateTime date) =>
    '${date.year}/${_two(date.month)}/${_two(date.day)}  ${_two(date.hour)}:${_two(date.minute)}';
String _two(int n) => n.toString().padLeft(2, '0');
String normalizeSearch(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp('[\u064B-\u065F\u0670\u0640]'), '');
String normalizeNumber(String text) {
  var result = text.trim().replaceAll('٫', '.').replaceAll(',', '.');
  const arabic = '٠١٢٣٤٥٦٧٨٩', persian = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    result = result.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
  }
  return result;
}

double? parsePrice(String text) {
  final normalized = normalizeNumber(text);
  if (!RegExp(r'^\d+(\.\d{1,3})?$').hasMatch(normalized)) return null;
  final value = double.tryParse(normalized);
  return value != null && value.isFinite && value >= 0 && value <= 999999999
      ? value
      : null;
}

double roundPrice(double value) => (value * 1000).round() / 1000;
bool inDateRange(DateTime at, DateTime? from, DateTime? to) {
  final start = from == null ? null : DateTime(from.year, from.month, from.day);
  final end = to == null ? null : DateTime(to.year, to.month, to.day + 1);
  return (start == null || !at.isBefore(start)) &&
      (end == null || at.isBefore(end));
}
