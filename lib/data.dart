import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'period.dart';

typedef Row = Map<String, Object?>;

int number(Row row, String key) => (row[key] as num?)?.toInt() ?? 0;
String text(Row row, String key) => row[key]?.toString() ?? '';
int fixedCost(Row row) =>
    number(row, 'meal') +
    number(row, 'wash') +
    number(row, 'other') +
    number(row, 'ca') * 200000 +
    number(row, 'kd') * 50000;
int fuelCost(Row row) =>
    (number(row, 'km') * 275 * number(row, 'price') / 1000).round();
int sumRows(List<Row> rows, int Function(Row) value) =>
    rows.fold(0, (total, row) => total + value(row));

List<(String, Row)> sampleData() {
  final records = <(String, Row)>[];
  final ids = <String, int>{};
  void add(String table, Row values) {
    final id = (ids[table] ?? 0) + 1;
    ids[table] = id;
    records.add((table, {'id': id, ...values}));
  }
  Row route(String name, int meal, int other, int ca, int kd) => {
    'name': name, 'meal': meal, 'wash': 200000, 'other': other, 'ca': ca, 'kd': kd,
  };
  final routes = [
    route('Lộc Nam Tiến → Trại Nguyễn Văn - Quảng Ngãi', 1200000, 150000, 13, 2),
    route('Lộc Nam Tiến ⇄ Lê Văn Mạnh', 200000, 0, 4, 1),
    route('Lộc Nam Tiến → Vương Trung Chiến → Lộc Nam Tiến', 200000, 0, 4, 1),
    route('Đăk Ơ → Vũ Văn Hoà → Trại Lộc Nam Tiến', 200000, 0, 0, 1),
  ];
  for (final row in routes) { add('routes', {...row, 'km': null}); }
  for (final row in [
    {'date': '2026-11-05', 'note': 'CN PLX Đắk Nông CH 85', 'price': 29440, 'amount': 7560104},
    {'date': '2026-11-13', 'note': '', 'price': 27350, 'amount': 6583282},
    {'date': '2026-11-17', 'note': '', 'price': 26820, 'amount': 7450000},
    {'date': '2026-11-19', 'note': '', 'price': 26340, 'amount': 7360000},
  ]) { add('fuel', {...row, 'liters': null}); }
  for (final date in ['2026-11-05', '2026-11-13', '2026-11-19']) {
    add('advance', {'date': date, 'note': '', 'amount': 5000000});
  }
  for (final row in [
    {'date': '2026-11-01', 'note': 'Dây cáp lock cửa', 'amount': 300000},
    {'date': '2026-11-06', 'note': 'Khiển ben không dây', 'amount': 1000000},
    {'date': '2026-11-06', 'note': 'Bơm mỡ & tẩy xe', 'amount': 500000},
    {'date': '2026-11-06', 'note': 'Cơm trại tháng 11', 'amount': 1000000},
  ]) { add('repair', row); }
  void trip(String date, String name, int km, int price, Row costs) {
    add('trips', {...costs, 'date': date, 'name': name, 'km': km, 'price': price});
  }
  trip('2026-11-02', text(routes[1], 'name'), 340, 30840, routes[1]);
  trip('2026-11-05', 'Lộc Nam Tiến → Trại Lê Văn Mạnh → Đăk Ơ', 250, 30840, routes[1]);
  trip('2026-11-07', text(routes[3], 'name'), 293, 29260, routes[3]);
  trip('2026-11-09', 'Lộc Nam Tiến → Lê Văn Mạnh → Trại Lộc Nam Tiến', 343, 29440, routes[1]);
  trip('2026-11-13', text(routes[2], 'name'), 422, 29440, routes[2]);
  trip('2026-11-16', text(routes[0], 'name'), 980, 27350, routes[0]);
  trip('2026-11-19', 'Lộc Nam Tiến → Trại Nguyễn Văn Quảng Ngãi → Trại Đăk Ơ', 1110, 26820, routes[0]);
  return records;
}

const backupTables = <String, String>{
  'fuel_fills': 'fuel',
  'cash_advances': 'advance',
  'maintenance_expenses': 'repair',
  'route_templates': 'routes',
  'trip_records': 'trips',
  'period_balances': 'monthly_opening',
};

