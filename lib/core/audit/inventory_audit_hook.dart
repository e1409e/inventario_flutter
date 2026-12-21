import '../entities/inventory_transaction.dart';
import '../entities/product.dart';

/// Contrato extensible para registrar eventos de auditoría en el futuro
/// sin acoplar ni modificar los repositorios actuales.
abstract class InventoryAuditHook {
  Future<void> onTransactionCreated(InventoryTransaction transaction);
  Future<void> onProductSaved(Product product, {required bool isNew, String? userId});
  Future<void> onHistoricalPurge({
    required int archivedCount,
    required DateTime cutoffDate,
    String? userId,
  });
}

/// Implementación vacía por defecto mientras no exista un módulo visual de auditoría.
class NoOpAuditHook implements InventoryAuditHook {
  const NoOpAuditHook();

  @override
  Future<void> onTransactionCreated(InventoryTransaction transaction) async {}

  @override
  Future<void> onProductSaved(Product product, {required bool isNew, String? userId}) async {}

  @override
  Future<void> onHistoricalPurge({
    required int archivedCount,
    required DateTime cutoffDate,
    String? userId,
  }) async {}
}