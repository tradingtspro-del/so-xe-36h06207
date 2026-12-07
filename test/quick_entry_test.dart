import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hai_oanh_36h06207_app/data.dart' as storage;
import 'package:hai_oanh_36h06207_app/main.dart' as app;
import 'package:hai_oanh_36h06207_app/quick_entry.dart';

class FakeStore implements storage.Store {
  bool similar = false;
  final saved = <storage.Row>[];

  @override
  Future<bool> hasSimilar(String table, storage.Row row) async => similar;

  @override
  Future<void> save(String table, storage.Row row, int? id) async {
    saved.add(row);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('ghi chú chỉ gợi ý, không tự điền hoặc ghi đè tiền', (tester) async {
    await tester.pumpWidget(MaterialApp(home: app.EntryPage(
      store: FakeStore(), table: 'advance', month: '2026-12', routes: const [],
    )));
    final note = find.widgetWithText(TextFormField, 'Ghi chú');
    final amount = find.widgetWithText(TextFormField, 'Thành tiền (đ)');
    String amountText() => tester.widget<TextFormField>(amount).controller!.text;
    await tester.enterText(note, 'Ứng 5 triệu');
    await tester.pump();
    expect(amountText(), isEmpty);
    await tester.tap(find.text('Gợi ý từ ghi chú: 5.000.000 đ — Chạm để điền'));
    await tester.pump();
    expect(amountText(), '5000000');
    await tester.enterText(amount, '4500000');
    await tester.enterText(note, 'Ứng 7 triệu');
    await tester.pump();
    expect(amountText(), '4500000');
    await tester.enterText(amount, '');
    await tester.enterText(note, 'Ứng 5 triệu ngày 02/12/2026');
    await tester.pump();
    expect(find.textContaining('Ghi chú có nhiều số'), findsOneWidget);
    expect(find.textContaining('Gợi ý từ ghi chú:'), findsNothing);
  });

  testWidgets('dầu gợi ý theo lít và giá, cảnh báo mềm khi lệch hơn 1%', (tester) async {
    await tester.pumpWidget(MaterialApp(home: app.EntryPage(
      store: FakeStore(), table: 'fuel', month: '2026-12', routes: const [],
    )));
    final price = find.widgetWithText(TextFormField, 'Đơn giá dầu (đ/lít)');
    final liters = find.widgetWithText(TextFormField, 'Số lít thực đổ (không bắt buộc)');
    final amount = find.widgetWithText(TextFormField, 'Thành tiền (đ)');
    await tester.enterText(price, '21000');
    await tester.enterText(liters, '20');
    await tester.pump();
    await tester.ensureVisible(amount);
    await tester.pump();
    expect(tester.widget<TextFormField>(amount).controller!.text, isEmpty);
    await tester.tap(find.text('Gợi ý lít × đơn giá: 420.000 đ — Chạm để điền'));
    await tester.pump();
    expect(tester.widget<TextFormField>(amount).controller!.text, '420000');
    await tester.enterText(amount, '424200');
    await tester.pump();
    expect(find.textContaining('Số tiền lệch hơn 1%'), findsNothing);
    await tester.enterText(amount, '424201');
    await tester.pump();
    expect(find.textContaining('Số tiền lệch hơn 1%'), findsOneWidget);
  });

  testWidgets('khoản nhập nhanh trùng cần xác nhận trước khi lưu', (tester) async {
    final store = FakeStore()..similar = true;
    await tester.pumpWidget(MaterialApp(home: app.EntryPage(
      store: store, table: 'advance', month: '2026-12', routes: const [],
      suggestion: QuickEntrySuggestion(table: 'advance', source: 'ứng 5 triệu',
          date: '2026-12-01', values: const {'note': 'ứng 5 triệu', 'amount': 5000000}, warnings: const []),
    )));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Khoản tương tự đã tồn tại'), findsOneWidget);
    expect(store.saved, isEmpty);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(store.saved, isEmpty);
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vẫn lưu'));
    await tester.pumpAndSettle();
    expect(store.saved.single['amount'], 5000000);
  });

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

  test('nhận diện số tiền ứng dù ghi chú có thêm ngày và nội dung khác', () {
    final item = suggestQuickEntries(
      'Ứng 5 triệu, ngày 02/12/2026 đổ 5.4C',
      '2026-12',
    ).single;
    expect(item.table, 'advance');
    expect(item.values['amount'], 5000000);
  });

  test('chỉ gợi ý tiền từ ghi chú khi có đúng một số tiền rõ ràng', () {
    expect(moneySuggestionFromNote('Ứng 5 triệu'), 5000000);
    expect(moneySuggestionFromNote('Ứng 5 triệu ngày 02/12/2026'), isNull);
    expect(moneySuggestionFromNote('Ứng 1 triệu 2'), isNull);
    expect(moneySuggestionFromNote('Ứng 5'), isNull);
    expect(moneySuggestionFromNote('Ứng 0 đồng'), isNull);
    expect(moneySuggestionFromNote('Ứng 1.234 triệu'), isNull);
    expect(moneySuggestionFromNote('Ứng 1,5 triệu'), 1500000);
  });

  test('không lấy một phần của cách viết số còn mơ hồ', () {
    final amount = suggestQuickEntries('ứng 1 triệu 2', '2026-11').single;
    expect(amount.values['amount'], isNull);
    final price = suggestQuickEntries('bơm dầu giá 26 340 hết 420k', '2026-11').single;
    expect(price.values['price'], isNull);
  });
}