const _columns = <String, Set<String>>{
  'fuel': {'id', 'date', 'note', 'price', 'amount', 'liters'},
  'advance': {'id', 'date', 'note', 'amount'},
  'repair': {'id', 'date', 'note', 'amount'},
  'routes': {'id', 'name', 'km', 'meal', 'wash', 'other', 'ca', 'kd'},
  'trips': {'id', 'date', 'name', 'km', 'price', 'meal', 'wash', 'other', 'ca', 'kd'},
  'monthly_opening': {'month', 'amount', 'closed_at'},
};

bool matchesSample(String table, Row row, Row sample) =>
    _columns[table]!.every((key) => row[key] == sample[key]);

Map<String, List<Row>> parseBackup(String contents) {
  final decoded = jsonDecode(contents);
  if (decoded is! Map || decoded['format'] != 'so-xe-36h06207' ||
      decoded['version'] != 2) {
    throw const FormatException('Tệp không phải bản sao lưu Sổ Xe phiên bản 2.');
  }
  final result = <String, List<Row>>{};
  for (final entry in backupTables.entries) {
    final oldKey = entry.value;
    if (decoded.containsKey(entry.key) && decoded.containsKey(oldKey)) {
      throw FormatException('Bảng ${entry.key} bị trùng.');
    }
    final source = decoded[entry.key] ?? decoded[oldKey];
    if (source == null && oldKey == 'monthly_opening' &&
        !decoded.containsKey(entry.key) && !decoded.containsKey(oldKey)) {
      result[oldKey] = [];
      continue;
    }
    if (source is! List) throw FormatException('Thiếu hoặc sai bảng ${entry.key}.');
    final rows = <Row>[];
    final identifiers = <Object>{};
    for (final item in source) {
      if (item is! Map || item.keys.any((key) => key is! String || !_columns[oldKey]!.contains(key))) {
        throw FormatException('Cột không hợp lệ trong ${entry.key}.');
      }
      final row = Map<String, Object?>.from(item);
      final optional = oldKey == 'fuel' ? {'liters'}
          : oldKey == 'routes' ? {'km'}
          : oldKey == 'monthly_opening' ? {'closed_at'} : <String>{};
      for (final key in _columns[oldKey]!) {
        final value = row[key];
        if (value == null && optional.contains(key)) continue;
        if (value == null) throw FormatException('Thiếu $key trong ${entry.key}.');
        if (key == 'date' || key == 'month') {
          final pattern = key == 'date' ? RegExp(r'^\d{4}-\d{2}-\d{2}$') : RegExp(r'^\d{4}-\d{2}$');
          if (value is! String || !pattern.hasMatch(value)) throw FormatException('$key không hợp lệ.');
          final fullDate = key == 'month' ? '$value-01' : value;
          final parsed = DateTime.tryParse(fullDate);
          if (parsed == null || parsed.toIso8601String().substring(0, 10) != fullDate) {
            throw FormatException('$key không hợp lệ.');
          }
        } else if (key == 'name' || key == 'note' || key == 'closed_at') {
          if (value is! String || (key == 'closed_at' && DateTime.tryParse(value) == null)) {
            throw FormatException('$key không hợp lệ.');
          }
        } else if (key == 'liters') {
          if (value is! num || !value.isFinite || value <= 0) throw const FormatException('Số lít không hợp lệ.');
        } else if (value is! int || (key != 'amount' || oldKey != 'monthly_opening') && value < 0 ||
            (key == 'id' && value == 0)) {
          throw FormatException('$key không hợp lệ.');
        }
      }
      final id = row[oldKey == 'monthly_opening' ? 'month' : 'id']!;
      if (!identifiers.add(id)) throw FormatException('Bản ghi bị trùng trong ${entry.key}.');
      rows.add(row);
    }
    result[oldKey] = rows;
  }
  final samples = decoded['sample_records'];
  if (samples != null) {
    if (samples is! List) throw const FormatException('Dấu dữ liệu mẫu không hợp lệ.');
    final marks = <Row>[];
    final seen = <String>{};
    for (final item in samples) {
      if (item is! Map || item.length != 2 || item['table_name'] is! String || item['row_id'] is! int) {
        throw const FormatException('Dấu dữ liệu mẫu không hợp lệ.');
      }
      final table = item['table_name'] as String;
      final id = item['row_id'] as int;
      if (table == 'monthly_opening' || !result.containsKey(table) ||
          !result[table]!.any((row) => row['id'] == id) || !seen.add('$table:$id')) {
        throw const FormatException('Dấu dữ liệu mẫu không hợp lệ.');
      }
      marks.add({'table_name': table, 'row_id': id});
    }
    result['sample_records'] = marks;
  }
  return result;
}

