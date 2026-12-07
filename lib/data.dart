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

class Store {
  Store._(this.db);
  final Database db;

  static Future<Store> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'so_xe_36h06207.db'),
      version: 4,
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
      },
      onCreate: (db, version) async {
        await db.execute('CREATE TABLE fuel (id INTEGER PRIMARY KEY, date TEXT NOT NULL, note TEXT NOT NULL, price INTEGER NOT NULL, amount INTEGER NOT NULL, liters REAL)');
        await db.execute('CREATE TABLE advance (id INTEGER PRIMARY KEY, date TEXT NOT NULL, note TEXT NOT NULL, amount INTEGER NOT NULL)');
        await db.execute('CREATE TABLE repair (id INTEGER PRIMARY KEY, date TEXT NOT NULL, note TEXT NOT NULL, amount INTEGER NOT NULL)');
        await db.execute('CREATE TABLE routes (id INTEGER PRIMARY KEY, name TEXT NOT NULL, meal INTEGER NOT NULL, wash INTEGER NOT NULL, other INTEGER NOT NULL, ca INTEGER NOT NULL, kd INTEGER NOT NULL, km INTEGER)');
        await db.execute('CREATE TABLE trips (id INTEGER PRIMARY KEY, date TEXT NOT NULL, name TEXT NOT NULL, km INTEGER NOT NULL, price INTEGER NOT NULL, meal INTEGER NOT NULL, wash INTEGER NOT NULL, other INTEGER NOT NULL, ca INTEGER NOT NULL, kd INTEGER NOT NULL)');
        await db.execute('CREATE TABLE monthly_opening (month TEXT PRIMARY KEY, amount INTEGER NOT NULL)');
        final batch = db.batch();
        void add(String table, Row values) => batch.insert(table, values);
        Row route(String name, int meal, int other, int ca, int kd) => {
              'name': name, 'meal': meal, 'wash': 200000,
              'other': other, 'ca': ca, 'kd': kd,
            };
        final routes = [
          route('Lộc Nam Tiến → Trại Nguyễn Văn - Quảng Ngãi', 1200000, 150000, 13, 2),
          route('Lộc Nam Tiến ⇄ Lê Văn Mạnh', 200000, 0, 4, 1),
          route('Lộc Nam Tiến → Vương Trung Chiến → Lộc Nam Tiến', 200000, 0, 4, 1),
          route('Đăk Ơ → Vũ Văn Hoà → Trại Lộc Nam Tiến', 200000, 0, 0, 1),
        ];
        for (final row in routes) {
          add('routes', row);
        }
        for (final row in [
          {'date': '2026-11-05', 'note': 'CN PLX Đắk Nông CH 85', 'price': 29440, 'amount': 7560104},
          {'date': '2026-11-13', 'note': '', 'price': 27350, 'amount': 6583282},
          {'date': '2026-11-17', 'note': '', 'price': 26820, 'amount': 7450000},
          {'date': '2026-11-19', 'note': '', 'price': 26340, 'amount': 7360000},
        ]) {
          add('fuel', row);
        }
        for (final date in ['2026-11-05', '2026-11-13', '2026-11-19']) {
          add('advance', {'date': date, 'note': '', 'amount': 5000000});
        }
        for (final row in [
          {'date': '2026-11-01', 'note': 'Dây cáp lock cửa', 'amount': 300000},
          {'date': '2026-11-06', 'note': 'Khiển ben không dây', 'amount': 1000000},
          {'date': '2026-11-06', 'note': 'Bơm mỡ & tẩy xe', 'amount': 500000},
          {'date': '2026-11-06', 'note': 'Cơm trại tháng 11', 'amount': 1000000},
        ]) {
          add('repair', row);
        }
        void trip(String date, String name, int km, int price, Row costs) {
          add('trips', {
            ...costs, 'date': date, 'name': name, 'km': km, 'price': price,
          });
        }
        trip('2026-11-02', text(routes[1], 'name'), 340, 30840, routes[1]);
        trip('2026-11-05', 'Lộc Nam Tiến → Trại Lê Văn Mạnh → Đăk Ơ', 250, 30840, routes[1]);
        trip('2026-11-07', text(routes[3], 'name'), 293, 29260, routes[3]);
        trip('2026-11-09', 'Lộc Nam Tiến → Lê Văn Mạnh → Trại Lộc Nam Tiến', 343, 29440, routes[1]);
        trip('2026-11-13', text(routes[2], 'name'), 422, 29440, routes[2]);
        trip('2026-11-16', text(routes[0], 'name'), 980, 27350, routes[0]);
        trip('2026-11-19', 'Lộc Nam Tiến → Trại Nguyễn Văn Quảng Ngãi → Trại Đăk Ơ', 1110, 26820, routes[0]);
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

  Future<void> setOpeningBalance(String month, int? amount) async {
    if (amount == null) {
      await db.delete('monthly_opening', where: 'month = ?', whereArgs: [month]);
    } else {
      await db.insert('monthly_opening', {'month': month, 'amount': amount},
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
      await db.update(table, row, where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<void> remove(String table, int id) async {
    await db.delete(table, where: 'id = ?', whereArgs: [id]);
  }

  Future<Row> backup() async => {
        'format': 'so-xe-36h06207',
        'version': 2,
        'exported_at': DateTime.now().toIso8601String(),
        for (final table in ['fuel', 'advance', 'repair', 'trips', 'routes', 'monthly_opening'])
          table: await db.query(table, orderBy: table == 'monthly_opening' ? 'month' : 'id'),
      };
}
