import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data.dart' hide Row;
import 'data.dart' as storage show Row;
import 'period.dart';
import 'quick_entry.dart';
import 'report.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Sổ Xe 36H-062.07',
        debugShowCheckedModeBanner: false,
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff1e3a5f)), useMaterial3: true),
        home: FutureBuilder<Store>(
          future: Store.open(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Scaffold(body: Center(child: Text('Không mở được dữ liệu: ${snapshot.error}')));
            }
            if (!snapshot.hasData) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            return Home(store: snapshot.data!);
          },
        ),
      );
}

class Home extends StatefulWidget {
  const Home({super.key, required this.store});
  final Store store;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late String month;
  int tab = 0;
  ReportData? data;
  String? loadError;
  List<storage.Row> routes = [];
  int loadGeneration = 0;
  bool openingOutdated = false;
  String? openingClosedAt;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    month = '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
    load();
  }

  void selectMonth(DateTime value) {
    setState(() {
      month = '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}';
      data = null;
      loadError = null;
    });
    load();
  }

  Future<void> chooseMonth() async {
    final value = await showDatePicker(
      context: context,
      initialDate: DateTime.parse('$month-01'),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Chọn ngày bất kỳ trong tháng báo cáo',
    );
    if (value != null) selectMonth(value);
  }

  void error(Object e) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Có lỗi: $e')));
  }

  Future<void> load() async {
    final generation = ++loadGeneration;
    final targetMonth = month;
    try {
      final values = await Future.wait([
        widget.store.month('fuel', targetMonth),
        widget.store.month('advance', targetMonth),
        widget.store.month('repair', targetMonth),
        widget.store.month('trips', targetMonth),
        widget.store.routes(),
      ]);
      final opening = await widget.store.openingBalance(targetMonth);
      final closedAt = await widget.store.openingClosedAt(targetMonth);
      var outdated = false;
      if (opening != null) {
        final previous = previousMonth(targetMonth);
        final previousValues = await Future.wait([
          widget.store.month('fuel', previous),
          widget.store.month('advance', previous),
          widget.store.month('repair', previous),
          widget.store.month('trips', previous),
        ]);
        final previousOpening = await widget.store.openingBalance(previous);
        outdated = ReportData(previousValues[0], previousValues[1], previousValues[2], previousValues[3],
            opening: previousOpening).cash != opening;
      }
      if (!mounted || generation != loadGeneration) return;
      setState(() {
        loadError = null;
        data = ReportData(values[0], values[1], values[2], values[3], opening: opening);
        routes = values[4];
        openingOutdated = outdated;
        openingClosedAt = closedAt;
      });
    } catch (e) {
      if (mounted && generation == loadGeneration) {
        setState(() => loadError = e.toString());
      }
      error(e);
    }
  }

  Future<void> carryPreviousBalance() async {
    final targetMonth = month;
    final start = DateTime.parse('$targetMonth-01');
    final previous = DateTime(start.year, start.month - 1);
    final previousMonth = '${previous.year.toString().padLeft(4, '0')}-${previous.month.toString().padLeft(2, '0')}';
    await runAction(() async {
      final values = await Future.wait([
        widget.store.month('fuel', previousMonth),
        widget.store.month('advance', previousMonth),
        widget.store.month('repair', previousMonth),
        widget.store.month('trips', previousMonth),
      ]);
      final opening = await widget.store.openingBalance(previousMonth);
      if (!mounted || month != targetMonth) return;
      final balance = ReportData(values[0], values[1], values[2], values[3], opening: opening).cash;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Chuyển số dư tháng trước?'),
          content: Text('Quỹ tiền mặt tháng $previousMonth là ${money(balance)}. '
              'Dùng số này làm số dư đầu tháng $targetMonth? Đây là bản chốt; '
              'nếu sửa tháng trước, hãy chọn chuyển lại để cập nhật.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Chuyển số dư')),
          ],
        ),
      );
      if (confirmed == true && mounted && month == targetMonth) {
        await widget.store.setOpeningBalance(targetMonth, balance);
        await load();
      }
    });
  }

  Future<void> exportUntilDate(ReportData d) async {
    final first = DateTime.parse('$month-01');
    final last = DateTime(first.year, first.month + 1, 0);
    final now = DateTime.now();
    final initial = now.isBefore(first) || now.isAfter(last) ? last : now;
    final chosen = await showDatePicker(
      context: context, initialDate: initial, firstDate: first, lastDate: last,
      helpText: 'Báo cáo đến ngày',
    );
    if (chosen == null) return;
    final end = '${chosen.year.toString().padLeft(4, '0')}-${chosen.month.toString().padLeft(2, '0')}-${chosen.day.toString().padLeft(2, '0')}';
    List<storage.Row> until(List<storage.Row> rows) =>
        rows.where((row) => text(row, 'date').compareTo(end) <= 0).toList();
    final filtered = ReportData(until(d.fuel), until(d.advance), until(d.repair), until(d.trips), opening: d.opening);
    await runAction(() => sharePdf(month, filtered, endDate: end));
  }

  Future<void> runAction(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      error(e);
    }
  }

  Future<void> restoreBackup() async {
    await runAction(() async {
      final selected = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
      if (selected == null) return;
      final file = selected.files.single;
      final bytes = file.bytes ?? (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null) throw StateError('Không đọc được tệp đã chọn.');
      final tables = parseBackup(utf8.decode(bytes));
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Khôi phục dữ liệu?'),
          content: const Text('Toàn bộ dữ liệu hiện tại sẽ bị ghi đè bằng bản sao lưu. Hãy sao lưu dữ liệu hiện tại trước khi tiếp tục.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Khôi phục')),
          ],
        ),
      );
      if (confirmed != true) return;
      await widget.store.restore(tables);
      await load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã khôi phục dữ liệu.')));
    });
  }

  Future<void> clearSamples() async {
    await runAction(() async {
      final candidates = await widget.store.legacySampleCandidates();
      if (!mounted) return;
      final selected = <int>{};
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(builder: (context, update) => AlertDialog(
          title: const Text('Xóa dữ liệu mẫu?'),
          content: SizedBox(width: double.maxFinite, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Các bản ghi mẫu có đánh dấu và chưa sửa sẽ bị xóa, gồm cả tuyến mẫu.'),
              if (candidates.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('Các bản ghi dưới đây giống dữ liệu mẫu cũ nhưng không có dấu nhận diện. Chúng có thể là dữ liệu thật; chỉ tích những mục anh chắc chắn muốn xóa.'),
                for (var i = 0; i < candidates.length; i++)
                  CheckboxListTile(
                    value: selected.contains(i),
                    onChanged: (value) => update(() {
                      if (value == true) { selected.add(i); } else { selected.remove(i); }
                    }),
                    title: Text(switch (candidates[i].$1) {
                      'fuel' => 'Dầu', 'advance' => 'Tiền ứng', 'repair' => 'Sửa chữa',
                      'routes' => 'Tuyến mẫu', _ => 'Chuyến xe',
                    }),
                    subtitle: Text(candidates[i].$2.entries.where((e) => e.key != 'id' && e.value != null)
                        .map((e) => '${e.key}: ${e.value}').join(' • ')),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
              ],
            ],
          ))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Xóa mục đã xác nhận')),
          ],
        )),
      );
      if (confirmed != true) return;
      final count = await widget.store.clearSampleData([for (final index in selected) candidates[index]]);
      await load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã xóa $count bản ghi.')));
    });
  }

  Future<void> edit(String table, [storage.Row? row]) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => EntryPage(store: widget.store, table: table, month: month, row: row, routes: routes),
    ));
    if (changed == true) await load();
  }

  Future<void> remove(String table, storage.Row row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa dữ liệu?'),
        content: const Text('Không thể hoàn tác thao tác này.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Xóa')),
        ],
      ),
    );
    if (confirmed == true) {
      await runAction(() async {
        await widget.store.remove(table, number(row, 'id'));
        await load();
      });
    }
  }

  Widget recordList(String table, List<storage.Row> rows) => Column(children: [
        if (rows.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Chưa có dữ liệu.')),
        for (final row in rows)
          Card(child: ListTile(
            title: Text(table == 'routes' || table == 'trips'
                ? text(row, 'name')
                : '${dateLabel(text(row, 'date'))} ${text(row, 'note')}'),
            subtitle: Text(switch (table) {
              'fuel' => '${money(number(row, 'amount'))} • ${money(number(row, 'price'))}/lít${row['liters'] == null ? '' : ' • ${text(row, 'liters')} lít'}',
              'advance' || 'repair' => money(number(row, 'amount')),
              'trips' => '${dateLabel(text(row, 'date'))} • ${number(row, 'km')} km • Dầu ${money(fuelCost(row))} • Cố định ${money(fixedCost(row))}\nTổng ${money(fuelCost(row) + fixedCost(row))}',
              _ => '${row['km'] == null ? 'Chưa lưu km' : '${number(row, 'km')} km'} • Ăn ${money(number(row, 'meal'))} • Rửa ${money(number(row, 'wash'))} • Khác ${money(number(row, 'other'))}\n${number(row, 'ca')} CA • ${number(row, 'kd')} KD • Tổng ${money(fixedCost(row))}',
            }),
            onTap: () => edit(table, row),
            trailing: IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Xóa', onPressed: () => remove(table, row)),
          )),
        Align(alignment: Alignment.centerRight, child: TextButton.icon(
          onPressed: () => edit(table), icon: const Icon(Icons.add), label: const Text('Thêm mới'),
        )),
      ]);

  Widget section(String title, Widget child) => Card(
        child: Padding(padding: const EdgeInsets.all(12), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Text(title, style: Theme.of(context).textTheme.titleMedium), child],
        )),
      );

  Widget overview(ReportData d) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Card(child: Padding(padding: EdgeInsets.all(16), child: Text(
          'Công ty TNHH Vận tải Hải Oanh\nXe: 36H-062.07  •  Tài xế: Lê Linh\nDuyệt số: Anh Hải',
        ))),
        FilledButton.icon(
          onPressed: () async {
            await Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => QuickEntryPage(store: widget.store, month: month, routes: routes),
            ));
            if (mounted) await load();
          },
          icon: const Icon(Icons.edit_note), label: const Text('Nhập nhanh bằng chữ'),
        ),
        section('I. Dầu & ứng', Column(children: [
          summary('Công ty chuyển khoản cây xăng', d.companyFuel),
          summary('Tiền mặt ứng đi đường (A)', d.a),
        ])),
        section('II. Sửa chữa', summary('Tổng chi phí (B)', d.b)),
        section('III. Chuyến xe', Column(children: [
          summary('Tiền dầu định mức', d.oil),
          summary('Chi phí cố định', d.fixed),
          summary('Tổng chuyến (C)', d.c),
        ])),
        section('IV. Đối chiếu', Column(children: [
          if (d.opening != null) summary('Số dư đầu kỳ đã chuyển', d.opening!),
          if (openingClosedAt != null) Text('Thời điểm chốt: ${DateTime.parse(openingClosedAt!).toLocal()}'),
          if (openingOutdated) const Card(
            color: Color(0xffffe0b2),
            child: Padding(padding: EdgeInsets.all(12), child: Text('Dữ liệu tháng trước đã thay đổi sau khi chốt số dư — hãy kiểm tra hoặc chuyển lại số dư')),
          ),
          summary('1. Quỹ tiền mặt (đầu kỳ + A - B - chi cố định)', d.cash),
          summary('2. Đối chiếu tiền dầu${d.fuelBalance == 0 ? '' : ' — ${fuelBalanceStatus(d.fuelBalance)}'}', d.fuelBalance),
          const Text('Chưa tính lượng dầu tồn trong bình đầu/cuối kỳ'),
          TextButton(onPressed: carryPreviousBalance, child: const Text('Chọn chuyển số dư tháng trước')),
          if (d.opening != null) TextButton(
            onPressed: () => runAction(() async {
              await widget.store.setOpeningBalance(month, null);
              await load();
            }),
            child: const Text('Không chuyển số dư vào tháng này'),
          ),
        ])),
        FilledButton.icon(onPressed: () => runAction(() => sharePdf(month, d)),
            icon: const Icon(Icons.picture_as_pdf), label: const Text('Xuất PDF cả tháng & chia sẻ')),
        OutlinedButton.icon(onPressed: () => exportUntilDate(d),
            icon: const Icon(Icons.event), label: const Text('Xuất PDF đến ngày chọn')),
        OutlinedButton.icon(onPressed: () => runAction(() => shareBackup(widget.store)),
            icon: const Icon(Icons.backup), label: const Text('Sao lưu JSON')),
        OutlinedButton.icon(onPressed: restoreBackup,
            icon: const Icon(Icons.restore), label: const Text('Khôi phục JSON')),
        OutlinedButton.icon(onPressed: clearSamples,
            icon: const Icon(Icons.delete_sweep_outlined), label: const Text('Xóa dữ liệu mẫu')),
        OutlinedButton.icon(onPressed: () => runAction(() async {
          final ok = await launchUrl(Uri.parse('https://webgia.com/gia-xang-dau/petrolimex/'), mode: LaunchMode.externalApplication);
          if (!ok) throw Exception('Không mở được bảng giá dầu');
        }), icon: const Icon(Icons.open_in_new), label: const Text('Bảng giá dầu Petrolimex')),
      ]);

  Widget summary(String label, int amount) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [Expanded(child: Text(label)), Text(money(amount), style: const TextStyle(fontWeight: FontWeight.bold))]),
      );

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sổ Xe 36H-062.07'),
        actions: [TextButton(
          onPressed: chooseMonth,
          child: Text('${month.substring(5, 7)}/${month.substring(0, 4)}'),
        )],
      ),
      body: d == null ? Center(child: loadError == null
          ? const CircularProgressIndicator()
          : Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Không tải được dữ liệu: $loadError'),
              TextButton(onPressed: load, child: const Text('Thử lại')),
            ])) : ListView(
        padding: const EdgeInsets.all(12),
        children: [switch (tab) {
          0 => overview(d),
          1 => Column(children: [
            section('I.1. Dầu công ty chuyển khoản', recordList('fuel', d.fuel)),
            section('I.2. Tiền mặt ứng đi đường (A)', recordList('advance', d.advance)),
          ]),
          2 => section('II. Sửa chữa và chi phí khác (B)', recordList('repair', d.repair)),
          3 => section('III. Chuyến xe (C)', recordList('trips', d.trips)),
          _ => section('Chi phí cố định / tuyến mẫu', recordList('routes', routes)),
        }],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) => setState(() => tab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Tổng quan'),
          NavigationDestination(icon: Icon(Icons.local_gas_station_outlined), label: 'Dầu & Ứng'),
          NavigationDestination(icon: Icon(Icons.build_outlined), label: 'Sửa chữa'),
          NavigationDestination(icon: Icon(Icons.local_shipping_outlined), label: 'Chuyến xe'),
          NavigationDestination(icon: Icon(Icons.route_outlined), label: 'Tuyến mẫu'),
        ],
      ),
    );
  }
}

