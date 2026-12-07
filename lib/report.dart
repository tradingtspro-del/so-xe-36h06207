import 'dart:convert';
import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'data.dart';

String money(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '${buffer.toString()} đ';
}

String dateLabel(String date) => '${date.substring(8, 10)}/${date.substring(5, 7)}';

String fuelBalanceStatus(int amount) => amount > 0
    ? 'Dư định mức (tiết kiệm hơn định mức)'
    : amount < 0 ? 'Đổ vượt định mức' : '';

class ReportData {
  const ReportData(this.fuel, this.advance, this.repair, this.trips, {this.opening});
  final List<Row> fuel;
  final List<Row> advance;
  final List<Row> repair;
  final List<Row> trips;
  final int? opening;

  int get companyFuel => sumRows(fuel, (r) => number(r, 'amount'));
  int get a => sumRows(advance, (r) => number(r, 'amount'));
  int get b => sumRows(repair, (r) => number(r, 'amount'));
  int get fixed => sumRows(trips, fixedCost);
  int get oil => sumRows(trips, fuelCost);
  int get c => fixed + oil;
  int get cash => (opening ?? 0) + a - b - fixed;
  int get fuelBalance => oil - companyFuel;
}

Future<void> shareBackup(Store store) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/so-xe-36h06207-backup.json');
  await file.writeAsString(const JsonEncoder.withIndent('  ').convert(await store.backup()));
  await Share.shareXFiles([XFile(file.path)], text: 'Sao lưu Sổ Xe 36H-062.07');
}

Future<void> sharePdf(String month, ReportData data, {String? endDate}) async {
  final regular = pw.Font.ttf(await rootBundle.load('google_fonts/Roboto-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('google_fonts/Roboto-Bold.ttf'));
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
  pw.Widget line(String label, int amount, {bool strong = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 0.6),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Text(label.replaceAll('→', '-').replaceAll('⇄', '-'))),
          pw.SizedBox(width: 95, child: pw.Text(money(amount),
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal))),
        ]),
      );
  pw.Widget heading(String title) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 3, bottom: 1),
        child: pw.Text(title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
      );
  String note(Row r) => text(r, 'note').isEmpty ? '' : ' - ${text(r, 'note')}';
  final children = <pw.Widget>[
    heading('I. CÁC KHOẢN TIỀN CÔNG TY ỨNG & THANH TOÁN'),
    pw.Text('I.1. Công ty chuyển khoản cây xăng', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
    for (final r in data.fuel) line(
      '${dateLabel(text(r, 'date'))}${note(r)} (${money(number(r, 'price'))}/lít${r['liters'] == null ? '' : ', ${text(r, 'liters')} lít'})',
      number(r, 'amount'),
    ),
    line('Tổng tiền đổ dầu công ty', data.companyFuel, strong: true),
    pw.Text('I.2. Tiền mặt ứng đi đường', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
    for (final r in data.advance) line('${dateLabel(text(r, 'date'))}${note(r)}', number(r, 'amount')),
    line('Tổng tiền ứng (A)', data.a, strong: true),
    line('TỔNG CỘNG TIỀN CÔNG TY ỨNG & THANH TOÁN', data.companyFuel + data.a, strong: true),
    heading('II. CHI PHÍ SỬA CHỮA, BẢO DƯỠNG & CƠM THÁNG'),
    for (final r in data.repair) line('${dateLabel(text(r, 'date'))}${note(r)}', number(r, 'amount')),
    line('Tổng mục II (B)', data.b, strong: true),
    heading('III. CHI PHÍ VẬN CHUYỂN THEO CHUYẾN'),
    for (final r in data.trips) ...[
      pw.Text('${dateLabel(text(r, 'date'))} - ${text(r, 'name').replaceAll('→', '-').replaceAll('⇄', '-')} (${number(r, 'km')} km)',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
      line('  • Tiền dầu', fuelCost(r)),
      line('  • Ăn, rửa xe, chi phí khác', number(r, 'meal') + number(r, 'wash') + number(r, 'other')),
      line('  • Trạm CA (${number(r, 'ca')}) và KD (${number(r, 'kd')})',
          number(r, 'ca') * 200000 + number(r, 'kd') * 50000),
      line('  Tổng cộng chuyến', fuelCost(r) + fixedCost(r), strong: true),
    ],
    line('Tổng tất cả các chuyến (C)', data.c, strong: true),
    heading('IV. CÂN ĐỐI QUỸ TIỀN MẶT & ĐỐI CHIẾU TIỀN DẦU'),
    if (data.opening != null) line('Số dư đầu kỳ đã chọn chuyển sang', data.opening!),
    line('1. Quỹ tiền mặt (đầu kỳ + A - B - chi cố định)', data.cash, strong: true),
    line('2. Đối chiếu tiền dầu (dầu chuyến - công ty CK)${data.fuelBalance == 0 ? '' : ' — ${fuelBalanceStatus(data.fuelBalance)}'}', data.fuelBalance, strong: true),
    pw.Text('Chưa tính lượng dầu tồn trong bình đầu/cuối kỳ'),
    pw.SizedBox(height: 8),
    pw.Row(children: [
      for (final signature in [('TÀI XẾ', 'Lê Linh'), ('DUYỆT SỐ', 'Anh Hải')])
        pw.Expanded(child: pw.Container(
          height: 52,
          decoration: pw.BoxDecoration(border: pw.Border.all()),
          child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text(signature.$1, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            pw.Text(signature.$2),
          ]),
        )),
    ]),
  ];
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(24),
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    header: (context) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text('CÔNG TY TNHH VẬN TẢI HẢI OANH', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
        pw.Text('BÁO CÁO THU CHI & TẠM ỨNG XE 36H-062.07 - KỲ $month',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
        pw.Text('Tài xế: Lê Linh  |  Duyệt số: Anh Hải${endDate == null ? '' : '  |  Đến ngày ${dateLabel(endDate)}'}',
            style: const pw.TextStyle(fontSize: 8)),
        pw.SizedBox(height: 4),
      ],
    ),
    footer: (context) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text('Trang ${context.pageNumber}/${context.pagesCount}', style: const pw.TextStyle(fontSize: 8)),
    ),
    build: (context) => children,
  ));
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/so-xe-$month.pdf');
  await file.writeAsBytes(await doc.save());
  await Share.shareXFiles([XFile(file.path)], text: 'Sổ Xe 36H-062.07 - $month');
}
