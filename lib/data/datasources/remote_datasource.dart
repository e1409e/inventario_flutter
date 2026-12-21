import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:libsql_dart/libsql_dart.dart';
import '../../core/errors/inventory_exceptions.dart';

abstract class RemoteDataSource {
  // --- USUARIOS ---
  Future<List<Map<String, dynamic>>> fetchUsers({bool onlyActive = true});
  Future<Map<String, dynamic>?> verifyUserPin(String userId, String pinHash);
  Future<void> upsertUser(Map<String, dynamic> userJson);

  // --- CATÁLOGO ---
  Future<List<Map<String, dynamic>>> fetchProducts();
  Future<void> uploadProduct(Map<String, dynamic> productJson);

  // --- STOCK Y MOVIMIENTOS ---
  Future<Map<String, double>> uploadTransaction(
    Map<String, dynamic> transactionJson,
  );
  Future<List<Map<String, dynamic>>> fetchStockStatus();
  Future<Map<String, dynamic>> fetchTransactionsPaginated({
    required int limit,
    required int offset,
    String? type,
    String? category,
    String? searchQuery,
  });
  Future<List<Map<String, dynamic>>> fetchDailyMovementsSummary({
    required String datePrefix,
    required String type,
    String? category,
  });

  // --- MANTENIMIENTO ---
  Future<List<Map<String, dynamic>>> fetchTransactionsOlderThan(
    String cutoffIso,
  );
  Future<int> deleteTransactionsOlderThan(String cutoffIso);
}

class TursoDataSource implements RemoteDataSource {
  final LibsqlClient _client;

  TursoDataSource(this._client);

  static String hashPin(String pin) {
    final bytes = utf8.encode('tripleaaa_warehouse_v1:$pin');
    return sha256.convert(bytes).toString();
  }

  // --- USUARIOS ---