class QuickEntryPage extends StatefulWidget {
  const QuickEntryPage({super.key, required this.store, required this.month, required this.routes});
  final Store store;
  final String month;
  final List<storage.Row> routes;

  @override
  State<QuickEntryPage> createState() => _QuickEntryPageState();
}

class _QuickEntryPageState extends State<QuickEntryPage> {
  final input = TextEditingController();
  List<QuickEntrySuggestion> suggestions = [];
  final saved = <String>{};
  bool analyzed = false;
  bool hasSaved = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void analyze() {
    setState(() {
      suggestions = suggestQuickEntries(input.text, widget.month);
      analyzed = true;
    });
  }

  String label(String table) => switch (table) {
    'fuel' => 'Tiền dầu công ty trả',
    'advance' => 'Tiền ứng đi đường',
    'repair' => 'Sửa chữa / chi phí khác',
    _ => 'Chuyến vận chuyển',
  };

  String suggestionKey(int index, QuickEntrySuggestion item) => '$index\u0000${item.table}\u0000${item.date}\u0000${item.source}';

  Future<void> review(int index) async {
    final suggestion = suggestions[index];
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => EntryPage(
        store: widget.store,
        table: suggestion.table,
        month: widget.month,
        routes: widget.routes,
        suggestion: suggestion,
      ),
    ));
    if (changed == true && mounted) setState(() {
      saved.add(suggestionKey(index, suggestion));
      hasSaved = true;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Nhập nhanh bằng chữ')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Nhập các khoản bằng chữ. Ứng dụng chỉ gợi ý; anh cần kiểm tra và lưu từng khoản.'),
      const SizedBox(height: 12),
      TextField(
        controller: input,
        minLines: 4,
        maxLines: 8,
        onChanged: (_) => setState(() {
          analyzed = false;
          suggestions = [];
        }),
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          labelText: 'Nội dung ghi chép',
          hintText: 'Ví dụ: 11/11 bơm dầu 20 lít giá 21k hết 420k, vá lốp 200k, ứng 5 triệu',
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(onPressed: input.text.trim().isEmpty ? null : analyze, child: const Text('Phân tích để kiểm tra')),
      if (analyzed && suggestions.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text('Chưa nhận diện được khoản nào. Hãy nhập rõ loại khoản hoặc dùng mục nhập thông thường.'),
        ),
      if (analyzed && suggestions.isNotEmpty) ...[
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('Hãy đối chiếu toàn bộ câu gốc: phần mềm có thể bỏ sót hoặc hiểu sai. Mỗi khoản cần mở và xác nhận riêng.'),
        ),
        for (var i = 0; i < suggestions.length; i++)
          Card(child: ListTile(
            title: Text(label(suggestions[i].table)),
            subtitle: Text('${suggestions[i].source}\n${suggestions[i].warnings.join('\n')}'),
            isThreeLine: true,
            trailing: saved.contains(suggestionKey(i, suggestions[i]))
                ? const Text('Đã lưu ✓', style: TextStyle(color: Colors.green))
                : const Icon(Icons.chevron_right),
            onTap: saved.contains(suggestionKey(i, suggestions[i])) ? null : () => review(i),
          )),
      ],
      if (hasSaved)
        const Text('Đã có khoản được lưu từ trang này. Phân tích lại có thể tạo khoản trùng; hãy kiểm tra sổ.'),
    ]),
  );
}

