import 'package:flutter_test/flutter_test.dart';
import 'package:hai_oanh_36h06207_app/report.dart';

void main() {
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
