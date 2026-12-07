import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hai_oanh_36h06207_app/data.dart';
import 'package:hai_oanh_36h06207_app/report.dart';

void main() {
  test('bản ghi mẫu cũ chỉ được đề xuất nếu mọi trường vẫn khớp', () {
    final (table, sample) = sampleData().firstWhere((entry) => entry.$1 == 'fuel');
    expect(matchesSample(table, Map.of(sample), sample), isTrue);
    expect(matchesSample(table, {...sample, 'liters': 20.0}, sample), isFalse);
    expect(matchesSample(table, {...sample, 'amount': 1}, sample), isFalse);
    expect(matchesSample(table, {...sample, 'id': 42}, sample), isFalse);
  });

  test('khôi phục đúng các bảng, chấp nhận bản cũ không có số dư', () {
    final backup = {
      'format': 'so-xe-36h06207', 'version': 2,
      'fuel': [{'id': 1, 'date': '2026-11-05', 'note': '', 'price': 26000, 'amount': 520000}],
      'advance': [], 'repair': [], 'routes': [], 'trips': [],
    };
    final parsed = parseBackup(jsonEncode(backup));
    expect(parsed['fuel']!.single['amount'], 520000);
    expect(parsed['monthly_opening'], isEmpty);
    backup['fuel'] = [{'id': 1, 'date': '2026-02-31', 'note': '', 'price': 26000, 'amount': 520000}];
    expect(() => parseBackup(jsonEncode(backup)), throwsFormatException);
  });

  test('từ chối bảng trùng tên, dữ liệu sai và bản ghi trùng', () {
    final backup = {
      'format': 'so-xe-36h06207', 'version': 2,
      'fuel_fills': [], 'cash_advances': [], 'maintenance_expenses': [],
      'route_templates': [], 'trip_records': [],
    };
    final parsed = parseBackup(jsonEncode(backup));
    expect(parsed['fuel'], isEmpty);
    backup['fuel'] = [];
    expect(() => parseBackup(jsonEncode(backup)), throwsFormatException);
    backup.remove('fuel');
    backup['cash_advances'] = [
      {'id': 1, 'date': '2026-11-01', 'note': '', 'amount': 5000000},
      {'id': 1, 'date': '2026-11-01', 'note': '', 'amount': 5000000},
    ];
    expect(() => parseBackup(jsonEncode(backup)), throwsFormatException);
  });

  test('số dư đầu kỳ cộng vào quỹ tiền mặt, không cộng vào tiền dầu', () {
    final report = ReportData(
      [{'amount': 400000}],
      [{'amount': 5000000}],
      [{'amount': 200000}],
      [{'km': 100, 'price': 20000, 'meal': 200000, 'wash': 200000, 'other': 0, 'ca': 1, 'kd': 1}],
      opening: -100000,
    );
    expect(report.fixed, 650000);
    expect(report.oil, 550000);
    expect(report.cash, 4050000);
    expect(report.fuelBalance, 150000);
  });
}
