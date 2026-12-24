import '../organization/org_repository.dart';
import '../loyalty/loyalty_repository.dart';
import '../settings/key_value_settings.dart';

import '../cash/cash_close_repository.dart';
import 'table_dump.dart';
import '../staff/staff_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/services/financial_summary.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/models/customer.dart';
import '../../domain/models/product.dart';
import '../../domain/models/transaction.dart';
import 'in_memory_store.dart';

class SqliteStore implements LocalStore, TableDumpSource {
  SqliteStore._(this._db);

  static const databaseName = 'songjog.db';
  static const databaseVersion = 14;

  @override
  int get schemaVersion => databaseVersion;

  @override
  Future<Map<String, List<Map<String, Object?>>>> dumpTables() async {
    final tables = await _db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name NOT LIKE 'sqlite_%' AND name != 'android_metadata' ORDER BY name",
    );
    final result = <String, List<Map<String, Object?>>>{};
    for (final row in tables) {
      final name = row['name']! as String;
      final rows = await _db.query(name, orderBy: 'rowid');
      result[name] = [for (final r in rows) Map<String, Object?>.from(r)];
    }
    return result;
  }

  final Database _db;

  /// Shared connection for sibling repositories (institution records) so all
  /// local data stays in one database, one migration path and one backup.
  Database get database => _db;

  /// Opens the durable database.
  ///
  /// [factory] is injectable so tests can run against an in-memory or file
  /// backed FFI SQLite implementation without platform channels.
  static Future<SqliteStore> open({
    String? databasePath,
    DatabaseFactory? factory,
  }) async {
    final effectiveFactory = factory ?? databaseFactory;
    final path = databasePath ??
        p.join(await effectiveFactory.getDatabasesPath(), databaseName);
    final db = await effectiveFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: databaseVersion,
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (database, version) => _createSchema(database),
        onUpgrade: (database, oldVersion, newVersion) =>
            _upgradeSchema(database, oldVersion, newVersion),
      ),
    );
    return SqliteStore._(db);
  }

  static Future<void> _createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE business_profile (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        workspace_kind TEXT NOT NULL,
        business_type TEXT NOT NULL,
        subtype TEXT,
        phone TEXT,
        address TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        customer_id TEXT,
        reference TEXT,
        note TEXT,
        payment_status TEXT NOT NULL,
        payment_method TEXT,
        paid_minor INTEGER NOT NULL,
        currency_code TEXT NOT NULL DEFAULT 'BDT',
        category TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE transaction_lines (
        id TEXT PRIMARY KEY,
        transaction_id TEXT NOT NULL,
        description TEXT NOT NULL,
        quantity REAL NOT NULL,
        selling_price_minor INTEGER NOT NULL,
        actual_cost_minor INTEGER,
        FOREIGN KEY(transaction_id) REFERENCES transactions(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_transaction_lines_transaction_id '
      'ON transaction_lines(transaction_id)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_created_at ON transactions(created_at)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_customer_id ON transactions(customer_id)',
    );
    await db.execute('''
      CREATE TABLE customers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE products (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        selling_price_minor INTEGER NOT NULL,
        cost_price_minor INTEGER,
        category TEXT,
        barcode TEXT
      )
    ''');
    await _createInstitutionSchema(db);
    await _createAcademicSchema(db);
    await _createClinicalSchema(db);
    await _createInventorySchema(db);
    await SqliteStaffRepository.createSchema(db);
    await SqliteCashCloseRepository.createSchema(db);
    await SqliteKeyValueSettings.createSchema(db);
    await SqliteLoyaltyRepository.createSchema(db);
    await SqliteOrgRepository.createSchema(db);
  }

  /// Shop stock (schema v7): append-only product stock movements.
  static Future<void> _createInventorySchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE shop_stock_movements (
        id TEXT PRIMARY KEY,
        product_id TEXT NOT NULL,
        quantity REAL NOT NULL CHECK (quantity <> 0),
        kind TEXT NOT NULL,
        at INTEGER NOT NULL,
        note TEXT,
        transaction_id TEXT
      )
    ''');
    await db.execute('CREATE INDEX idx_shop_stock_product ON shop_stock_movements(product_id)');
  }

  /// Clinic records (schema v6): medicine store, stock movements and
  /// prescriptions. Additive only.
  static Future<void> _createClinicalSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE clinic_medicines (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        strength TEXT,
        form TEXT NOT NULL,
        unit_price_minor INTEGER NOT NULL CHECK (unit_price_minor >= 0),
        reorder_level INTEGER NOT NULL DEFAULT 0,
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE clinic_stock_movements (
        id TEXT PRIMARY KEY,
        medicine_id TEXT NOT NULL,
        quantity INTEGER NOT NULL CHECK (quantity <> 0),
        kind TEXT NOT NULL,
        at INTEGER NOT NULL,
        note TEXT,
        prescription_id TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE clinic_prescriptions (
        id TEXT PRIMARY KEY,
        person_id TEXT NOT NULL,
        issued_at INTEGER NOT NULL,
        doctor TEXT,
        complaints TEXT,
        diagnosis TEXT,
        advice TEXT,
        follow_up_on INTEGER,
        dispensed_at INTEGER,
        items TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_clinic_movements_medicine ON clinic_stock_movements(medicine_id)');
    await db.execute('CREATE INDEX idx_clinic_prescriptions_person ON clinic_prescriptions(person_id)');
  }

  /// School records (schema v5): notices, routine, exams, marks and
  /// certificates. Additive only.
  static Future<void> _createAcademicSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE acad_notices (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        published_at INTEGER NOT NULL,
        group_id TEXT,
        pinned INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE acad_routine (
        id TEXT PRIMARY KEY,
        group_id TEXT NOT NULL,
        weekday INTEGER NOT NULL CHECK (weekday BETWEEN 1 AND 7),
        start_minute INTEGER NOT NULL,
        end_minute INTEGER NOT NULL,
        subject TEXT NOT NULL,
        teacher TEXT,
        room TEXT,
        CHECK (start_minute >= 0 AND end_minute > start_minute AND end_minute <= 1440)
      )
    ''');
    await db.execute('''
      CREATE TABLE acad_exams (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        held_on INTEGER NOT NULL,
        group_id TEXT,
        subjects TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE acad_marks (
        exam_id TEXT NOT NULL,
        person_id TEXT NOT NULL,
        subject TEXT NOT NULL,
        obtained REAL NOT NULL CHECK (obtained >= 0),
        PRIMARY KEY (exam_id, person_id, subject)
      )
    ''');
    await db.execute('''
      CREATE TABLE acad_certificates (
        id TEXT PRIMARY KEY,
        person_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        serial TEXT NOT NULL UNIQUE,
        issued_on INTEGER NOT NULL,
        text TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_acad_routine_group ON acad_routine(group_id)');
    await db.execute('CREATE INDEX idx_acad_certificates_person ON acad_certificates(person_id)');
  }

  /// Institution workspace tables (schema v4). Additive only: no existing
  /// table or row is changed by this migration.
  static Future<void> _createInstitutionSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE inst_groups (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        note TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE inst_people (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        phone TEXT,
        guardian_name TEXT,
        group_id TEXT,
        identifier TEXT,
        note TEXT,
        active INTEGER NOT NULL DEFAULT 1,
        program_id TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE inst_attendance (
        person_id TEXT NOT NULL,
        day INTEGER NOT NULL,
        status TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (person_id, day)
      )
    ''');
    await db.execute('''
      CREATE TABLE inst_charges (
        id TEXT PRIMARY KEY,
        person_id TEXT NOT NULL,
        amount_minor INTEGER NOT NULL,
        purpose TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        due_at INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE inst_collections (
        id TEXT PRIMARY KEY,
        person_id TEXT NOT NULL,
        amount_minor INTEGER NOT NULL,
        purpose TEXT NOT NULL,
        method TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE inst_appointments (
        id TEXT PRIMARY KEY,
        person_id TEXT NOT NULL,
        scheduled_at INTEGER NOT NULL,
        status TEXT NOT NULL,
        note TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE inst_programs (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        duration_months INTEGER NOT NULL,
        course_fee_minor INTEGER NOT NULL,
        installments INTEGER NOT NULL,
        admission_fee_minor INTEGER NOT NULL DEFAULT 0,
        note TEXT,
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('CREATE INDEX idx_inst_people_group ON inst_people(group_id)');
    await db.execute('CREATE INDEX idx_inst_people_program ON inst_people(program_id)');
    await db.execute('CREATE INDEX idx_inst_attendance_day ON inst_attendance(day)');
    await db.execute('CREATE INDEX idx_inst_charges_person ON inst_charges(person_id)');
    await db.execute('CREATE INDEX idx_inst_collections_person ON inst_collections(person_id)');
    await db.execute('CREATE INDEX idx_inst_collections_created ON inst_collections(created_at)');
    await db.execute('CREATE INDEX idx_inst_appointments_time ON inst_appointments(scheduled_at)');
  }

  static Future<void> _upgradeSchema(
    DatabaseExecutor db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE transactions ADD COLUMN currency_code TEXT NOT NULL DEFAULT 'BDT'",
      );
      await db.execute(
        'CREATE INDEX idx_transactions_customer_id ON transactions(customer_id)',
      );
    }
    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE customers (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          phone TEXT
        )
      ''');
      await db.execute('''
        CREATE TABLE products (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          selling_price_minor INTEGER NOT NULL,
          cost_price_minor INTEGER,
          category TEXT
        )
      ''');
    }
    if (oldVersion < 4) {
      await _createInstitutionSchema(db);
    }
    if (oldVersion < 5) {
      await _createAcademicSchema(db);
    }
    if (oldVersion < 6) {
      await _createClinicalSchema(db);
    }
    if (oldVersion < 7) {
      await _createInventorySchema(db);
    }
    if (oldVersion < 8) {
      // Expense heads for the shared accounts report. Additive: older
      // expenses keep a null head and report under "other".
      await db.execute('ALTER TABLE transactions ADD COLUMN category TEXT');
    }
    if (oldVersion < 9) {
      await SqliteStaffRepository.createSchema(db);
    }
    if (oldVersion < 10) {
      await SqliteCashCloseRepository.createSchema(db);
    }
    if (oldVersion < 11) {
      // Barcodes for counter scanning. Additive: older products have none.
      await db.execute('ALTER TABLE products ADD COLUMN barcode TEXT');
    }
    if (oldVersion < 12) {
      await SqliteKeyValueSettings.createSchema(db);
    }
    if (oldVersion < 13) {
      await SqliteLoyaltyRepository.createSchema(db);
    }
    if (oldVersion < 14) {
      await SqliteOrgRepository.createSchema(db);
    }
  }

  @override
  Future<void> saveBusinessProfile(BusinessProfile profile) async {
    await _db.insert(
      'business_profile',
      {
        'id': profile.id,
        'name': profile.name,
        'workspace_kind': profile.workspaceKind.name,
        'business_type': profile.businessType.name,
        'subtype': profile.subtype,
        'phone': profile.phone,
        'address': profile.address,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<BusinessProfile?> loadBusinessProfile() async {
    final rows = await _db.query('business_profile', limit: 1);
    if (rows.isEmpty) return null;
    final row = rows.first;
    return BusinessProfile(
      id: row['id']! as String,
      name: row['name']! as String,
      workspaceKind: WorkspaceKind.values.byName(row['workspace_kind']! as String),
      businessType: BusinessType.values.byName(row['business_type']! as String),
      subtype: row['subtype'] as String?,
      phone: row['phone'] as String?,
      address: row['address'] as String?,
    );
  }

  @override
  Future<void> saveTransaction(TransactionRecord transaction) async {
    if (transaction.lines.isEmpty) {
      throw ArgumentError('A transaction must contain at least one line.');
    }
    await _db.transaction((txn) async {
      await txn.insert(
        'transactions',
        {
          'id': transaction.id,
          'type': transaction.type.name,
          'created_at': transaction.createdAt.millisecondsSinceEpoch,
          'customer_id': transaction.customerId,
          'reference': transaction.reference,
          'note': transaction.note,
          'payment_status': transaction.paymentStatus.name,
          'payment_method': transaction.paymentMethod?.name,
          'paid_minor': transaction.paidMinor,
          'currency_code': 'BDT',
          'category': transaction.category,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete(
        'transaction_lines',
        where: 'transaction_id = ?',
        whereArgs: [transaction.id],
      );
      for (final line in transaction.lines) {
        await txn.insert('transaction_lines', {
          'id': line.id,
          'transaction_id': transaction.id,
          'description': line.description,
          'quantity': line.quantity,
          'selling_price_minor': line.sellingPriceMinor,
          'actual_cost_minor': line.actualCostMinor,
        });
      }
    });
  }

  @override
  Future<List<TransactionRecord>> loadTransactions() async {
    final rows = await _db.query('transactions', orderBy: 'created_at DESC');
    final result = <TransactionRecord>[];
    for (final row in rows) {
      final lineRows = await _db.query(
        'transaction_lines',
        where: 'transaction_id = ?',
        whereArgs: [row['id']],
      );
      result.add(TransactionRecord(
        id: row['id']! as String,
        type: TransactionType.values.byName(row['type']! as String),
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        customerId: row['customer_id'] as String?,
        reference: row['reference'] as String?,
        note: row['note'] as String?,
        paymentStatus: PaymentStatus.values.byName(row['payment_status']! as String),
        paymentMethod: row['payment_method'] == null
            ? null
            : PaymentMethod.values.byName(row['payment_method']! as String),
        paidMinor: row['paid_minor']! as int,
        category: row['category'] as String?,
        lines: lineRows.map((line) => TransactionLine(
          id: line['id']! as String,
          description: line['description']! as String,
          quantity: (line['quantity']! as num).toDouble(),
          sellingPriceMinor: line['selling_price_minor']! as int,
          actualCostMinor: line['actual_cost_minor'] as int?,
        )).toList(),
      ));
    }
    return result;
  }

  @override
  Future<void> saveCustomer(Customer customer) async {
    await _db.insert(
      'customers',
      {'id': customer.id, 'name': customer.name, 'phone': customer.phone},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteCustomer(String id) async {
    await _db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<List<Customer>> getCustomers() async {
    final rows = await _db.query('customers', orderBy: 'name ASC');
    return rows
        .map((r) => Customer(
              id: r['id']! as String,
              name: r['name']! as String,
              phone: r['phone'] as String?,
            ))
        .toList();
  }

  @override
  Future<Customer?> getCustomer(String id) async {
    final rows = await _db.query('customers', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return Customer(
      id: r['id']! as String,
      name: r['name']! as String,
      phone: r['phone'] as String?,
    );
  }

  @override
  Future<void> saveProduct(Product product) async {
    await _db.insert(
      'products',
      {
        'id': product.id,
        'name': product.name,
        'selling_price_minor': product.sellingPriceMinor,
        'cost_price_minor': product.costPriceMinor,
        'category': product.category,
        'barcode': product.barcode,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteProduct(String id) async {
    await _db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<List<Product>> getProducts() async {
    final rows = await _db.query('products', orderBy: 'name ASC');
    return rows
        .map((r) => Product(
              id: r['id']! as String,
              name: r['name']! as String,
              sellingPriceMinor: r['selling_price_minor']! as int,
              costPriceMinor: r['cost_price_minor'] as int?,
              category: r['category'] as String?,
              barcode: r['barcode'] as String?,
            ))
        .toList();
  }

  @override
  Future<Product?> getProduct(String id) async {
    final rows = await _db.query('products', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return Product(
      id: r['id']! as String,
      name: r['name']! as String,
      sellingPriceMinor: r['selling_price_minor']! as int,
      costPriceMinor: r['cost_price_minor'] as int?,
      category: r['category'] as String?,
      barcode: r['barcode'] as String?,
    );
  }

  @override
  Future<Map<String, dynamic>> getFinancialSummary({
    DateTime? from,
    DateTime? to,
  }) async => summarizeTransactions(await loadTransactions(), from: from, to: to);

  Future<void> close() => _db.close();
}
