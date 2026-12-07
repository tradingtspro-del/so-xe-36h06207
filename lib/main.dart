import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data.dart' hide Row;
import 'data.dart' as storage show Row;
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
  String month = '2026-11';
  int tab = 0;
  ReportData? data;
  String? loadError;
  List<storage.Row> routes = [];
  int loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  void error(Object e) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Có lỗi: $e')));
  }

  Future<void> load() async {
    final generation = ++loadGeneration;
    try {
      final values = await Future.wait([
        widget.store.month('fuel', month),
        widget.store.month('advance', month),
        widget.store.month('repair', month),
        widget.store.month('trips', month),
        widget.store.routes(),
      ]);
      if (!mounted || generation != loadGeneration) return;
      setState(() {
        loadError = null;
        data = ReportData(values[0], values[1], values[2], values[3]);
        routes = values[4];
      });
    } catch (e) {
      if (mounted && generation == loadGeneration) {
        setState(() => loadError = e.toString());
      }
      error(e);
    }
  }

  Future<void> runAction(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      error(e);
    }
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
              'fuel' => '${money(number(row, 'amount'))} • ${money(number(row, 'price'))}/lít',
              'advance' || 'repair' => money(number(row, 'amount')),
              'trips' => '${dateLabel(text(row, 'date'))} • ${number(row, 'km')} km • Dầu ${money(fuelCost(row))} • Cố định ${money(fixedCost(row))}\nTổng ${money(fuelCost(row) + fixedCost(row))}',
              _ => 'Ăn ${money(number(row, 'meal'))} • Rửa ${money(number(row, 'wash'))} • Khác ${money(number(row, 'other'))}\n${number(row, 'ca')} CA • ${number(row, 'kd')} KD • Tổng ${money(fixedCost(row))}',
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
          summary('1. Quỹ tiền mặt (A - B - chi cố định)', d.cash),
          summary('2. Đối chiếu tiền dầu', d.fuelBalance),
        ])),
        FilledButton.icon(onPressed: () => runAction(() => sharePdf(month, d)),
            icon: const Icon(Icons.picture_as_pdf), label: const Text('Xuất PDF A4 & chia sẻ Zalo')),
        OutlinedButton.icon(onPressed: () => runAction(() => shareBackup(widget.store)),
            icon: const Icon(Icons.backup), label: const Text('Sao lưu JSON')),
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
        actions: [DropdownButton<String>(
          value: month,
          underline: const SizedBox.shrink(),
          items: const [
            DropdownMenuItem(value: '2026-10', child: Text('10/2026')),
            DropdownMenuItem(value: '2026-11', child: Text('11/2026')),
            DropdownMenuItem(value: '2026-12', child: Text('12/2026')),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() { month = value; data = null; loadError = null; });
              load();
            }
          },
        ), const SizedBox(width: 8)],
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
          _ => section('Tuyến mẫu', recordList('routes', routes)),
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

class EntryPage extends StatefulWidget {
  const EntryPage({super.key, required this.store, required this.table, required this.month, required this.routes, this.row});
  final Store store;
  final String table;
  final String month;
  final List<storage.Row> routes;
  final storage.Row? row;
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

  bool get trip => widget.table == 'trips';
  bool get route => widget.table == 'routes';
  bool get fuel => widget.table == 'fuel';
  bool get costs => trip || route;

  @override
  void initState() {
    super.initState();
    date = widget.row == null ? '${widget.month}-01' : text(widget.row!, 'date');
    for (final key in ['name', 'note', 'amount', 'price', 'km', 'meal', 'wash', 'other', 'ca', 'kd']) {
      final value = widget.row?[key];
      controllers[key] = TextEditingController(
        text: value?.toString() ?? (key == 'wash' && costs ? '200000' : ''),
      );
    }
    if (trip && widget.row == null) updatePrice();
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
      firstDate: DateTime(2026, 10, 1), lastDate: DateTime(2026, 12, 31),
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
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          readOnly: key == 'price' && trip && loadingPrice,
          keyboardType: numeric ? TextInputType.number : TextInputType.text,
          validator: (value) {
            final s = value?.trim() ?? '';
            if (!required && s.isEmpty) return null;
            if (s.isEmpty) return 'Vui lòng nhập $label';
            if (numeric) {
              final n = int.tryParse(s);
              if (n == null || n < 0 || (positive && n == 0)) return positive ? 'Nhập số nguyên lớn hơn 0' : 'Nhập số nguyên không âm';
              if (key == 'wash' && n != 200000) return 'Rửa xe là 200.000 đ/chuyến';
            }
            return null;
          },
        ),
      );

  Future<void> save() async {
    if (loadingPrice || saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    final values = <String, Object?>{};
    if (!route) values['date'] = date;
    final keys = switch (widget.table) {
      'fuel' => ['note', 'price', 'amount'],
      'advance' || 'repair' => ['note', 'amount'],
      'trips' => ['name', 'km', 'price', 'meal', 'wash', 'other', 'ca', 'kd'],
      _ => ['name', 'meal', 'wash', 'other', 'ca', 'kd'],
    };
    for (final key in keys) {
      final value = controllers[key]!.text.trim();
      values[key] = key == 'name' || key == 'note' ? value : int.parse(value);
    }
    try {
      await widget.store.save(widget.table, values, widget.row == null ? null : number(widget.row!, 'id'));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không lưu được: $e')));
      }
    }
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
    });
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
        if (fuel || trip) field('price', 'Đơn giá dầu (đ/lít)', numeric: true, positive: true),
        if (trip && priceHint.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(priceHint)),
        if (!costs) field('amount', 'Thành tiền (đ)', numeric: true, positive: true),
        if (costs) ...[
          field('meal', 'Tiền ăn (đ)', numeric: true),
          field('wash', 'Rửa xe (đ)', numeric: true),
          field('other', 'Chi phí khác: tắm heo / lấy nước (đ)', numeric: true),
          field('ca', 'Số trạm CA (200.000 đ/trạm)', numeric: true),
          field('kd', 'Số trạm KD (50.000 đ/trạm)', numeric: true),
        ],
        if (widget.table == 'repair') const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text('Chỉ ghi sửa chữa, phụ tùng, bơm mỡ/tẩy xe, cơm trại; không ghi tiền đổ dầu.'),
        ),
        FilledButton(onPressed: saving || loadingPrice ? null : save, child: const Text('Lưu')),
      ])),
    );
  }
}
