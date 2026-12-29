import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import '../../core/errors/inventory_exceptions.dart';
import '../../core/utils/pin_hasher.dart';
import 'remote_datasource.dart';

class LocalDemoDataSource implements RemoteDataSource {
  Database? _db;
  bool _initialized = false;

  /// Permite pasar una base de datos en memoria para pruebas unitarias.
  LocalDemoDataSource({Database? database}) : _db = database;

  Future<Database> _getDb() async {
    if (_db != null) return _db!;

    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, 'demo_local_inventory.sqlite'));
    _db = sqlite3.open(file.path);
    return _db!;
  }

  void close() {
    _db?.close();
    _db = null;
    _initialized = false;
  }

  Future<void> initializeSchema() async {
    if (_initialized) return;

    final db = await _getDb();
    db.execute('PRAGMA journal_mode = WAL');

    // 1. Tablas principales (mismo esquema que producción)
    db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        pin_hash TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'operador',
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    db.execute('''
      CREATE TABLE IF NOT EXISTS products (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        unit TEXT NOT NULL,
        sku TEXT,
        min_stock REAL DEFAULT 5.0,
        is_active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    db.execute('''
      CREATE TABLE IF NOT EXISTS stock (
        product_id TEXT PRIMARY KEY,
        current_quantity REAL NOT NULL DEFAULT 0.0,
        last_updated TEXT NOT NULL
      )
    ''');

    db.execute('''
      CREATE TABLE IF NOT EXISTS transactions (
        id TEXT PRIMARY KEY,
        timestamp TEXT NOT NULL,
        type TEXT NOT NULL,
        category TEXT DEFAULT 'Sin Definir',
        description TEXT,
        user_id TEXT
      )
    ''');

    db.execute('''
      CREATE TABLE IF NOT EXISTS transaction_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        transaction_id TEXT NOT NULL,
        product_id TEXT NOT NULL,
        product_name TEXT NOT NULL,
        quantity REAL NOT NULL
      )
    ''');

    db.execute('''
      CREATE TABLE IF NOT EXISTS demo_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    // 2. Los 6 índices B-Tree
    const indexes = [
      'CREATE INDEX IF NOT EXISTS idx_tx_items_tx_id ON transaction_items(transaction_id)',
      'CREATE INDEX IF NOT EXISTS idx_tx_timestamp ON transactions(timestamp DESC)',
      'CREATE INDEX IF NOT EXISTS idx_tx_type_timestamp ON transactions(type, timestamp DESC)',
      'CREATE INDEX IF NOT EXISTS idx_tx_category ON transactions(category)',
      'CREATE INDEX IF NOT EXISTS idx_tx_user_id ON transactions(user_id)',
      'CREATE INDEX IF NOT EXISTS idx_stock_prod_id ON stock(product_id)',
    ];
    for (final sql in indexes) {
      db.execute(sql);
    }

    // 3. Datos semilla (solo en el primer arranque)
    final metaRs = db.select(
      "SELECT value FROM demo_meta WHERE key = 'seeded' LIMIT 1",
    );
    if (metaRs.isEmpty) {
      _seedDemoData(db);
    }

    _initialized = true;
  }

  void _seedDemoData(Database db) {
    final now = DateTime.now();
    final nowIso = now.toIso8601String();
    final earlierTodayIso = now
        .subtract(const Duration(minutes: 45))
        .toIso8601String();
    final yesterdayIso = now
        .subtract(const Duration(days: 1))
        .toIso8601String();

    db.execute('BEGIN IMMEDIATE');
    try {
      // Usuarios iniciales: Admin (PIN 1234) y Operador (PIN 0000)
      db.execute(
        '''
        INSERT INTO users (id, name, pin_hash, role, is_active, created_at)
        VALUES (?, ?, ?, ?, 1, ?)
        ''',
        [
          'user-admin-demo',
          'Administrador',
          PinHasher.hashPin('1234'),
          'admin',
          nowIso,
        ],
      );
      db.execute(
        '''
        INSERT INTO users (id, name, pin_hash, role, is_active, created_at)
        VALUES (?, ?, ?, ?, 1, ?)
        ''',
        [
          'user-operador-demo',
          'Operador Demo',
          PinHasher.hashPin('0000'),
          'operador',
          nowIso,
        ],
      );

      // Catálogo genérico de muestra (cubre estados OK, BAJO y AGOTADO)
      final sampleProducts = [
        {
          'id': 'prod-demo-01',
          'name': 'Caja de Cartón #4',
          'unit': 'unidad',
          'sku': 'EMP-001',
          'min_stock': 20.0,
          'qty': 85.0,
        },
        {
          'id': 'prod-demo-02',
          'name': 'Cinta de Embalaje 48mm',
          'unit': 'rollo',
          'sku': 'EMP-002',
          'min_stock': 15.0,
          'qty': 10.0, // BAJO
        },
        {
          'id': 'prod-demo-03',
          'name': 'Film Stretch Industrial',
          'unit': 'rollo',
          'sku': 'EMP-003',
          'min_stock': 10.0,
          'qty': 24.0,
        },
        {
          'id': 'prod-demo-04',
          'name': 'Paleta de Madera Estándar',
          'unit': 'unidad',
          'sku': 'LOG-001',
          'min_stock': 12.0,
          'qty': 36.0,
        },
        {
          'id': 'prod-demo-05',
          'name': 'Guantes de Seguridad',
          'unit': 'par',
          'sku': 'SEG-001',
          'min_stock': 10.0,
          'qty': 0.0, // AGOTADO
        },
        {
          'id': 'prod-demo-06',
          'name': 'Etiquetas Térmicas 4x6',
          'unit': 'rollo',
          'sku': 'OFI-001',
          'min_stock': 8.0,
          'qty': 6.0, // BAJO
        },
        {
          'id': 'prod-demo-07',
          'name': 'Tornillo Hexagonal 3/8',
          'unit': 'caja',
          'sku': 'FER-001',
          'min_stock': 5.0,
          'qty': 18.0,
        },
        {
          'id': 'prod-demo-08',
          'name': 'Bombillo LED 18W',
          'unit': 'unidad',
          'sku': 'MAN-001',
          'min_stock': 10.0,
          'qty': 42.0,
        },
      ];

      for (final prod in sampleProducts) {
        db.execute(
          '''
          INSERT INTO products (id, name, unit, sku, min_stock, is_active)
          VALUES (?, ?, ?, ?, ?, 1)
          ''',
          [
            prod['id'],
            prod['name'],
            prod['unit'],
            prod['sku'],
            prod['min_stock'],
          ],
        );
        db.execute(
          '''
          INSERT INTO stock (product_id, current_quantity, last_updated)
          VALUES (?, ?, ?)
          ''',
          [prod['id'], prod['qty'], nowIso],
        );
      }

      // Movimientos iniciales de ejemplo
      db.execute(
        '''
        INSERT INTO transactions (id, timestamp, type, category, description, user_id)
        VALUES (?, ?, ?, ?, ?, ?)
        ''',
        [
          'tx-demo-01',
          yesterdayIso,
          'inbound',
          'Compra',
          'Recepción inicial de proveedor (muestra)',
          'user-admin-demo',
        ],
      );
      db.execute(
        '''
        INSERT INTO transaction_items (transaction_id, product_id, product_name, quantity)
        VALUES (?, ?, ?, ?)
        ''',
        ['tx-demo-01', 'prod-demo-01', 'Caja de Cartón #4', 100.0],
      );
      db.execute(
        '''
        INSERT INTO transaction_items (transaction_id, product_id, product_name, quantity)
        VALUES (?, ?, ?, ?)
        ''',
        ['tx-demo-01', 'prod-demo-03', 'Film Stretch Industrial', 24.0],
      );

      db.execute(
        '''
        INSERT INTO transactions (id, timestamp, type, category, description, user_id)
        VALUES (?, ?, ?, ?, ?, ?)
        ''',
        [
          'tx-demo-02',
          earlierTodayIso,
          'outbound',
          'Despacho',
          'Salida de ejemplo para operación interna',
          'user-operador-demo',
        ],
      );
      db.execute(
        '''
        INSERT INTO transaction_items (transaction_id, product_id, product_name, quantity)
        VALUES (?, ?, ?, ?)
        ''',
        ['tx-demo-02', 'prod-demo-01', 'Caja de Cartón #4', 15.0],
      );

      db.execute("INSERT INTO demo_meta (key, value) VALUES ('seeded', '1')");

      db.execute('COMMIT');
    } catch (_) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
      rethrow;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchUsers({
    bool onlyActive = true,
  }) async {
    await initializeSchema();
    final db = await _getDb();
    final sql = onlyActive
        ? 'SELECT id, name, role, is_active, created_at FROM users WHERE is_active = 1 ORDER BY name ASC'
        : 'SELECT id, name, role, is_active, created_at FROM users ORDER BY is_active DESC, name ASC';

    final rs = db.select(sql);
    return rs
        .map(
          (r) => <String, dynamic>{
            'id': r['id'],
            'name': r['name'],
            'role': r['role'],
            'is_active': r['is_active'] == 1,
            'created_at': r['created_at'],
          },
        )
        .toList();
  }

  @override
  Future<Map<String, dynamic>?> verifyUserPin(
    String userId,
    String pinHash,
  ) async {
    await initializeSchema();
    final db = await _getDb();
    final rs = db.select(
      'SELECT id, name, role, is_active, created_at FROM users WHERE id = ? AND pin_hash = ? AND is_active = 1 LIMIT 1',
      [userId, pinHash],
    );
    if (rs.isEmpty) return null;
    final r = rs.first;
    return <String, dynamic>{
      'id': r['id'],
      'name': r['name'],
      'role': r['role'],
      'is_active': r['is_active'] == 1,
      'created_at': r['created_at'],
    };
  }

  @override
  Future<void> upsertUser(Map<String, dynamic> u) async {
    await initializeSchema();
    final db = await _getDb();
    final isActiveInt = (u['is_active'] ?? true) == true ? 1 : 0;

    if (u['pin_hash'] != null) {
      db.execute(
        '''
        INSERT INTO users (id, name, pin_hash, role, is_active, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          pin_hash = excluded.pin_hash,
          role = excluded.role,
          is_active = excluded.is_active
        ''',
        [
          u['id'],
          u['name'],
          u['pin_hash'],
          u['role'],
          isActiveInt,
          u['created_at'] ?? DateTime.now().toIso8601String(),
        ],
      );
    } else {
      db.execute(
        '''
        UPDATE users
        SET name = ?, role = ?, is_active = ?
        WHERE id = ?
        ''',
        [u['name'], u['role'], isActiveInt, u['id']],
      );
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchProducts() async {
    await initializeSchema();
    final db = await _getDb();
    final rs = db.select('SELECT * FROM products ORDER BY name ASC');
    return rs
        .map(
          (row) => <String, dynamic>{
            'id': row['id'],
            'name': row['name'],
            'unit': row['unit'],
            'sku': row['sku'],
            'min_stock': (row['min_stock'] as num?)?.toDouble(),
            'is_active': row['is_active'] == 1,
          },
        )
        .toList();
  }

  @override
  Future<void> uploadProduct(Map<String, dynamic> prod) async {
    await initializeSchema();
    final db = await _getDb();
    final isActiveInt = (prod['is_active'] ?? true) == true ? 1 : 0;

    db.execute(
      '''
      INSERT INTO products (id, name, unit, sku, min_stock, is_active)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        unit = excluded.unit,
        sku = excluded.sku,
        min_stock = excluded.min_stock,
        is_active = excluded.is_active
      ''',
      [
        prod['id'],
        prod['name'],
        prod['unit'],
        prod['sku'],
        prod['min_stock'] ?? 5.0,
        isActiveInt,
      ],
    );
  }

  @override
  Future<Map<String, double>> uploadTransaction(
    Map<String, dynamic> txJson,
  ) async {
    await initializeSchema();
    final db = await _getDb();
    final Map<String, double> reconciledStock = {};
    final nowIso = DateTime.now().toIso8601String();

    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(
        '''
        INSERT INTO transactions (id, timestamp, type, category, description, user_id)
        VALUES (?, ?, ?, ?, ?, ?)
        ''',
        [
          txJson['id'],
          txJson['timestamp'],
          txJson['type'],
          txJson['category'] ?? 'Sin Definir',
          txJson['description'],
          txJson['user_id'],
        ],
      );

      final isInbound = txJson['type'] == 'inbound';
      final items = txJson['items'] as List<dynamic>;

      for (final item in items) {
        final productId = item['product_id'].toString();
        final productName = item['product_name'].toString();
        final qty = (item['quantity'] as num).toDouble();

        if (!isInbound) {
          final currentRs = db.select(
            'SELECT current_quantity FROM stock WHERE product_id = ?',
            [productId],
          );
          final currentAvail = currentRs.isNotEmpty
              ? (currentRs.first['current_quantity'] as num).toDouble()
              : 0.0;

          if (currentAvail < qty) {
            throw InsufficientStockException(
              productName: productName,
              available: currentAvail,
              requested: qty,
            );
          }
        }

        db.execute(
          '''
          INSERT INTO transaction_items (transaction_id, product_id, product_name, quantity)
          VALUES (?, ?, ?, ?)
          ''',
          [txJson['id'], productId, productName, qty],
        );

        db.execute(
          '''
          INSERT INTO stock (product_id, current_quantity, last_updated)
          VALUES (?, ?, ?)
          ON CONFLICT(product_id) DO UPDATE SET
            current_quantity = current_quantity ${isInbound ? '+' : '-'} ?,
            last_updated = ?
          ''',
          [productId, isInbound ? qty : 0.0, nowIso, qty, nowIso],
        );

        final updatedRs = db.select(
          'SELECT current_quantity FROM stock WHERE product_id = ?',
          [productId],
        );
        if (updatedRs.isNotEmpty) {
          reconciledStock[productId] =
              (updatedRs.first['current_quantity'] as num).toDouble();
        }
      }

      db.execute('COMMIT');
      return reconciledStock;
    } catch (e) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
      if (e is InsufficientStockException) rethrow;
      throw Exception('Error al registrar la transacción local: $e');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchStockStatus() async {
    await initializeSchema();
    final db = await _getDb();
    final rs = db.select('SELECT * FROM stock');
    return rs
        .map(
          (row) => <String, dynamic>{
            'product_id': row['product_id'],
            'current_quantity': (row['current_quantity'] as num).toDouble(),
            'last_updated': row['last_updated'],
          },
        )
        .toList();
  }

  @override
  Future<Map<String, dynamic>> fetchTransactionsPaginated({
    required int limit,
    required int offset,
    String? type,
    String? category,
    String? searchQuery,
  }) async {
    await initializeSchema();
    final db = await _getDb();
    final List<String> conditions = [];
    final List<Object?> args = [];

    if (type != null && type.isNotEmpty) {
      conditions.add('t.type = ?');
      args.add(type);
    }

    if (category != null && category.isNotEmpty) {
      conditions.add("COALESCE(t.category, 'Sin Definir') = ?");
      args.add(category);
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final pattern = '%${searchQuery.trim()}%';
      conditions.add(
        '(LOWER(t.description) LIKE LOWER(?) OR '
        't.id IN ('
        'SELECT ti.transaction_id FROM transaction_items ti '
        'WHERE LOWER(ti.product_name) LIKE LOWER(?)'
        '))',
      );
      args.add(pattern);
      args.add(pattern);
    }

    final whereClause = conditions.isEmpty
        ? ''
        : 'WHERE ${conditions.join(' AND ')}';

    final countRs = db.select(
      'SELECT COUNT(*) as total FROM transactions t $whereClause',
      args,
    );
    final int totalCount = countRs.isNotEmpty
        ? (countRs.first['total'] as num).toInt()
        : 0;

    if (totalCount == 0) {
      return {'total': 0, 'transactions': <Map<String, dynamic>>[]};
    }

    final txsRs = db.select(
      '''
      SELECT t.* FROM transactions t
      $whereClause
      ORDER BY t.timestamp DESC
      LIMIT ? OFFSET ?
      ''',
      [...args, limit, offset],
    );

    if (txsRs.isEmpty) {
      return {'total': totalCount, 'transactions': <Map<String, dynamic>>[]};
    }

    final txIds = txsRs.map((r) => r['id'].toString()).toList();
    final placeholders = List.filled(txIds.length, '?').join(',');
    final itemsRs = db.select(
      'SELECT * FROM transaction_items WHERE transaction_id IN ($placeholders)',
      txIds,
    );

    return {
      'total': totalCount,
      'transactions': _groupTransactionsWithItems(txsRs, itemsRs),
    };
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDailyMovementsSummary({
    required String datePrefix,
    required String type,
    String? category,
  }) async {
    await initializeSchema();
    final db = await _getDb();
    final startOfDay = '${datePrefix}T00:00:00';
    final endOfDay = '${datePrefix}T23:59:59.999999';

    final List<Object?> args = [type, startOfDay, endOfDay];
    String categoryClause = '';

    if (category != null && category.isNotEmpty) {
      categoryClause = "AND COALESCE(t.category, 'Sin Definir') = ?";
      args.add(category);
    }

    final rs = db.select('''
      SELECT
        ti.product_id,
        ti.product_name,
        COALESCE(p.unit, 'unidad') as unit,
        p.sku,
        SUM(ti.quantity) as total_quantity
      FROM transactions t
      INNER JOIN transaction_items ti ON ti.transaction_id = t.id
      LEFT JOIN products p ON p.id = ti.product_id
      WHERE t.type = ? AND t.timestamp >= ? AND t.timestamp <= ? $categoryClause
      GROUP BY ti.product_id, ti.product_name, p.unit, p.sku
      HAVING total_quantity > 0
      ORDER BY ti.product_name ASC
      ''', args);

    return rs
        .map(
          (row) => <String, dynamic>{
            'product_id': row['product_id'],
            'product_name': row['product_name'],
            'unit': row['unit'] ?? 'unidad',
            'sku': row['sku'],
            'total_quantity': (row['total_quantity'] as num).toDouble(),
          },
        )
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> fetchTransactionsOlderThan(
    String cutoffIso,
  ) async {
    await initializeSchema();
    final db = await _getDb();
    final txsRs = db.select(
      'SELECT * FROM transactions WHERE timestamp < ? ORDER BY timestamp ASC',
      [cutoffIso],
    );

    if (txsRs.isEmpty) return [];

    final itemsRs = db.select(
      '''
      SELECT ti.* FROM transaction_items ti
      INNER JOIN transactions t ON t.id = ti.transaction_id
      WHERE t.timestamp < ?
      ''',
      [cutoffIso],
    );

    return _groupTransactionsWithItems(txsRs, itemsRs);
  }

  @override
  Future<int> deleteTransactionsOlderThan(String cutoffIso) async {
    await initializeSchema();
    final db = await _getDb();

    db.execute('BEGIN IMMEDIATE');
    try {
      final countRs = db.select(
        'SELECT COUNT(*) as total FROM transactions WHERE timestamp < ?',
        [cutoffIso],
      );
      final int deletedCount = countRs.isNotEmpty
          ? (countRs.first['total'] as num).toInt()
          : 0;

      if (deletedCount == 0) {
        db.execute('ROLLBACK');
        return 0;
      }

      db.execute(
        '''
        DELETE FROM transaction_items
        WHERE transaction_id IN (
          SELECT id FROM transactions WHERE timestamp < ?
        )
        ''',
        [cutoffIso],
      );

      db.execute('DELETE FROM transactions WHERE timestamp < ?', [cutoffIso]);

      db.execute('COMMIT');
      return deletedCount;
    } catch (e) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
      throw Exception('Error al purgar movimientos antiguos locales: $e');
    }
  }

  static List<Map<String, dynamic>> _groupTransactionsWithItems(
    ResultSet txs,
    ResultSet items,
  ) {
    final Map<String, List<Map<String, dynamic>>> itemsGroupedByTx = {};

    for (final item in items) {
      final txId = item['transaction_id'].toString();
      itemsGroupedByTx
          .putIfAbsent(txId, () => [])
          .add(Map<String, dynamic>.from(item));
    }

    return txs.map((tx) {
      final txId = tx['id'].toString();
      final txItems = itemsGroupedByTx[txId] ?? [];

      return <String, dynamic>{
        'id': tx['id'],
        'timestamp': tx['timestamp'],
        'type': tx['type'],
        'category': tx['category'] ?? 'Sin Definir',
        'description': tx['description'],
        'user_id': tx['user_id'],
        'items': txItems
            .map(
              (i) => <String, dynamic>{
                'product_id': i['product_id'],
                'product_name': i['product_name'],
                'quantity': (i['quantity'] as num).toDouble(),
              },
            )
            .toList(),
      };
    }).toList();
  }
}
