String nextMonthStart(String month) {
  final start = DateTime.parse('$month-01');
  final end = DateTime(start.year, start.month + 1);
  return '${end.year.toString().padLeft(4, '0')}-${end.month.toString().padLeft(2, '0')}-01';
}
