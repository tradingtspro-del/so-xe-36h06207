import 'package:flutter_test/flutter_test.dart';
import 'package:hai_oanh_36h06207_app/quick_entry.dart';

void main() {
  test('tách câu nhiều khoản mà không tự lưu hoặc tự đoán số km', () {
    final items = suggestQuickEntries(
      'ngày 11/11 bỏm dầu 20 lit . Giá 21k hết 420k . '
      'Chuyển heo trại A đi trại B về trại A , '
      'vá lốp 200k ,Ứng 5 triệu',
      '2026-11',
    );
    expect(items.map((item) => item.table), ['fuel', 'trips', 'repair', 'advance']);
    expect(items.map((item) => item.date), everyElement('2026-11-11'));
    expect(items[0].values['price'], 21000);
    expect(items[0].values['amount'], 420000);
    expect(items[0].values['liters'], 20);
    expect(items[1].values['km'], isNull);
    expect(items[2].values['amount'], 200000);
    expect(items[3].values['amount'], 5000000);
    expect(items[0].warnings.join(' '), contains('công ty'));
  });

  test('nhắc khi số lít nhân đơn giá khác số tiền', () {
    final item = suggestQuickEntries('05/11 bơm dầu 20 lít giá 21k hết 430k', '2026-11').single;
    expect(item.values['amount'], 430000);
    expect(item.warnings.join(' '), contains('không khớp'));
  });

  test('không đoán ngày không hợp lệ hoặc thành tiền khi có nhiều số tiền', () {
    final invalid = suggestQuickEntries('31/02 vá lốp 200k', '2026-11').single;
    expect(invalid.date, isNull);
    final ambiguous = suggestQuickEntries('vá lốp 200k và 300k', '2026-11').single;
    expect(ambiguous.values['amount'], isNull);
    expect(ambiguous.warnings.join(' '), contains('Chưa rõ thành tiền'));
  });

  test('không tự gán nội dung không nhận diện được', () {
    expect(suggestQuickEntries('một ghi chép chưa rõ', '2026-11'), isEmpty);
  });

  test('nhận diện số tiền với đơn vị đồng viết tắt', () {
    final item = suggestQuickEntries('vá lốp 200000đ', '2026-11').single;
    expect(item.values['amount'], 200000);
  });

  test('không lấy một phần của cách viết số còn mơ hồ', () {
    final amount = suggestQuickEntries('ứng 1 triệu 2', '2026-11').single;
    expect(amount.values['amount'], isNull);
    final price = suggestQuickEntries('bơm dầu giá 26 340 hết 420k', '2026-11').single;
    expect(price.values['price'], isNull);
  });
}
