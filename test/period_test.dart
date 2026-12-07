import 'package:flutter_test/flutter_test.dart';
import 'package:hai_oanh_36h06207_app/period.dart';

void main() {
  test('ranh giới tháng xử lý qua năm và tháng hai', () {
    expect(nextMonthStart('2026-12'), '2027-01-01');
    expect(nextMonthStart('2027-12'), '2028-01-01');
    expect(nextMonthStart('2028-02'), '2028-03-01');
    expect(previousMonth('2027-01'), '2026-12');
  });
}