class EntryPage extends StatefulWidget {
  const EntryPage({super.key, required this.store, required this.table, required this.month, required this.routes, this.row, this.suggestion});
  final Store store;
  final String table;
  final String month;
  final List<storage.Row> routes;
  final storage.Row? row;
  final QuickEntrySuggestion? suggestion;
  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  final form = GlobalKey<FormState>();
  final controllers = <String, TextEditingController>{};
  late String date;
  int? selectedRoute;
  bool saving = false;
  bool loadingPrice = false;
  int priceRequest = 0;
  String priceHint = '';
  bool confirmedSuggestion = false;

  bool get trip => widget.table == 'trips';
  bool get route => widget.table == 'routes';
  bool get fuel => widget.table == 'fuel';
  bool get costs => trip || route;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    date = widget.row != null ? text(widget.row!, 'date')
        : widget.suggestion?.date ?? (today.startsWith(widget.month) ? today : '${widget.month}-01');
    for (final key in ['name', 'note', 'amount', 'price', 'liters', 'km', 'meal', 'wash', 'other', 'ca', 'kd']) {
      final value = widget.row?[key] ?? widget.suggestion?.values[key];
      controllers[key] = TextEditingController(
        text: value?.toString() ?? (key == 'wash' && costs ? '200000' : ''),
      );
    }
    if (trip && widget.row == null && widget.suggestion?.values['price'] == null) updatePrice();
  }

  @override
  void dispose() {
    for (final c in controllers.values) { c.dispose(); }
    super.dispose();
  }

  Future<void> updatePrice() async {
    final request = ++priceRequest;
    setState(() { loadingPrice = true; priceHint = 'Đang tìm giá dầu trước ngày chạy...'; });
    try {
      final price = await widget.store.previousPrice(date);
      if (!mounted || request != priceRequest) return;
      setState(() {
        controllers['price']!.text = price?.toString() ?? '';
        priceHint = price == null ? 'Chưa có lần đổ trước ngày chạy: bắt buộc nhập giá tay.' : 'Giá lần đổ gần nhất trước ngày chạy; có thể sửa tay.';
        loadingPrice = false;
      });
    } catch (e) {
      if (!mounted || request != priceRequest) return;
      setState(() { loadingPrice = false; priceHint = 'Không tra được giá, hãy nhập tay.'; });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi tra giá dầu: $e')));
    }
  }

  Future<void> chooseDate() async {
    final value = await showDatePicker(
      context: context, initialDate: DateTime.parse(date),
      firstDate: DateTime(2000), lastDate: DateTime(2100, 12, 31),
    );
    if (value != null) {
      final next = value.toIso8601String().substring(0, 10);
      if (next != date) {
        setState(() => date = next);
        if (trip) await updatePrice();
      }
    }
  }

  Widget field(String key, String label, {bool numeric = false, bool positive = false, bool required = true}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controllers[key],
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            helperText: {'amount', 'price', 'meal', 'wash', 'other'}.contains(key)
                && int.tryParse(controllers[key]!.text.trim()) != null
                ? money(int.parse(controllers[key]!.text.trim())) : null,
          ),
          readOnly: key == 'price' && trip && loadingPrice,
          keyboardType: numeric
              ? TextInputType.numberWithOptions(decimal: key == 'liters')
              : TextInputType.text,
          textInputAction: TextInputAction.next,
          onFieldSubmitted: (_) => FocusScope.of(context).nextFocus(),
          onChanged: (_) => setState(() {}),
          validator: (value) {
            final s = value?.trim() ?? '';
            if (!required && s.isEmpty) return null;
            if (s.isEmpty) return 'Vui lòng nhập $label';
            if (numeric) {
              if (key == 'liters') {
                final n = double.tryParse(s.replaceAll(',', '.'));
                if (n == null || !n.isFinite || n <= 0) return 'Nhập số lít lớn hơn 0';
                return null;
              }
              final n = int.tryParse(s);
              if (n == null || n < 0 || (positive && n == 0)) return positive ? 'Nhập số nguyên lớn hơn 0' : 'Nhập số nguyên không âm';
            }
            return null;
          },
        ),
      );

  Future<void> save() async {
    if (loadingPrice || saving || !form.currentState!.validate()) return;
    if (widget.suggestion != null && !confirmedSuggestion) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Hãy xác nhận ngày và thông tin trước khi lưu.')));
      return;
    }
    final values = <String, Object?>{};
    if (!route) values['date'] = date;
    final keys = switch (widget.table) {
      'fuel' => ['note', 'price', 'liters', 'amount'],
      'advance' || 'repair' => ['note', 'amount'],
      'trips' => ['name', 'km', 'price', 'meal', 'wash', 'other', 'ca', 'kd'],
      _ => ['name', 'km', 'meal', 'wash', 'other', 'ca', 'kd'],
    };
    for (final key in keys) {
      final value = controllers[key]!.text.trim();
      values[key] = key == 'name' || key == 'note' ? value
          : (key == 'km' && route || key == 'liters') && value.isEmpty ? null
          : key == 'liters' ? double.parse(value.replaceAll(',', '.'))
          : int.parse(value);
    }
    setState(() => saving = true);
    try {
      if (widget.suggestion != null && await widget.store.hasSimilar(widget.table, values)) {
        if (!mounted) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Khoản tương tự đã tồn tại trong sổ, vẫn muốn lưu?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Vẫn lưu')),
            ],
          ),
        );
        if (confirmed != true) {
          if (mounted) setState(() => saving = false);
          return;
        }
      }
      await widget.store.save(widget.table, values, widget.row == null ? null : number(widget.row!, 'id'));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không lưu được: $e')));
      }
    }
  }

  Widget amountHelp() {
    final note = controllers['note']!.text;
    final amount = int.tryParse(controllers['amount']!.text.trim());
    final noteAmount = moneySuggestionFromNote(note);
    final numbers = RegExp(r'\d+(?:[.,]\d+)*').allMatches(note).length;
    final liters = double.tryParse(controllers['liters']!.text.trim().replaceAll(',', '.'));
    final price = int.tryParse(controllers['price']!.text.trim());
    final product = fuel && liters != null && liters.isFinite && liters > 0 && price != null && price > 0
        ? liters * price : null;
    final estimate = product != null && product.isFinite && product < 9223372036854775807
        ? product.round() : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (controllers['amount']!.text.isEmpty && noteAmount != null)
        ActionChip(label: Text('Gợi ý từ ghi chú: ${money(noteAmount)} — Chạm để điền'),
          onPressed: () => setState(() => controllers['amount']!.text = noteAmount.toString())),
      if (controllers['amount']!.text.isEmpty && numbers >= 2)
        const Text('Ghi chú có nhiều số; hãy dùng màn hình Nhập nhanh để kiểm tra.'),
      if (controllers['amount']!.text.isEmpty && estimate != null)
        ActionChip(label: Text('Gợi ý lít × đơn giá: ${money(estimate)} — Chạm để điền'),
          onPressed: () => setState(() => controllers['amount']!.text = estimate.toString())),
      if (amount != null && estimate != null && estimate > 0 && (amount - estimate).abs() / estimate > 0.01)
        const Text('Số tiền lệch hơn 1% so với số lít × đơn giá; hãy kiểm tra chứng từ.',
            style: TextStyle(color: Colors.deepOrange)),
    ]);
  }

  void applyRoute(int? id) {
    setState(() {
      selectedRoute = id;
      if (id == null) {
        for (final key in ['name', 'meal', 'other', 'ca', 'kd']) {
          controllers[key]!.clear();
        }
        controllers['wash']!.text = '200000';
        return;
      }
      final row = widget.routes.firstWhere((r) => number(r, 'id') == id);
      for (final key in ['name', 'meal', 'wash', 'other', 'ca', 'kd']) {
        controllers[key]!.text = text(row, key);
      }
      controllers['km']!.text = text(row, 'km');
    });
  }

  Widget tripEstimate() {
    final values = <String, Object?>{};
    for (final key in ['km', 'price', 'meal', 'wash', 'other', 'ca', 'kd']) {
      final value = int.tryParse(controllers[key]!.text.trim());
      if (value == null || value < 0 || ((key == 'km' || key == 'price') && value == 0)) {
        return const Text('Nhập đủ km, giá dầu và chi phí để xem tổng chuyến.');
      }
      values[key] = value;
    }
    return Card(child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Tiền dầu định mức: ${money(fuelCost(values))}'),
        Text('Chi phí cố định: ${money(fixedCost(values))}'),
        Text('Tổng chuyến: ${money(fuelCost(values) + fixedCost(values))}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.table) {
      'fuel' => 'Dầu công ty chuyển khoản',
      'advance' => 'Tiền mặt ứng đi đường',
      'repair' => 'Sửa chữa và chi phí khác',
      'trips' => 'Chuyến xe',
      _ => 'Tuyến mẫu',
    };
    return Scaffold(
      appBar: AppBar(title: Text('${widget.row == null ? 'Thêm' : 'Sửa'} $title')),
      body: Form(key: form, child: ListView(padding: const EdgeInsets.all(16), children: [
        if (!route) ListTile(
          contentPadding: EdgeInsets.zero, title: const Text('Ngày'),
          subtitle: Text(date), trailing: const Icon(Icons.calendar_today), onTap: chooseDate,
        ),
        if (trip) ...[
          DropdownButtonFormField<int>(
            value: selectedRoute,
            decoration: const InputDecoration(labelText: 'Tuyến mẫu (không bắt buộc)', border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem<int>(value: null, child: Text('Tuyến mới / nhập tay')),
              for (final row in widget.routes)
                DropdownMenuItem(value: number(row, 'id'), child: Text(text(row, 'name'), overflow: TextOverflow.ellipsis)),
            ],
            isExpanded: true,
            onChanged: applyRoute,
          ),
          const SizedBox(height: 12),
        ],
        if (costs) field('name', 'Tên tuyến'),
        if (!costs) field('note', 'Ghi chú', required: widget.table == 'repair'),
        if (trip) field('km', 'Tổng km', numeric: true, positive: true),
        if (route) field('km', 'Km thường dùng (không bắt buộc)', numeric: true, positive: true, required: false),
        if (fuel || trip) field('price', 'Đơn giá dầu (đ/lít)', numeric: true, positive: true),
        if (fuel) field('liters', 'Số lít thực đổ (không bắt buộc)', numeric: true, required: false),
        if (trip && priceHint.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(priceHint)),
        if (!costs) field('amount', 'Thành tiền (đ)', numeric: true, positive: true),
        if (!costs) amountHelp(),
        if (costs) ...[
          field('meal', 'Tiền ăn (đ)', numeric: true),
          field('wash', 'Rửa xe (đ)', numeric: true),
          field('other', 'Chi phí khác: tắm heo / lấy nước (đ)', numeric: true),
          field('ca', 'Số trạm CA (200.000 đ/trạm)', numeric: true),
          field('kd', 'Số trạm KD (50.000 đ/trạm)', numeric: true),
        ],
        if (trip) tripEstimate(),
        if (widget.table == 'repair') const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text('Chỉ ghi sửa chữa, phụ tùng, bơm mỡ/tẩy xe, cơm trại; không ghi tiền đổ dầu.'),
        ),
        if (widget.suggestion != null) CheckboxListTile(
          value: confirmedSuggestion,
          onChanged: (value) => setState(() => confirmedSuggestion = value ?? false),
          title: Text(fuel
              ? 'Tôi đã kiểm tra ngày, số tiền và xác nhận công ty trả tiền dầu'
              : 'Tôi đã kiểm tra ngày và thông tin của khoản này'),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        FilledButton(onPressed: saving || loadingPrice ? null : save, child: const Text('Lưu')),
      ])),
    );
  }
}
