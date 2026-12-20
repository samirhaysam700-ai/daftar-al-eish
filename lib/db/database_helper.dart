import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';
import '../utils/formatters.dart';

class DatabaseHelper {
  static const String dbFileName = 'daftar_al_eish.db';
  static const int _dbVersion = 2;

  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<String> getDatabasePath() async {
    final dir = await getDatabasesPath();
    return p.join(dir, dbFileName);
  }

  Future<Database> _open() async {
    final path = await getDatabasePath();
    return openDatabase(
      path,
      version: _dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _ensureV2Schema(db);
        }
      },
    );
  }

  Future<void> _ensureV2Schema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS suppliers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        phone TEXT,
        notes TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS supplier_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        supplier_id INTEGER NOT NULL,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        quantity REAL,
        unit TEXT,
        unit_price REAL,
        linked_expense INTEGER NOT NULL DEFAULT 1,
        date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        notes TEXT,
        FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE CASCADE
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_supplier_tx_supplier ON supplier_transactions(supplier_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_supplier_tx_date ON supplier_transactions(date)',
    );

    final cols = await db.rawQuery('PRAGMA table_info(expenses)');
    final colNames = cols.map((e) => e['name'] as String).toSet();
    if (!colNames.contains('supplier_id')) {
      await db.execute('ALTER TABLE expenses ADD COLUMN supplier_id INTEGER');
    }
    if (!colNames.contains('supplier_tx_id')) {
      await db.execute('ALTER TABLE expenses ADD COLUMN supplier_tx_id INTEGER');
    }
  }

  Future<void> closeDatabase() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
    }
    _db = null;
  }

  Future<void> replaceDatabaseFromFile(String sourcePath) async {
    final src = File(sourcePath);
    if (!await src.exists()) {
      throw Exception('ملف النسخة الاحتياطية غير موجود');
    }
    // Validate SQLite header magic bytes ("SQLite format 3\0")
    final bytes = await src.openRead(0, 16).fold<List<int>>(
          <int>[],
          (prev, chunk) => prev..addAll(chunk),
        );
    final header = String.fromCharCodes(bytes.take(15));
    if (header != 'SQLite format 3') {
      throw Exception('الملف المختار ليس قاعدة بيانات SQLite صالحة');
    }

    await closeDatabase();
    final targetPath = await getDatabasePath();
    final walFile = File('$targetPath-wal');
    final shmFile = File('$targetPath-shm');
    if (await walFile.exists()) await walFile.delete();
    if (await shmFile.exists()) await shmFile.delete();

    await src.copy(targetPath);
    _db = await _open();

    // Verify required core tables exist (supports restoring older v1 backups too)
    final db = await database;
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    );
    final names = tables.map((e) => e['name'] as String).toSet();
    for (final required in ['customers', 'withdrawals', 'payments', 'expenses', 'notes']) {
      if (!names.contains(required)) {
        throw Exception('قاعدة البيانات المختارة لا تخص تطبيق دفتر العيش');
      }
    }
    await _ensureV2Schema(db);
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        notes TEXT,
        loaves_per_bundle INTEGER NOT NULL DEFAULT 5,
        pricing_mode TEXT NOT NULL DEFAULT 'loaf',
        unit_price REAL NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE withdrawals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER NOT NULL,
        date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        entry_mode TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        loaves_per_bundle_snapshot INTEGER NOT NULL,
        total_loaves INTEGER NOT NULL,
        pricing_mode_snapshot TEXT NOT NULL,
        unit_price_snapshot REAL NOT NULL,
        is_price_override INTEGER NOT NULL DEFAULT 0,
        total_amount REAL NOT NULL,
        notes TEXT,
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        notes TEXT,
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        notes TEXT,
        supplier_id INTEGER,
        supplier_tx_id INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        is_pinned INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('CREATE INDEX idx_withdrawals_date ON withdrawals(date)');
    await db.execute('CREATE INDEX idx_withdrawals_customer ON withdrawals(customer_id)');
    await db.execute('CREATE INDEX idx_payments_date ON payments(date)');
    await db.execute('CREATE INDEX idx_payments_customer ON payments(customer_id)');
    await db.execute('CREATE INDEX idx_expenses_date ON expenses(date)');

    await _ensureV2Schema(db);
  }

  // ==================== CUSTOMERS ====================

  Future<int> insertCustomer(Customer customer) async {
    final db = await database;
    return db.insert('customers', customer.toMap());
  }

  Future<int> updateCustomer(Customer customer) async {
    final db = await database;
    return db.update(
      'customers',
      customer.toMap(),
      where: 'id = ?',
      whereArgs: [customer.id],
    );
  }

  Future<int> deleteCustomer(int id) async {
    final db = await database;
    return db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }

  Future<Customer?> getCustomerById(int id) async {
    final db = await database;
    final rows = await db.query('customers', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Customer.fromMap(rows.first);
  }

  Future<List<CustomerWithBalance>> getCustomersWithBalances() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT
        c.*,
        COALESCE(w.total_loaves, 0) AS total_loaves,
        COALESCE(w.total_withdrawals, 0) AS total_withdrawals,
        COALESCE(p.total_payments, 0) AS total_payments
      FROM customers c
      LEFT JOIN (
        SELECT
          customer_id,
          SUM(total_loaves) AS total_loaves,
          SUM(total_amount) AS total_withdrawals
        FROM withdrawals
        GROUP BY customer_id
      ) w ON w.customer_id = c.id
      LEFT JOIN (
        SELECT
          customer_id,
          SUM(amount) AS total_payments
        FROM payments
        GROUP BY customer_id
      ) p ON p.customer_id = c.id
      ORDER BY c.name COLLATE NOCASE ASC
    ''');

    return rows.map((row) {
      return CustomerWithBalance(
        customer: Customer.fromMap(row),
        totalLoaves: (row['total_loaves'] as num?)?.toInt() ?? 0,
        totalWithdrawals: (row['total_withdrawals'] as num?)?.toDouble() ?? 0,
        totalPayments: (row['total_payments'] as num?)?.toDouble() ?? 0,
      );
    }).toList();
  }

  Future<double> getCustomerBalance(int customerId) async {
    final db = await database;
    final wRes = await db.rawQuery(
      'SELECT COALESCE(SUM(total_amount), 0) AS s FROM withdrawals WHERE customer_id = ?',
      [customerId],
    );
    final pRes = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS s FROM payments WHERE customer_id = ?',
      [customerId],
    );
    final w = (wRes.first['s'] as num?)?.toDouble() ?? 0;
    final p = (pRes.first['s'] as num?)?.toDouble() ?? 0;
    return roundMoney(w - p);
  }

  // ==================== WITHDRAWALS ====================

  Future<int> insertWithdrawal(Withdrawal w) async {
    final db = await database;
    return db.insert('withdrawals', w.toMap());
  }

  Future<int> updateWithdrawal(Withdrawal w) async {
    final db = await database;
    return db.update(
      'withdrawals',
      w.toMap(),
      where: 'id = ?',
      whereArgs: [w.id],
    );
  }

  Future<int> deleteWithdrawal(int id) async {
    final db = await database;
    return db.delete('withdrawals', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Withdrawal>> getWithdrawalsForCustomerOnDate(
    int customerId,
    String date,
  ) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT w.*, c.name AS customer_name
      FROM withdrawals w
      JOIN customers c ON c.id = w.customer_id
      WHERE w.customer_id = ? AND w.date = ?
      ORDER BY w.created_at DESC, w.id DESC
    ''', [customerId, date]);
    return rows.map(Withdrawal.fromMap).toList();
  }

  Future<List<Withdrawal>> getAllWithdrawals() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT w.*, c.name AS customer_name
      FROM withdrawals w
      JOIN customers c ON c.id = w.customer_id
      ORDER BY w.date DESC, w.id DESC
    ''');
    return rows.map(Withdrawal.fromMap).toList();
  }

  // ==================== PAYMENTS ====================

  Future<int> insertPayment(PaymentRecord payment) async {
    final db = await database;
    return db.insert('payments', payment.toMap());
  }

  Future<int> updatePayment(PaymentRecord payment) async {
    final db = await database;
    return db.update(
      'payments',
      payment.toMap(),
      where: 'id = ?',
      whereArgs: [payment.id],
    );
  }

  Future<int> deletePayment(int id) async {
    final db = await database;
    return db.delete('payments', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<PaymentRecord>> getAllPayments() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT p.*, c.name AS customer_name
      FROM payments p
      JOIN customers c ON c.id = p.customer_id
      ORDER BY p.date DESC, p.id DESC
    ''');
    return rows.map(PaymentRecord.fromMap).toList();
  }

  // ==================== DASHBOARD ====================

  Future<TodayDashboardData> getTodayDashboard(String date) async {
    final db = await database;

    final wTotals = await db.rawQuery(
      'SELECT COALESCE(SUM(total_loaves), 0) AS loaves, COALESCE(SUM(total_amount), 0) AS sales FROM withdrawals WHERE date = ?',
      [date],
    );
    final pTotals = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS collected FROM payments WHERE date = ?',
      [date],
    );
    final eTotals = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS expenses FROM expenses WHERE date = ?',
      [date],
    );

    // Sum total remaining owed by customers with positive debt so a customer
    // with a credit balance doesn't mask another customer's debt.
    final perCustomer = await getCustomersWithBalances();
    double outstanding = 0;
    for (final c in perCustomer) {
      if (c.hasDebt) outstanding += c.balance;
    }

    // Customers active today (either withdrew or paid today), withdrawals grouped automatically!
    final todayRows = await db.rawQuery('''
      SELECT
        c.id AS customer_id,
        c.name AS customer_name,
        COALESCE(w.total_loaves, 0) AS total_loaves,
        COALESCE(w.total_amount, 0) AS total_amount,
        COALESCE(w.entries_count, 0) AS entries_count,
        COALESCE(p.paid_today, 0) AS paid_today
      FROM customers c
      LEFT JOIN (
        SELECT
          customer_id,
          SUM(total_loaves) AS total_loaves,
          SUM(total_amount) AS total_amount,
          COUNT(*) AS entries_count
        FROM withdrawals
        WHERE date = ?
        GROUP BY customer_id
      ) w ON w.customer_id = c.id
      LEFT JOIN (
        SELECT
          customer_id,
          SUM(amount) AS paid_today
        FROM payments
        WHERE date = ?
        GROUP BY customer_id
      ) p ON p.customer_id = c.id
      WHERE w.customer_id IS NOT NULL OR p.customer_id IS NOT NULL
      ORDER BY total_amount DESC, paid_today DESC, c.name ASC
    ''', [date, date]);

    return TodayDashboardData(
      date: date,
      totalLoaves: (wTotals.first['loaves'] as num?)?.toInt() ?? 0,
      totalSales: roundMoney((wTotals.first['sales'] as num?)?.toDouble() ?? 0),
      totalCollected:
          roundMoney((pTotals.first['collected'] as num?)?.toDouble() ?? 0),
      totalOutstandingAllTime: roundMoney(outstanding),
      todayExpenses:
          roundMoney((eTotals.first['expenses'] as num?)?.toDouble() ?? 0),
      customers: todayRows
          .map((r) => TodayCustomerRow(
                customerId: r['customer_id'] as int,
                customerName: (r['customer_name'] as String?) ?? '',
                totalLoaves: (r['total_loaves'] as num?)?.toInt() ?? 0,
                totalAmount:
                    roundMoney((r['total_amount'] as num?)?.toDouble() ?? 0),
                entriesCount: (r['entries_count'] as num?)?.toInt() ?? 0,
                paidToday:
                    roundMoney((r['paid_today'] as num?)?.toDouble() ?? 0),
              ))
          .toList(),
    );
  }

  // ==================== STATEMENT ====================

  Future<CustomerStatementData?> getCustomerStatement(
    int customerId, {
    String? fromDate,
    String? toDate,
  }) async {
    final customer = await getCustomerById(customerId);
    if (customer == null) return null;

    final db = await database;
    final whereParts = <String>['customer_id = ?'];
    final args = <Object?>[customerId];

    if (fromDate != null) {
      whereParts.add('date >= ?');
      args.add(fromDate);
    }
    if (toDate != null) {
      whereParts.add('date <= ?');
      args.add(toDate);
    }
    final where = whereParts.join(' AND ');

    final wRows = await db.query(
      'withdrawals',
      where: where,
      whereArgs: args,
      orderBy: 'date DESC, created_at DESC, id DESC',
    );
    final pRows = await db.query(
      'payments',
      where: where,
      whereArgs: args,
      orderBy: 'date DESC, created_at DESC, id DESC',
    );

    final withdrawals = wRows.map(Withdrawal.fromMap).toList();
    final payments = pRows.map(PaymentRecord.fromMap).toList();

    final entries = <StatementEntry>[
      ...withdrawals.map(StatementEntry.fromWithdrawal),
      ...payments.map(StatementEntry.fromPayment),
    ]..sort((a, b) {
        final cmp = b.date.compareTo(a.date);
        if (cmp != 0) return cmp;
        return b.createdAt.compareTo(a.createdAt);
      });

    int pLoaves = 0;
    double pW = 0;
    for (final w in withdrawals) {
      pLoaves += w.totalLoaves;
      pW += w.totalAmount;
    }
    double pP = 0;
    for (final p in payments) {
      pP += p.amount;
    }

    final overallBalance = await getCustomerBalance(customerId);

    return CustomerStatementData(
      customer: customer,
      entries: entries,
      periodLoaves: pLoaves,
      periodWithdrawals: roundMoney(pW),
      periodPayments: roundMoney(pP),
      overallBalance: overallBalance,
    );
  }

  // ==================== EXPENSES ====================

  Future<int> insertExpense(ExpenseRecord expense) async {
    final db = await database;
    return db.insert('expenses', expense.toMap());
  }

  Future<int> updateExpense(ExpenseRecord expense) async {
    final db = await database;
    return db.update(
      'expenses',
      expense.toMap(),
      where: 'id = ?',
      whereArgs: [expense.id],
    );
  }

  Future<int> deleteExpense(int id) async {
    final db = await database;
    return db.delete('expenses', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<ExpenseRecord>> getAllExpenses({String? category}) async {
    final db = await database;
    final rows = category == null || category == 'الكل'
        ? await db.rawQuery('''
            SELECT e.*, s.name AS supplier_name
            FROM expenses e
            LEFT JOIN suppliers s ON s.id = e.supplier_id
            ORDER BY e.date DESC, e.created_at DESC, e.id DESC
          ''')
        : await db.rawQuery('''
            SELECT e.*, s.name AS supplier_name
            FROM expenses e
            LEFT JOIN suppliers s ON s.id = e.supplier_id
            WHERE e.category = ?
            ORDER BY e.date DESC, e.created_at DESC, e.id DESC
          ''', [category]);
    return rows.map(ExpenseRecord.fromMap).toList();
  }

  // ==================== SUPPLIERS & AGENTS ====================

  Future<int> insertSupplier(Supplier supplier) async {
    final db = await database;
    return db.insert('suppliers', supplier.toMap());
  }

  Future<int> updateSupplier(Supplier supplier) async {
    final db = await database;
    return db.update(
      'suppliers',
      supplier.toMap(),
      where: 'id = ?',
      whereArgs: [supplier.id],
    );
  }

  Future<void> deleteSupplier(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('expenses', where: 'supplier_id = ?', whereArgs: [id]);
      await txn.delete('suppliers', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<Supplier?> getSupplierById(int id) async {
    final db = await database;
    final rows = await db.query('suppliers', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Supplier.fromMap(rows.first);
  }

  Future<List<SupplierWithBalance>> getSuppliersWithBalances({
    String? category,
  }) async {
    final db = await database;
    final hasFilter = category != null && category != 'الكل';
    final rows = await db.rawQuery('''
      SELECT
        s.*,
        COALESCE(t.total_purchases, 0) AS total_purchases,
        COALESCE(t.total_payments, 0) AS total_payments,
        COALESCE(t.tx_count, 0) AS tx_count
      FROM suppliers s
      LEFT JOIN (
        SELECT
          supplier_id,
          SUM(CASE WHEN type = 'purchase' THEN amount ELSE 0 END) AS total_purchases,
          SUM(CASE WHEN type = 'payment' THEN amount ELSE 0 END) AS total_payments,
          COUNT(*) AS tx_count
        FROM supplier_transactions
        GROUP BY supplier_id
      ) t ON t.supplier_id = s.id
      ${hasFilter ? 'WHERE s.category = ?' : ''}
      ORDER BY s.name COLLATE NOCASE ASC
    ''', hasFilter ? [category] : null);

    return rows
        .map((r) => SupplierWithBalance(
              supplier: Supplier.fromMap(r),
              totalPurchases: (r['total_purchases'] as num?)?.toDouble() ?? 0,
              totalPayments: (r['total_payments'] as num?)?.toDouble() ?? 0,
              txCount: (r['tx_count'] as num?)?.toInt() ?? 0,
            ))
        .toList();
  }

  Future<double> getSupplierBalance(int supplierId) async {
    final db = await database;
    final res = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'purchase' THEN amount ELSE 0 END), 0) AS p,
        COALESCE(SUM(CASE WHEN type = 'payment' THEN amount ELSE 0 END), 0) AS pay
      FROM supplier_transactions
      WHERE supplier_id = ?
    ''', [supplierId]);
    final p = (res.first['p'] as num?)?.toDouble() ?? 0;
    final pay = (res.first['pay'] as num?)?.toDouble() ?? 0;
    return roundMoney(p - pay);
  }

  Future<double> getTotalSuppliersOwed() async {
    final list = await getSuppliersWithBalances();
    double sum = 0;
    for (final s in list) {
      if (s.weOwe) sum += s.balance;
    }
    return roundMoney(sum);
  }

  Future<int> insertSupplierTransaction(
    SupplierTransaction tx, {
    required String supplierCategory,
    required String supplierName,
  }) async {
    final db = await database;
    return db.transaction((txn) async {
      final txId = await txn.insert('supplier_transactions', tx.toMap());
      if (tx.type == SupplierTxType.purchase && tx.linkedExpense) {
        final noteParts = <String>[
          supplierName,
          if (tx.quantity != null && tx.quantity! > 0)
            '${tx.quantity! % 1 == 0 ? tx.quantity!.toInt() : tx.quantity} ${tx.unit ?? ''}'.trim(),
          if ((tx.notes ?? '').trim().isNotEmpty) tx.notes!.trim(),
        ];
        await txn.insert('expenses', {
          'category': supplierCategory,
          'amount': roundMoney(tx.amount),
          'date': tx.date,
          'created_at': tx.createdAt,
          'notes': noteParts.join(' • '),
          'supplier_id': tx.supplierId,
          'supplier_tx_id': txId,
        });
      }
      return txId;
    });
  }

  Future<void> updateSupplierTransaction(
    SupplierTransaction tx, {
    required String supplierCategory,
    required String supplierName,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        'supplier_transactions',
        tx.toMap(),
        where: 'id = ?',
        whereArgs: [tx.id],
      );
      await txn.delete(
        'expenses',
        where: 'supplier_tx_id = ?',
        whereArgs: [tx.id],
      );
      if (tx.type == SupplierTxType.purchase && tx.linkedExpense) {
        final noteParts = <String>[
          supplierName,
          if (tx.quantity != null && tx.quantity! > 0)
            '${tx.quantity! % 1 == 0 ? tx.quantity!.toInt() : tx.quantity} ${tx.unit ?? ''}'.trim(),
          if ((tx.notes ?? '').trim().isNotEmpty) tx.notes!.trim(),
        ];
        await txn.insert('expenses', {
          'category': supplierCategory,
          'amount': roundMoney(tx.amount),
          'date': tx.date,
          'created_at': tx.createdAt,
          'notes': noteParts.join(' • '),
          'supplier_id': tx.supplierId,
          'supplier_tx_id': tx.id,
        });
      }
    });
  }

  Future<void> deleteSupplierTransaction(int txId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'expenses',
        where: 'supplier_tx_id = ?',
        whereArgs: [txId],
      );
      await txn.delete(
        'supplier_transactions',
        where: 'id = ?',
        whereArgs: [txId],
      );
    });
  }

  Future<SupplierStatementData?> getSupplierStatement(
    int supplierId, {
    String? fromDate,
    String? toDate,
  }) async {
    final supplier = await getSupplierById(supplierId);
    if (supplier == null) return null;

    final db = await database;
    final whereParts = <String>['supplier_id = ?'];
    final args = <Object?>[supplierId];
    if (fromDate != null) {
      whereParts.add('date >= ?');
      args.add(fromDate);
    }
    if (toDate != null) {
      whereParts.add('date <= ?');
      args.add(toDate);
    }

    final rows = await db.query(
      'supplier_transactions',
      where: whereParts.join(' AND '),
      whereArgs: args,
      orderBy: 'date DESC, created_at DESC, id DESC',
    );
    final txs = rows.map(SupplierTransaction.fromMap).toList();
    double purchases = 0;
    double payments = 0;
    for (final t in txs) {
      if (t.type == SupplierTxType.purchase) {
        purchases += t.amount;
      } else {
        payments += t.amount;
      }
    }
    final overall = await getSupplierBalance(supplierId);
    return SupplierStatementData(
      supplier: supplier,
      transactions: txs,
      periodPurchases: roundMoney(purchases),
      periodPayments: roundMoney(payments),
      overallBalance: overall,
    );
  }

  Future<List<SupplierTransaction>> getAllSupplierTransactions() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT t.*, s.name AS supplier_name, s.category AS supplier_category
      FROM supplier_transactions t
      JOIN suppliers s ON s.id = t.supplier_id
      ORDER BY t.date DESC, t.id DESC
    ''');
    return rows.map(SupplierTransaction.fromMap).toList();
  }

  Future<double> getExpensesSum(String fromDate, String toDate) async {
    final db = await database;
    final res = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS s FROM expenses WHERE date >= ? AND date <= ?',
      [fromDate, toDate],
    );
    return roundMoney((res.first['s'] as num?)?.toDouble() ?? 0);
  }

  // ==================== NOTES ====================

  Future<int> insertNote(NoteItem note) async {
    final db = await database;
    return db.insert('notes', note.toMap());
  }

  Future<int> updateNote(NoteItem note) async {
    final db = await database;
    return db.update(
      'notes',
      note.toMap(),
      where: 'id = ?',
      whereArgs: [note.id],
    );
  }

  Future<int> deleteNote(int id) async {
    final db = await database;
    return db.delete('notes', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<NoteItem>> getNotes({String query = ''}) async {
    final db = await database;
    final q = query.trim();
    final rows = q.isEmpty
        ? await db.query(
            'notes',
            orderBy: 'is_pinned DESC, updated_at DESC, id DESC',
          )
        : await db.query(
            'notes',
            where: 'title LIKE ? OR content LIKE ?',
            whereArgs: ['%$q%', '%$q%'],
            orderBy: 'is_pinned DESC, updated_at DESC, id DESC',
          );
    return rows.map(NoteItem.fromMap).toList();
  }

  // ==================== REPORTS ====================

  Future<PeriodReportData> getPeriodReport(String periodType) async {
    final db = await database;
    final now = DateTime.now();
    late String fromDate;
    late String toDate;
    final chartPoints = <ChartPoint>[];

    if (periodType == 'daily') {
      final today = AppFormat.toDbDate(now);
      fromDate = today;
      toDate = today;
      // Chart: last 7 days
      for (int i = 6; i >= 0; i--) {
        final dt = DateTime(now.year, now.month, now.day).subtract(Duration(days: i));
        final dStr = AppFormat.toDbDate(dt);
        final res = await db.rawQuery(
          'SELECT COALESCE(SUM(total_loaves), 0) AS l, COALESCE(SUM(total_amount), 0) AS r FROM withdrawals WHERE date = ?',
          [dStr],
        );
        chartPoints.add(ChartPoint(
          label: AppFormat.dayMonth(dStr),
          loaves: (res.first['l'] as num?)?.toInt() ?? 0,
          revenue: roundMoney((res.first['r'] as num?)?.toDouble() ?? 0),
        ));
      }
    } else if (periodType == 'weekly') {
      final range = AppFormat.weekRange(now);
      fromDate = range.from;
      toDate = range.to;
      // Chart: each day of current week (Sat..Fri)
      final start = AppFormat.parseDbDate(fromDate);
      for (int i = 0; i < 7; i++) {
        final dt = start.add(Duration(days: i));
        final dStr = AppFormat.toDbDate(dt);
        final res = await db.rawQuery(
          'SELECT COALESCE(SUM(total_loaves), 0) AS l, COALESCE(SUM(total_amount), 0) AS r FROM withdrawals WHERE date = ?',
          [dStr],
        );
        chartPoints.add(ChartPoint(
          label: AppFormat.arabicWeekday(dt.weekday).replaceFirst('ال', ''),
          loaves: (res.first['l'] as num?)?.toInt() ?? 0,
          revenue: roundMoney((res.first['r'] as num?)?.toDouble() ?? 0),
        ));
      }
    } else {
      // monthly
      final range = AppFormat.monthRange(now);
      fromDate = range.from;
      toDate = range.to;
      // Chart: last 6 months
      for (int i = 5; i >= 0; i--) {
        final mDate = DateTime(now.year, now.month - i, 1);
        final mRange = AppFormat.monthRange(mDate);
        final res = await db.rawQuery(
          'SELECT COALESCE(SUM(total_loaves), 0) AS l, COALESCE(SUM(total_amount), 0) AS r FROM withdrawals WHERE date >= ? AND date <= ?',
          [mRange.from, mRange.to],
        );
        chartPoints.add(ChartPoint(
          label: AppFormat.shortMonth(mDate.month),
          loaves: (res.first['l'] as num?)?.toInt() ?? 0,
          revenue: roundMoney((res.first['r'] as num?)?.toDouble() ?? 0),
        ));
      }
    }

    final wAgg = await db.rawQuery(
      'SELECT COALESCE(SUM(total_loaves), 0) AS l, COALESCE(SUM(total_amount), 0) AS r FROM withdrawals WHERE date >= ? AND date <= ?',
      [fromDate, toDate],
    );
    final pAgg = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS c FROM payments WHERE date >= ? AND date <= ?',
      [fromDate, toDate],
    );
    final eAgg = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS e FROM expenses WHERE date >= ? AND date <= ?',
      [fromDate, toDate],
    );

    final expByCatRows = await db.rawQuery(
      'SELECT category, SUM(amount) AS s FROM expenses WHERE date >= ? AND date <= ? GROUP BY category ORDER BY s DESC',
      [fromDate, toDate],
    );
    final expByCat = <String, double>{};
    for (final r in expByCatRows) {
      expByCat[(r['category'] as String?) ?? 'أخرى'] =
          roundMoney((r['s'] as num?)?.toDouble() ?? 0);
    }

    // Top customers by loaves withdrawn in this period
    final topLoavesRows = await db.rawQuery('''
      SELECT
        c.*,
        COALESCE(w.l, 0) AS period_loaves,
        COALESCE(w.r, 0) AS period_amount,
        COALESCE(p.paid, 0) AS period_paid
      FROM customers c
      JOIN (
        SELECT customer_id, SUM(total_loaves) AS l, SUM(total_amount) AS r
        FROM withdrawals
        WHERE date >= ? AND date <= ?
        GROUP BY customer_id
      ) w ON w.customer_id = c.id
      LEFT JOIN (
        SELECT customer_id, SUM(amount) AS paid
        FROM payments
        WHERE date >= ? AND date <= ?
        GROUP BY customer_id
      ) p ON p.customer_id = c.id
      ORDER BY period_loaves DESC
      LIMIT 5
    ''', [fromDate, toDate, fromDate, toDate]);

    final topByLoaves = topLoavesRows
        .map((r) => CustomerWithBalance(
              customer: Customer.fromMap(r),
              totalLoaves: (r['period_loaves'] as num?)?.toInt() ?? 0,
              totalWithdrawals: (r['period_amount'] as num?)?.toDouble() ?? 0,
              totalPayments: (r['period_paid'] as num?)?.toDouble() ?? 0,
            ))
        .toList();

    // Top debtors (all-time balance)
    final allCust = await getCustomersWithBalances();
    final topDebtors = allCust.where((c) => c.hasDebt).toList()
      ..sort((a, b) => b.balance.compareTo(a.balance));

    return PeriodReportData(
      fromDate: fromDate,
      toDate: toDate,
      totalLoaves: (wAgg.first['l'] as num?)?.toInt() ?? 0,
      totalRevenue: roundMoney((wAgg.first['r'] as num?)?.toDouble() ?? 0),
      totalCollected: roundMoney((pAgg.first['c'] as num?)?.toDouble() ?? 0),
      totalExpenses: roundMoney((eAgg.first['e'] as num?)?.toDouble() ?? 0),
      chartPoints: chartPoints,
      topByLoaves: topByLoaves,
      topDebtors: topDebtors.take(5).toList(),
      expensesByCategory: expByCat,
    );
  }

  // ==================== CLEAR ALL DATA ====================

  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('withdrawals');
      await txn.delete('payments');
      await txn.delete('expenses');
      await txn.delete('supplier_transactions');
      await txn.delete('suppliers');
      await txn.delete('notes');
      await txn.delete('customers');
    });
  }
}