  @override
  Future<List<Map<String, dynamic>>> fetchUsers({
    bool onlyActive = true,
  }) async {
    final sql = onlyActive
        ? 'SELECT id, name, role, is_active, created_at FROM users WHERE is_active = 1 ORDER BY name ASC'
        : 'SELECT id, name, role, is_active, created_at FROM users ORDER BY is_active DESC, name ASC';

    final rs = await _client.query(sql);
    return rs
        .map(
          (r) => {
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
    final rs = await _client.query(
      'SELECT id, name, role, is_active, created_at FROM users WHERE id = ? AND pin_hash = ? AND is_active = 1 LIMIT 1',
      positional: [userId, pinHash],
    );
    if (rs.isEmpty) return null;
    final r = rs.first;
    return {
      'id': r['id'],
      'name': r['name'],
      'role': r['role'],
      'is_active': r['is_active'] == 1,
      'created_at': r['created_at'],
    };
  }

  @override
  Future<void> upsertUser(Map<String, dynamic> u) async {
    if (u['pin_hash'] != null) {
      await _client.execute(
        '''
        INSERT INTO users (id, name, pin_hash, role, is_active, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          pin_hash = excluded.pin_hash,
          role = excluded.role,
          is_active = excluded.is_active
        ''',
        positional: [
          u['id'],
          u['name'],
          u['pin_hash'],
          u['role'] ?? 'operador',
          (u['is_active'] ?? true) ? 1 : 0,
          u['created_at'] ?? DateTime.now().toIso8601String(),
        ],
      );
    } else {
      await _client.execute(
        '''
        UPDATE users
        SET name = ?, role = ?, is_active = ?
        WHERE id = ?
        ''',
        positional: [
          u['name'],
          u['role'] ?? 'operador',
          (u['is_active'] ?? true) ? 1 : 0,
          u['id'],
        ],
      );
    }
  }

  // --- CATÁLOGO ---

  @override
  Future<List<Map<String, dynamic>>> fetchProducts() async {
    final rs = await _client.query('SELECT * FROM products ORDER BY name ASC');
    return rs
        .map(
          (row) => {
            'id': row['id'],
            'name': row['name'],
            'unit': row['unit'],
            'sku': row['sku'],
            'min_stock': row['min_stock'],
            'is_active': row['is_active'] == 1,
          },
        )
        .toList();
  }

  @override
  Future<void> uploadProduct(Map<String, dynamic> p) async {
    await _client.execute(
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
      positional: [
        p['id'],
        p['name'],
        p['unit'],
        p['sku'],
        p['min_stock'] ?? 5.0,
        (p['is_active'] ?? true) ? 1 : 0,
      ],
    );
  }

  // --- STOCK Y MOVIMIENTOS ---

  @override
  Future<Map<String, double>> uploadTransaction(
    Map<String, dynamic> txJson,
  ) async {
    final tx = await _client.transaction();
    final Map<String, double> reconciledStock = {};
    final nowIso = DateTime.now().toIso8601String();

    try {
      // Ajustado al schema actual de transactions (sin columna user_id)
      await tx.execute(
        '''
        INSERT INTO transactions (id, timestamp, type, category, description)
        VALUES (?, ?, ?, ?, ?)
        ''',
        positional: [
          txJson['id'],
          txJson['timestamp'],
          txJson['type'],
          txJson['category'] ?? 'Sin Definir',
          txJson['description'],
        ],
      );

      final isInbound = txJson['type'] == 'inbound';
      final items = txJson['items'] as List<dynamic>;

      for (final item in items) {
        final productId = item['product_id'].toString();
        final productName = item['product_name'].toString();
        final qty = (item['quantity'] as num).toDouble();

        // Validación atómica de saldo en Turso para salidas (protege lectura de Vercel)
        if (!isInbound) {
          final currentRs = await tx.query(
            'SELECT current_quantity FROM stock WHERE product_id = ?',
            positional: [productId],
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

        await tx.execute(
          '''
          INSERT INTO transaction_items (transaction_id, product_id, product_name, quantity)
          VALUES (?, ?, ?, ?)
          ''',
          positional: [txJson['id'], productId, productName, qty],
        );

        await tx.execute(
          '''
          INSERT INTO stock (product_id, current_quantity, last_updated)
          VALUES (?, ?, ?)
          ON CONFLICT(product_id) DO UPDATE SET
            current_quantity = current_quantity ${isInbound ? '+' : '-'} ?,
            last_updated = ?
          ''',
          positional: [productId, 0.0, nowIso, qty, nowIso],
        );

        final updatedRs = await tx.query(
          'SELECT current_quantity FROM stock WHERE product_id = ?',
          positional: [productId],
        );
        if (updatedRs.isNotEmpty) {
          reconciledStock[productId] =
              (updatedRs.first['current_quantity'] as num).toDouble();
        }
      }

      await tx.commit();
      return reconciledStock;
    } catch (e) {
      await tx.rollback();
      if (e is InsufficientStockException) rethrow;
      throw Exception('Error al registrar la transacción en Turso: $e');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchStockStatus() async {
    final rs = await _client.query('SELECT * FROM stock');
    return rs
        .map(
          (row) => {
            'product_id': row['product_id'],
            'current_quantity': row['current_quantity'],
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

    final countRs = await _client.query(
      'SELECT COUNT(*) as total FROM transactions t $whereClause',
      positional: args,
    );
    final int totalCount = countRs.isNotEmpty
        ? (countRs.first['total'] as num).toInt()
        : 0;

    if (totalCount == 0) {
      return {'total': 0, 'transactions': []};
    }

    final txArgs = [...args, limit, offset];
    final txsRs = await _client.query('''
      SELECT t.* FROM transactions t
      $whereClause
      ORDER BY t.timestamp DESC
      LIMIT ? OFFSET ?
    ''', positional: txArgs);

    if (txsRs.isEmpty) {
      return {'total': totalCount, 'transactions': []};
    }

    final txIds = txsRs.map((r) => r['id'].toString()).toList();
    final placeholders = List.filled(txIds.length, '?').join(',');
    final itemsRs = await _client.query(
      'SELECT * FROM transaction_items WHERE transaction_id IN ($placeholders)',
      positional: txIds,
    );

    final grouped = _groupTransactionsWithItems(
      txsRs.toList(),
      itemsRs.toList(),
    );

    return {'total': totalCount, 'transactions': grouped};
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDailyMovementsSummary({
    required String datePrefix,
    required String type,
    String? category,
  }) async {
    final startOfDay = '${datePrefix}T00:00:00';
    final endOfDay = '${datePrefix}T23:59:59.999999';

    final List<Object?> args = [type, startOfDay, endOfDay];
    String categoryClause = '';

    if (category != null && category.isNotEmpty) {
      categoryClause = "AND COALESCE(t.category, 'Sin Definir') = ?";
      args.add(category);
    }

    final rs = await _client.query('''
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
      GROUP BY ti.product_id, ti.product_name
      HAVING total_quantity > 0
      ORDER BY ti.product_name ASC
    ''', positional: args);

    return rs
        .map(
          (row) => {
            'product_id': row['product_id'],
            'product_name': row['product_name'],
            'unit': row['unit'] ?? 'unidad',
            'sku': row['sku'],
            'total_quantity': (row['total_quantity'] as num).toDouble(),
          },
        )
        .toList();
  }

  // --- MANTENIMIENTO ---

  @override
  Future<List<Map<String, dynamic>>> fetchTransactionsOlderThan(
    String cutoffIso,
  ) async {
    final txsRs = await _client.query(
      'SELECT * FROM transactions WHERE timestamp < ? ORDER BY timestamp ASC',
      positional: [cutoffIso],
    );

    if (txsRs.isEmpty) return [];

    final itemsRs = await _client.query(
      '''
      SELECT ti.* FROM transaction_items ti
      INNER JOIN transactions t ON t.id = ti.transaction_id
      WHERE t.timestamp < ?
      ''',
      positional: [cutoffIso],
    );

    return _groupTransactionsWithItems(txsRs.toList(), itemsRs.toList());
  }

  @override
  Future<int> deleteTransactionsOlderThan(String cutoffIso) async {
    final tx = await _client.transaction();
    try {
      final countRs = await tx.query(
        'SELECT COUNT(*) as total FROM transactions WHERE timestamp < ?',
        positional: [cutoffIso],
      );
      final int deletedCount = countRs.isNotEmpty
          ? (countRs.first['total'] as num).toInt()
          : 0;

      if (deletedCount == 0) {
        await tx.rollback();
        return 0;
      }

      // Se borran items explícitamente por si PRAGMA foreign_keys está en OFF en la conexión
      await tx.execute(
        '''
        DELETE FROM transaction_items
        WHERE transaction_id IN (
          SELECT id FROM transactions WHERE timestamp < ?
        )
        ''',
        positional: [cutoffIso],
      );

      await tx.execute(
        'DELETE FROM transactions WHERE timestamp < ?',
        positional: [cutoffIso],
      );

      await tx.commit();
      return deletedCount;
    } catch (e) {
      await tx.rollback();
      throw Exception('Error al purgar movimientos antiguos en Turso: $e');
    }
  }

  static List<Map<String, dynamic>> _groupTransactionsWithItems(
    List<dynamic> txs,
    List<dynamic> items,
  ) {
    final Map<String, List<Map<String, dynamic>>> itemsGroupedByTx = {};

    for (final item in items) {
      final txId = item['transaction_id'].toString();
      itemsGroupedByTx
          .putIfAbsent(txId, () => [])
          .add(item as Map<String, dynamic>);
    }

    return txs.map((tx) {
      final txId = tx['id'].toString();
      final txItems = itemsGroupedByTx[txId] ?? [];

      return {
        'id': tx['id'],
        'timestamp': tx['timestamp'],
        'type': tx['type'],
        'category': tx['category'] ?? 'Sin Definir',
        'description': tx['description'],
        // user_id no existe en el schema actual de transactions
        'user_id': null,
        'items': txItems
            .map(
              (i) => {
                'product_id': i['product_id'],
                'product_name': i['product_name'],
                'quantity': i['quantity'],
              },
            )
            .toList(),
      };
    }).toList();
  }
}
