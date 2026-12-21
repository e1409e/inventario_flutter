import '../entities/inventory_transaction.dart';
import '../entities/paginated_transactions.dart';
import '../entities/product.dart';
import '../entities/stock_status.dart';

abstract class InventoryRepository {

  Future<List<Product>> getAllProducts();
  Future<void> saveProduct(Product product, {String? userId});
  Future<void> updateProduct(Product product, {String? userId});

  // --- EXISTENCIAS Y MOVIMIENTOS ---
  /// Registra la transacción en Turso de forma atómica y retorna el stock real
  /// actualizado en la nube por cada `productId` involucrado.
  Future<Map<String, double>> registerTransaction(
    InventoryTransaction transaction,
  );

  Future<List<StockStatus>> getAllStockStatus();

  Future<PaginatedTransactions> getTransactionsPaginated({
    required int page,
    int pageSize = 15,
    TransactionType? type,
    String? category,
    String? searchQuery,
  });

  Future<List<DailyProductMovement>> getDailyMovementsSummary({
    required DateTime date,
    required TransactionType type,
    String? category,
  });

  // --- BÓVEDA DE RESPALDO HISTÓRICO (DRIFT) ---
  Future<List<InventoryTransaction>> getTransactionsOlderThan(
    DateTime cutoffDate,
  );

  Future<int> archiveLocallyAndDeleteFromCloud(
    List<InventoryTransaction> oldTransactions,
    DateTime cutoffDate, {
    String? userId,
  });
}