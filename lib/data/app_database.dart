import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import '../models/expense.dart';
import '../models/product.dart';
import '../models/sale_transaction.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static bool _platformReady = false;

  /// Call once from `main()` before `runApp` so the correct sqflite factory
  /// is wired up before any provider opens the database.
  static Future<void> initPlatform() async {
    if (_platformReady) return;
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
    } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    _platformReady = true;
  }

  Database? _db;
  Future<Database>? _opening;

  Future<Database> get database {
    if (_db != null) return Future.value(_db);
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    await initPlatform();
    final path = await _resolveDbPath();
    final db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 9,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    _db = db;
    _opening = null;
    return db;
  }

  Future<String> _resolveDbPath() async {
    // Web factory uses an in-IndexedDB virtual path; a bare filename is fine.
    if (kIsWeb) return 'sari_sari_store.db';
    if (Platform.isAndroid || Platform.isIOS) {
      return p.join(await getDatabasesPath(), 'sari_sari_store.db');
    }
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, 'sari_sari_store.db');
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    batch.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT '',
        cost_price REAL NOT NULL,
        selling_price REAL NOT NULL,
        stock REAL NOT NULL DEFAULT 0,
        unit_type TEXT NOT NULL DEFAULT 'piece',
        low_stock_alert REAL NOT NULL DEFAULT 5.0,
        track_stock INTEGER NOT NULL DEFAULT 1,
        variants TEXT NOT NULL DEFAULT '[]',
        wholesale_price REAL,
        pieces_per_box INTEGER
      );
    ''');
    batch.execute('CREATE INDEX idx_products_name ON products(name);');
    batch.execute('CREATE INDEX idx_products_barcode ON products(barcode);');

    batch.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        timestamp TEXT NOT NULL,
        total REAL NOT NULL,
        cogs REAL NOT NULL,
        payment_type TEXT NOT NULL DEFAULT 'Cash',
        customer_name TEXT NOT NULL DEFAULT '',
        amount_paid REAL NOT NULL DEFAULT 0,
        change REAL NOT NULL DEFAULT 0,
        discount REAL NOT NULL DEFAULT 0.0
      );
    ''');
    batch.execute('CREATE INDEX idx_tx_time ON transactions(timestamp);');

    batch.execute('''
      CREATE TABLE transaction_lines (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        transaction_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        selling_price REAL NOT NULL,
        cost_price REAL NOT NULL,
        FOREIGN KEY(transaction_id) REFERENCES transactions(id) ON DELETE CASCADE
      );
    ''');

    batch.execute('''
      CREATE TABLE expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        timestamp TEXT NOT NULL,
        description TEXT NOT NULL,
        amount REAL NOT NULL
      );
    ''');
    batch.execute('CREATE INDEX idx_exp_time ON expenses(timestamp);');

    batch.execute('''
      CREATE TABLE utang_ledger (
        id INTEGER PRIMARY KEY,
        timestamp TEXT,
        customer_name TEXT,
        total_amount REAL,
        items_summary TEXT,
        lines_json TEXT NOT NULL DEFAULT '[]',
        is_paid INTEGER DEFAULT 0
      );
    ''');
    batch.execute('CREATE INDEX idx_utang_paid ON utang_ledger(is_paid);');
    await batch.commit(noResult: true);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
          'ALTER TABLE products ADD COLUMN low_stock_alert REAL NOT NULL DEFAULT 5.0');
      await db.execute(
          'ALTER TABLE products ADD COLUMN track_stock INTEGER NOT NULL DEFAULT 1');
    }
    if (oldVersion < 3) {
      await db.execute(
          "ALTER TABLE products ADD COLUMN variants TEXT NOT NULL DEFAULT '[]'");
    }
    if (oldVersion < 4) {
      await db.execute(
          "ALTER TABLE transactions ADD COLUMN payment_type TEXT NOT NULL DEFAULT 'Cash'");
      await db.execute(
          "ALTER TABLE transactions ADD COLUMN customer_name TEXT NOT NULL DEFAULT ''");
    }
    if (oldVersion < 5) {
      await db.execute('''
        CREATE TABLE utang_ledger (
          id INTEGER PRIMARY KEY,
          timestamp TEXT,
          customer_name TEXT,
          total_amount REAL,
          items_summary TEXT,
          is_paid INTEGER DEFAULT 0
        );
      ''');
      await db.execute(
          'CREATE INDEX idx_utang_paid ON utang_ledger(is_paid);');
    }
    if (oldVersion < 6) {
      await db.execute(
          "ALTER TABLE utang_ledger ADD COLUMN lines_json TEXT NOT NULL DEFAULT '[]'");
    }
    if (oldVersion < 7) {
      await db.execute(
          "ALTER TABLE transactions ADD COLUMN amount_paid REAL NOT NULL DEFAULT 0");
      await db.execute(
          "ALTER TABLE transactions ADD COLUMN change REAL NOT NULL DEFAULT 0");
    }
    if (oldVersion < 8) {
      try {
        await db.execute(
            'ALTER TABLE products ADD COLUMN wholesale_price REAL');
      } catch (e) {
        if (!e.toString().contains('duplicate column name')) rethrow;
      }
      try {
        await db.execute(
            'ALTER TABLE products ADD COLUMN pieces_per_box INTEGER');
      } catch (e) {
        if (!e.toString().contains('duplicate column name')) rethrow;
      }
    }
    if (oldVersion < 9) {
      await db.execute(
          'ALTER TABLE transactions ADD COLUMN discount REAL NOT NULL DEFAULT 0.0');
    }
  }

  // ---------- Products ----------
  Future<List<Product>> fetchProducts() async {
    final db = await database;
    final rows = await db.query('products', orderBy: 'name COLLATE NOCASE');
    return rows.map(Product.fromMap).toList();
  }

  Future<Product> upsertProduct(Product p) async {
    final db = await database;
    final map = p.toMap()..remove('id');
    if (p.id == null) {
      final id = await db.insert('products', map);
      return p.copyWith(id: id);
    }
    await db.update('products', map, where: 'id=?', whereArgs: [p.id]);
    return p;
  }

  Future<void> deleteProduct(int id) async {
    final db = await database;
    await db.delete('products', where: 'id=?', whereArgs: [id]);
  }

  // ---------- Sales ----------
  Future<SaleTransaction> recordSale({
    required DateTime timestamp,
    required List<SaleLine> lines,
    String paymentType = 'Cash',
    String customerName = '',
    double? amountPaid,
    double discount = 0.0,
  }) async {
    final db = await database;
    return await db.transaction<SaleTransaction>((txn) async {
      final lineTotal = lines.fold<double>(0, (s, l) => s + l.revenue);
      // Subtract the manual discount from the line total (clamped to 0).
      final total = (lineTotal - discount) < 0 ? 0.0 : (lineTotal - discount);
      final cogs = lines.fold<double>(0, (s, l) => s + l.cogs);
      final actualAmountPaid = amountPaid ?? total;
      final actualChange = paymentType == 'Utang' ? 0.0 : (actualAmountPaid - total);

      final txId = await txn.insert('transactions', {
        'timestamp': timestamp.toIso8601String(),
        'total': total,
        'cogs': cogs,
        'payment_type': paymentType,
        'customer_name': customerName,
        'amount_paid': actualAmountPaid,
        'change': actualChange,
        'discount': discount,
      });

      final saved = <SaleLine>[];
      for (final l in lines) {
        final lineMap = l.toMap()
          ..remove('id')
          ..['transaction_id'] = txId;
        final lineId = await txn.insert('transaction_lines', lineMap);
        saved.add(SaleLine(
          id: lineId,
          transactionId: txId,
          productId: l.productId,
          productName: l.productName,
          quantity: l.quantity,
          sellingPrice: l.sellingPrice,
          costPrice: l.costPrice,
        ));

        await txn.rawUpdate(
          'UPDATE products SET stock = stock - ? WHERE id = ?',
          [l.quantity, l.productId],
        );
      }

      return SaleTransaction(
        id: txId,
        timestamp: timestamp,
        total: total,
        cogs: cogs,
        paymentType: paymentType,
        customerName: customerName,
        amountPaid: actualAmountPaid,
        change: actualChange,
        lines: saved,
      );
    });
  }

  Future<List<SaleTransaction>> fetchTransactions({DateTime? since}) async {
    final db = await database;
    final where = since == null ? null : 'timestamp >= ?';
    final args = since == null ? null : [since.toIso8601String()];
    final txRows = await db.query(
      'transactions',
      where: where,
      whereArgs: args,
      orderBy: 'timestamp DESC',
    );
    final result = <SaleTransaction>[];
    for (final r in txRows) {
      final lineRows = await db.query(
        'transaction_lines',
        where: 'transaction_id=?',
        whereArgs: [r['id']],
      );
      result.add(SaleTransaction.fromMap(
        r,
        lineRows.map(SaleLine.fromMap).toList(),
      ));
    }
    return result;
  }

  // ---------- Void Transaction ----------
  Future<void> voidTransaction(String transactionId) async {
    final db = await database;
    // Extract integer ID from string (e.g. 'TXN-123' -> 123)
    final txId = int.parse(transactionId.replaceAll(RegExp(r'[^0-9]'), ''));

    await db.transaction((txn) async {
      // 1. Fetch the transaction lines
      final lines = await txn.query(
        'transaction_lines',
        where: 'transaction_id = ?',
        whereArgs: [txId],
      );

      // 2. Loop through items and ADD their quantities back to stock
      for (final line in lines) {
        final productId = line['product_id'] as int;
        final quantity = line['quantity'] as int;
        await txn.rawUpdate(
          'UPDATE products SET stock = stock + ? WHERE id = ?',
          [quantity, productId],
        );
      }

      // 3. Delete the transaction (and associated items)
      await txn.delete(
        'transaction_lines',
        where: 'transaction_id = ?',
        whereArgs: [txId],
      );
      
      await txn.delete(
        'transactions',
        where: 'id = ?',
        whereArgs: [txId],
      );
    });
  }

  // ---------- Expenses ----------
  Future<Expense> addExpense(Expense e) async {
    final db = await database;
    final map = e.toMap()..remove('id');
    final id = await db.insert('expenses', map);
    return Expense(
      id: id,
      timestamp: e.timestamp,
      description: e.description,
      amount: e.amount,
    );
  }

  Future<List<Expense>> fetchExpenses({DateTime? since}) async {
    final db = await database;
    final where = since == null ? null : 'timestamp >= ?';
    final args = since == null ? null : [since.toIso8601String()];
    final rows = await db.query(
      'expenses',
      where: where,
      whereArgs: args,
      orderBy: 'timestamp DESC',
    );
    return rows.map(Expense.fromMap).toList();
  }

  Future<void> deleteExpense(int id) async {
    final db = await database;
    await db.delete('expenses', where: 'id=?', whereArgs: [id]);
  }

  // ---------- Utang (Accounts Receivable) ----------

  /// Records an unpaid credit purchase.
  /// Inserts into [utang_ledger] and deducts stock from [products],
  /// but STRICTLY does NOT insert into the [transactions] table.
  Future<int> recordUtang(
    DateTime timestamp,
    List<SaleLine> lines,
    String customerName,
  ) async {
    final db = await database;
    return await db.transaction<int>((txn) async {
      final total = lines.fold<double>(0, (s, l) => s + l.revenue);

      // Build a human-readable summary of items.
      final summary = lines
          .map((l) => '${l.productName} x${l.quantity}')
          .join(', ');

      // Serialize full line data so we can reconstruct SaleLines on settlement.
      final linesJson = jsonEncode(lines.map((l) => l.toMap()).toList());

      // Insert into utang_ledger – NOT into transactions.
      final utangId = await txn.insert('utang_ledger', {
        'timestamp': timestamp.toIso8601String(),
        'customer_name': customerName,
        'total_amount': total,
        'items_summary': summary,
        'lines_json': linesJson,
        'is_paid': 0,
      });

      // Deduct stock for every line item.
      for (final l in lines) {
        await txn.rawUpdate(
          'UPDATE products SET stock = stock - ? WHERE id = ?',
          [l.quantity, l.productId],
        );
      }

      return utangId;
    });
  }

  /// Returns all unpaid utang records.
  Future<List<Map<String, dynamic>>> fetchUnpaidUtang() async {
    final db = await database;
    return await db.query(
      'utang_ledger',
      where: 'is_paid = 0',
      orderBy: 'timestamp DESC',
    );
  }

  /// Marks an utang record as paid and records the corresponding sale
  /// so the cash enters the daily revenue / transactions table.
  /// Parses the stored [lines_json] back into a list of [SaleLine].
  List<SaleLine> _parseLinesJson(String json) {
    final List<dynamic> decoded = jsonDecode(json) as List<dynamic>;
    return decoded
        .map((e) => SaleLine.fromMap(Map<String, Object?>.from(e as Map)))
        .toList();
  }

  Future<void> markUtangAsPaid(int utangId) async {
    final db = await database;

    // 1. Load the utang record to get its data.
    final rows = await db.query(
      'utang_ledger',
      where: 'id = ?',
      whereArgs: [utangId],
    );
    if (rows.isEmpty) throw StateError('Utang #$utangId not found');
    final record = rows.first;
    final customerName = record['customer_name'] as String? ?? '';
    final linesJson = record['lines_json'] as String? ?? '[]';
    final lines = _parseLinesJson(linesJson);

    // 2. Flip the paid flag.
    await db.update(
      'utang_ledger',
      {'is_paid': 1},
      where: 'id = ?',
      whereArgs: [utangId],
    );

    // 3. Record the actual sale (inserts into transactions + transaction_lines).
    //    Stock was already deducted by recordUtang, so we do NOT deduct again.
    //    We call recordSale which deducts stock, so we first restore stock,
    //    then recordSale will deduct it – netting to zero change.
    await db.transaction((txn) async {
      for (final l in lines) {
        await txn.rawUpdate(
          'UPDATE products SET stock = stock + ? WHERE id = ?',
          [l.quantity, l.productId],
        );
      }
    });

    await recordSale(
      timestamp: DateTime.now(),
      lines: lines,
      paymentType: 'Utang',
      customerName: customerName,
    );
  }
}

