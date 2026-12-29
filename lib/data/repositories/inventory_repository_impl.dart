import 'package:intl/intl.dart';
import '../../core/audit/inventory_audit_hook.dart';
import '../../core/entities/inventory_transaction.dart';
import '../../core/entities/paginated_transactions.dart';
import '../../core/entities/product.dart';
import '../../core/entities/stock_status.dart';
import '../../core/repositories/inventory_repository.dart';
import '../datasources/local_database.dart';
import '../datasources/remote_datasource.dart';
import '../models/product_model.dart';
import '../models/stock_model.dart';
import '../models/transaction_model.dart';

class InventoryRepositoryImpl implements InventoryRepository {
  final LocalDatabase localDb;
  final RemoteDataSource remoteDataSource;
  final InventoryAuditHook auditHook;

  InventoryRepositoryImpl({
    required this.localDb,
    required this.remoteDataSource,
    this.auditHook = const NoOpAuditHook(),
  });

  // --- CATÁLOGO DE PRODUCTOS (TURSO) ---

 @override
Future<List<Product>> getAllProducts() async {
  final remoteJson = await remoteDataSource.fetchProducts();
  return remoteJson.map<Product>((e) => ProductModel.fromJson(e)).toList();
}

  @override
  Future<void> saveProduct(Product product, {String? userId}) async {
    final model = ProductModel(
      id: product.id,
      name: product.name,
      unit: product.unit,
      sku: product.sku,
      minStock: product.minStock ?? 5.0,
      isActive: product.isActive,
    );

    await remoteDataSource.uploadProduct(model.toJson());
    await auditHook.onProductSaved(model, isNew: true, userId: userId);
  }

  @override
  Future<void> updateProduct(Product product, {String? userId}) async {
    final model = ProductModel(
      id: product.id,
      name: product.name,
      unit: product.unit,
      sku: product.sku,
      minStock: product.minStock ?? 5.0,
      isActive: product.isActive,
    );

    await remoteDataSource.uploadProduct(model.toJson());
    await auditHook.onProductSaved(model, isNew: false, userId: userId);
  }

  // --- EXISTENCIAS Y MOVIMIENTOS (TURSO) ---

  @override
  Future<Map<String, double>> registerTransaction(
    InventoryTransaction transaction,
  ) async {
    final txModel = TransactionModel(
      id: transaction.id,
      timestamp: transaction.timestamp,
      type: transaction.type,
      category: transaction.category,
      description: transaction.description,
      items: transaction.items,
      userId: transaction.userId,
      isSynced: true,
    );

    final reconciled = await remoteDataSource.uploadTransaction(txModel.toJson());
    await auditHook.onTransactionCreated(txModel);
    return reconciled;
  }

@override
Future<List<StockStatus>> getAllStockStatus() async {
  final remoteJson = await remoteDataSource.fetchStockStatus();
  return remoteJson.map<StockStatus>((e) => StockModel.fromJson(e)).toList();
}
  @override
  Future<PaginatedTransactions> getTransactionsPaginated({
    required int page,
    int pageSize = 15,
    TransactionType? type,
    String? category,
    String? searchQuery,
  }) async {
    final offset = (page - 1) * pageSize;
    final typeStr = type == null
        ? null
        : (type == TransactionType.inbound ? 'inbound' : 'outbound');

    final result = await remoteDataSource.fetchTransactionsPaginated(
      limit: pageSize,
      offset: offset,
      type: typeStr,
      category: category,
      searchQuery: searchQuery,
    );

    final int total = (result['total'] as num?)?.toInt() ?? 0;
    final List rawList = (result['transactions'] as List?) ?? [];

    final transactions = rawList
    .map<InventoryTransaction>(
      (txJson) => TransactionModel.fromJson(txJson as Map<String, dynamic>),
    )
    .toList();

    return PaginatedTransactions(
      items: transactions,
      totalCount: total,
      currentPage: page,
      pageSize: pageSize,
    );
  }

  @override
  Future<List<DailyProductMovement>> getDailyMovementsSummary({
    required DateTime date,
    required TransactionType type,
    String? category,
  }) async {
    final datePrefix = DateFormat('yyyy-MM-dd').format(date);
    final typeStr = type == TransactionType.inbound ? 'inbound' : 'outbound';

    final rawList = await remoteDataSource.fetchDailyMovementsSummary(
      datePrefix: datePrefix,
      type: typeStr,
      category: category,
    );

    return rawList.map((row) {
      return DailyProductMovement(
        productId: row['product_id'].toString(),
        productName: row['product_name'].toString(),
        unit: row['unit'].toString(),
        sku: row['sku']?.toString(),
        totalQuantity: (row['total_quantity'] as num).toDouble(),
      );
    }).toList();
  }

  // --- BÓVEDA DE RESPALDO HISTÓRICO (SQLITE LOCAL) ---

@override
Future<List<InventoryTransaction>> getTransactionsOlderThan(
  DateTime cutoffDate,
) async {
  final cutoffIso = cutoffDate.toIso8601String();
  final rawList = await remoteDataSource.fetchTransactionsOlderThan(
    cutoffIso,
  );

  return rawList
      .map<InventoryTransaction>((txJson) => TransactionModel.fromJson(txJson))
      .toList();
}

  @override
  Future<int> archiveLocallyAndDeleteFromCloud(
    List<InventoryTransaction> oldTransactions,
    DateTime cutoffDate, {
    String? userId,
  }) async {
    await localDb.transaction(() async {
      for (final tx in oldTransactions) {
        final txModel = TransactionModel(
          id: tx.id,
          timestamp: tx.timestamp,
          type: tx.type,
          category: tx.category,
          description: tx.description,
          items: tx.items,
          userId: tx.userId,
          isSynced: true,
        );

        await localDb
            .into(localDb.transactionsTable)
            .insertOnConflictUpdate(txModel.toDrift());

        await (localDb.delete(
          localDb.transactionItemsTable,
        )..where((t) => t.transactionId.equals(txModel.id))).go();

        final driftItems = TransactionModel.itemsToDrift(txModel.id, tx.items);
        for (final item in driftItems) {
          await localDb.into(localDb.transactionItemsTable).insert(item);
        }
      }
    });

    final cutoffIso = cutoffDate.toIso8601String();
    final deletedCount =
        await remoteDataSource.deleteTransactionsOlderThan(cutoffIso);

    await auditHook.onHistoricalPurge(
      archivedCount: deletedCount,
      cutoffDate: cutoffDate,
      userId: userId,
    );

    return deletedCount;
  }
}