class Store {
  Store._(this.db);
  final Database db;

  static Future<Store> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'so_xe_36h06207.db'),
      version: 5,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE routes ADD COLUMN km INTEGER');
        }
        if (oldVersion < 3) {
          await db.execute('CREATE TABLE monthly_opening (month TEXT PRIMARY KEY, amount INTEGER NOT NULL)');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE fuel ADD COLUMN liters REAL');
        }
        if (oldVersion < 5) {
          await db.execute('ALTER TABLE monthly_opening ADD COLUMN closed_at TEXT');
          await db.execute('CREATE TABLE sample_records (table_name TEXT NOT NULL, row_id INTEGER NOT NULL, PRIMARY KEY (table_name, row_id))');
        }
      },
      onCreate: (db, version) async {
        await db.execute('CREATE TABLE fuel (id INTEGER PRIMARY KEY, date TEXT NOT NULL, note TEXT NOT NULL, price INTEGER NOT NULL, amount INTEGER NOT NULL, liters REAL)');
        await db.execute('CREATE TABLE advance (id INTEGER PRIMARY KEY, date TEXT NOT NULL, note TEXT NOT NULL, amount INTEGER NOT NULL)');
        await db.execute('CREATE TABLE repair (id INTEGER PRIMARY KEY, date TEXT NOT NULL, note TEXT NOT NULL, amount INTEGER NOT NULL)');
        await db.execute('CREATE TABLE routes (id INTEGER PRIMARY KEY, name TEXT NOT NULL, meal INTEGER NOT NULL, wash INTEGER NOT NULL, other INTEGER NOT NULL, ca INTEGER NOT NULL, kd INTEGER NOT NULL, km INTEGER)');
        await db.execute('CREATE TABLE trips (id INTEGER PRIMARY KEY, date TEXT NOT NULL, name TEXT NOT NULL, km INTEGER NOT NULL, price INTEGER NOT NULL, meal INTEGER NOT NULL, wash INTEGER NOT NULL, other INTEGER NOT NULL, ca INTEGER NOT NULL, kd INTEGER NOT NULL)');
        await db.execute('CREATE TABLE monthly_opening (month TEXT PRIMARY KEY, amount INTEGER NOT NULL, closed_at TEXT)');
        await db.execute('CREATE TABLE sample_records (table_name TEXT NOT NULL, row_id INTEGER NOT NULL, PRIMARY KEY (table_name, row_id))');
        final batch = db.batch();
        for (final (table, row) in sampleData()) {
          batch.insert(table, row);
          batch.insert('sample_records', {'table_name': table, 'row_id': row['id']});
        }
        await batch.commit(noResult: true);
      },
    );
    return Store._(db);
  }

  Future<List<Row>> month(String table, String month) {
    return db.query(table, where: 'date >= ? AND date < ?',
        whereArgs: ['$month-01', nextMonthStart(month)], orderBy: 'date, id');
  }

  Future<List<Row>> routes() => db.query('routes', orderBy: 'name, id');

  Future<int?> openingBalance(String month) async {
    final rows = await db.query('monthly_opening', where: 'month = ?', whereArgs: [month]);
    return rows.isEmpty ? null : number(rows.first, 'amount');
  }

  Future<String?> openingClosedAt(String month) async {
    final rows = await db.query('monthly_opening', columns: ['closed_at'], where: 'month = ?', whereArgs: [month]);
    return rows.isEmpty ? null : rows.first['closed_at'] as String?;
  }

  Future<void> setOpeningBalance(String month, int? amount) async {
    if (amount == null) {
      await db.delete('monthly_opening', where: 'month = ?', whereArgs: [month]);
    } else {
      await db.insert('monthly_opening', {'month': month, 'amount': amount, 'closed_at': DateTime.now().toUtc().toIso8601String()},
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<int?> previousPrice(String date) async {
    final rows = await db.query('fuel', columns: ['price'], where: 'date < ?',
        whereArgs: [date], orderBy: 'date DESC, id DESC', limit: 1);
    return rows.isEmpty ? null : number(rows.first, 'price');
  }

  Future<void> save(String table, Row row, int? id) async {
    if (id == null) {
      await db.insert(table, row);
    } else {
      await db.transaction((txn) async {
        await txn.update(table, row, where: 'id = ?', whereArgs: [id]);
        await txn.delete('sample_records', where: 'table_name = ? AND row_id = ?', whereArgs: [table, id]);
      });
    }
  }

  Future<void> remove(String table, int id) async {
    await db.transaction((txn) async {
      await txn.delete(table, where: 'id = ?', whereArgs: [id]);
      await txn.delete('sample_records', where: 'table_name = ? AND row_id = ?', whereArgs: [table, id]);
    });
  }

  Future<bool> hasSimilar(String table, Row row) async {
    final isTrip = table == 'trips';
    final rows = await db.query(table, columns: ['id'],
        where: isTrip ? 'date = ? AND name = ?' : 'date = ? AND amount = ?',
        whereArgs: isTrip ? [row['date'], row['name']] : [row['date'], row['amount']], limit: 1);
    return rows.isNotEmpty;
  }

  Future<List<(String, Row)>> legacySampleCandidates() async {
    final marks = await db.query('sample_records');
    final marked = marks.map((row) => '${row['table_name']}:${row['row_id']}').toSet();
    final result = <(String, Row)>[];
    for (final (table, sample) in sampleData()) {
      if (marked.contains('$table:${sample['id']}')) continue;
      final rows = await db.query(table, where: 'id = ?', whereArgs: [sample['id']]);
      if (rows.isNotEmpty && matchesSample(table, rows.single, sample)) {
        result.add((table, sample));
      }
    }
    return result;
  }

  Future<int> clearSampleData(List<(String, Row)> selectedLegacy) => db.transaction((txn) async {
    final records = await txn.query('sample_records');
    var count = 0;
    for (final (table, sample) in selectedLegacy) {
      if (!_columns.containsKey(table) || table == 'monthly_opening') {
        throw StateError('Bản ghi cần xóa không hợp lệ.');
      }
      final rows = await txn.query(table, where: 'id = ?', whereArgs: [sample['id']]);
      if (rows.length != 1 || !matchesSample(table, rows.single, sample)) {
        throw StateError('Dữ liệu đã thay đổi; hãy xem lại danh sách trước khi xóa.');
      }
      count += await txn.delete(table, where: 'id = ?', whereArgs: [sample['id']]);
    }
    for (final record in records) {
      final table = record['table_name'] as String;
      if (!_columns.containsKey(table) || table == 'monthly_opening') {
        throw StateError('Dấu dữ liệu mẫu không hợp lệ.');
      }
      count += await txn.delete(table, where: 'id = ?', whereArgs: [record['row_id']]);
    }
    await txn.delete('sample_records');
    return count;
  });

  Future<void> restore(Map<String, List<Row>> tables) => db.transaction((txn) async {
    await txn.delete('sample_records');
    for (final table in backupTables.values) {
      await txn.delete(table);
      for (final row in tables[table]!) {
        await txn.insert(table, row, conflictAlgorithm: ConflictAlgorithm.abort);
      }
    }
    for (final row in tables['sample_records'] ?? <Row>[]) {
      await txn.insert('sample_records', row, conflictAlgorithm: ConflictAlgorithm.abort);
    }
  });

  Future<Row> backup() async => {
        'format': 'so-xe-36h06207',
        'version': 2,
        'exported_at': DateTime.now().toIso8601String(),
        for (final table in ['fuel', 'advance', 'repair', 'trips', 'routes', 'monthly_opening'])
          table: await db.query(table, orderBy: table == 'monthly_opening' ? 'month' : 'id'),
        'sample_records': await db.query('sample_records'),
      };
}
