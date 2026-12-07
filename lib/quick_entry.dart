class QuickEntrySuggestion {
  const QuickEntrySuggestion({
    required this.table,
    required this.source,
    required this.date,
    required this.values,
    required this.warnings,
  });

  final String table;
  final String source;
  final String? date;
  final Map<String, Object?> values;
  final List<String> warnings;
}

final _category = RegExp(
  r'(?:tiền\s+)?(?:bơm|bỏm|đổ)\s+dầu|(?:tiền\s+)?ứng(?:\s+chi\s+phí)?|(?:vá|làm|thay)\s+lốp|sửa\s+chữa|chuyển\s+heo|chuyến\s+(?:xe|đi)|vận\s+chuyển',
  caseSensitive: false,
);
final _date = RegExp(r'\b(\d{1,2})/(\d{1,2})(?:/(\d{4}))?\b');
final _money = RegExp(
  r'\d+(?:[.,]\d+)*(?:\s*(?:triệu|trieu|nghìn|nghin|ngàn|ngan|k|vnđ|vnd|đồng|dong|đ))(?![A-Za-z0-9À-ỹĐđ]|[ \t]+\d)',
  caseSensitive: false,
);
final _price = RegExp(
  r'giá(?:\s+dầu)?\s*[:=]?\s*(\d+(?:[.,]\d+)*(?:\s*(?:triệu|trieu|nghìn|nghin|ngàn|ngan|k|vnđ|vnd|đồng|dong|đ))?)(?![0-9.,]|[ \t]+\d)',
  caseSensitive: false,
);
final _liters = RegExp(r'(\d+(?:[.,]\d+)?)\s*(?:lít|lit)\b', caseSensitive: false);
final _distance = RegExp(r'(\d+(?:[.,]\d{3})*)\s*km\b', caseSensitive: false);

int? _parseMoney(String raw) {
  var value = raw.trim().toLowerCase();
  var multiplier = 1;
  if (RegExp(r'(triệu|trieu)$').hasMatch(value)) {
    multiplier = 1000000;
  } else if (RegExp(r'(nghìn|nghin|ngàn|ngan|k)$').hasMatch(value)) {
    multiplier = 1000;
  }
  value = value.replaceAll(RegExp(r'\s*(triệu|trieu|nghìn|nghin|ngàn|ngan|k|vnđ|vnd|đồng|dong|đ)$'), '');
  if (multiplier > 1 && RegExp(r'^\d+[.,]\d{1,2}$').hasMatch(value)) {
    final parsed = double.tryParse(value.replaceAll(',', '.'));
    return parsed == null ? null : (parsed * multiplier).round();
  }
  final parsed = int.tryParse(value.replaceAll(RegExp(r'[.,]'), ''));
  return parsed == null ? null : parsed * multiplier;
}

int? moneySuggestionFromNote(String note) {
  if (RegExp(r'\d+(?:[.,]\d+)*').allMatches(note).length != 1) return null;
  final matches = _money.allMatches(note).toList();
  if (matches.length != 1) return null;
  final raw = matches.single.group(0)!;
  final numeric = RegExp(r'^\d+(?:[.,]\d+)*').firstMatch(raw)!.group(0)!;
  final scaled = RegExp(r'(triệu|trieu|nghìn|nghin|ngàn|ngan|k)$', caseSensitive: false).hasMatch(raw);
  final valid = scaled
      ? RegExp(r'^\d+(?:[.,]\d{1,2})?$').hasMatch(numeric)
      : RegExp(r'^(?:\d+|\d{1,3}(?:[.,]\d{3})+)$').hasMatch(numeric);
  if (!valid) return null;
  final amount = _parseMoney(raw);
  return amount != null && amount > 0 ? amount : null;
}

String? _readDate(String source, String selectedMonth) {
  final matches = _date.allMatches(source);
  if (matches.isEmpty) return null;
  final match = matches.last;
  final day = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final year = match[3] == null ? int.parse(selectedMonth.substring(0, 4)) : int.parse(match[3]!);
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

/// Produces editable suggestions, never records ready for automatic saving.
List<QuickEntrySuggestion> suggestQuickEntries(String input, String selectedMonth) {
  final matches = _category.allMatches(input).toList();
  final result = <QuickEntrySuggestion>[];
  for (var i = 0; i < matches.length; i++) {
    final match = matches[i];
    final end = i + 1 == matches.length ? input.length : matches[i + 1].start;
    final source = input.substring(match.start, end).trim().replaceAll(RegExp(r'[,;.\s]+$'), '');
    final keyword = match.group(0)!.toLowerCase();
    final table = keyword.contains('dầu') ? 'fuel'
        : keyword.contains('ứng') ? 'advance'
        : keyword.contains('lốp') || keyword.contains('sửa') ? 'repair'
        : 'trips';
    final date = _readDate(input.substring(0, match.start), selectedMonth);
    final warnings = <String>[
      if (date == null) 'Chưa rõ ngày; chọn ngày trước khi lưu.'
      else 'Kiểm tra ngày và năm được gợi ý.',
    ];
    final values = <String, Object?>{};
    final priceMatch = _price.firstMatch(source);
    final price = priceMatch == null ? null : _parseMoney(priceMatch.group(1)!);
    if (price != null && (table == 'fuel' || table == 'trips')) values['price'] = price;
    final moneyMatches = _money.allMatches(source).where((m) =>
        priceMatch == null || m.start < priceMatch.start || m.start >= priceMatch.end).toList();
    final amounts = moneyMatches.map((m) => _parseMoney(m.group(0)!)).whereType<int>().toList();

    if (table == 'fuel') {
      final litersMatch = _liters.firstMatch(source);
      final liters = litersMatch == null ? null : double.tryParse(litersMatch.group(1)!.replaceAll(',', '.'));
      if (liters != null) values['liters'] = liters;
      if (amounts.length == 1) {
        values['amount'] = amounts.single;
        if (liters != null && price != null && (liters * price).round() != amounts.single) {
          warnings.add('Số lít × đơn giá không khớp thành tiền; kiểm tra lại.');
        }
      } else if (amounts.isEmpty && liters != null && price != null) {
        values['amount'] = (liters * price).round();
        warnings.add('Thành tiền là số tạm tính từ số lít và đơn giá.');
      } else {
        warnings.add('Chưa rõ thành tiền; nhập hoặc kiểm tra lại.');
      }
      warnings.add('Chỉ lưu vào mục này nếu công ty chuyển khoản trả tiền dầu.');
      values['note'] = source;
    } else if (table == 'advance' || table == 'repair') {
      if (amounts.length == 1) {
        values['amount'] = amounts.single;
      } else {
        warnings.add('Chưa rõ thành tiền; nhập hoặc kiểm tra lại.');
      }
      values['note'] = source;
    } else {
      final kmMatch = _distance.firstMatch(source);
      if (kmMatch != null) values['km'] = int.tryParse(kmMatch.group(1)!.replaceAll(RegExp(r'[.,]'), ''));
      values['name'] = source;
      warnings.add('Chọn hoặc tạo tuyến, kiểm tra số km và chi phí cố định.');
    }
    result.add(QuickEntrySuggestion(table: table, source: source, date: date, values: values, warnings: warnings));
  }
  return result;
}
