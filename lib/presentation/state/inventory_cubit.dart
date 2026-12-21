import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';
import '../../../core/entities/app_user.dart';
import '../../../core/entities/inventory_transaction.dart';
import '../../../core/entities/product.dart';
import '../../../core/entities/stock_status.dart';
import '../../../core/entities/transaction_item.dart';
import '../../../core/errors/inventory_exceptions.dart';
import '../../../core/repositories/inventory_repository.dart';
import 'inventory_state.dart';

class InventoryCubit extends Cubit<InventoryState> {
  final InventoryRepository repository;
  final Uuid _uuid = const Uuid();
  final Duration cacheTtl;

  InventoryCubit({
    required this.repository,
    this.cacheTtl = const Duration(minutes: 4),
  }) : super(InventoryLoading());

  /// Carga desde Turso solo si no hay datos en RAM o si expiró el TTL.
  Future<void> loadInventoryIfStale() async {
    final current = state;
    if (current is InventoryLoaded) {
      final elapsed = DateTime.now().difference(current.lastSyncedAt);
      if (elapsed < cacheTtl) return;
    }
    await loadInventory();
  }

  /// Fuerza la descarga desde Turso manteniendo los datos visibles si ya existen.
  Future<void> loadInventory() async {
    final previous = state;
    if (previous is InventoryLoaded) {
      emit(previous.copyWith(isSyncing: true, clearMessage: true));
    } else {
      emit(InventoryLoading());
    }

    try {
      final results = await Future.wait([
        repository.getAllProducts(),
        repository.getAllStockStatus(),
      ]);

      emit(
        InventoryLoaded(
          products: results[0] as List<Product>,
          stockList: results[1] as List<StockStatus>,
          lastSyncedAt: DateTime.now(),
        ),
      );
    } catch (e) {
      if (previous is InventoryLoaded) {
        emit(
          previous.copyWith(
            isSyncing: false,
            actionMessage: 'Error de sincronización: $e',
            isActionError: true,
          ),
        );
      } else {
        emit(InventoryError('Error de conexión con Turso: $e'));
      }
    }
  }

  /// Registra una entrada o salida validando permisos y reconciliando el stock
  /// real devuelto por Turso sin destruir el estado en caso de error.
  Future<bool> registerMovement({
    required TransactionType type,
    required Map<String, double> items,
    required AppUser currentUser,
    String? category,
    String? description,
    DateTime? customDate,
  }) async {
    final currentState = state;
    if (currentState is! InventoryLoaded) return false;

    final effectiveCategory = category ?? TransactionCategories.defaultCategory;
    if (effectiveCategory == 'Ajuste de inventario' &&
        !currentUser.canDoInventoryAdjustment) {
      emit(
        currentState.copyWith(
          actionMessage:
              'Solo un Administrador puede registrar ajustes de inventario.',
          isActionError: true,
        ),
      );
      return false;
    }

    try {
      final transaction = InventoryTransaction(
        id: _uuid.v4(),
        timestamp: customDate ?? DateTime.now(),
        type: type,
        category: effectiveCategory,
        description: description ?? 'Sin descripcion',
        userId: currentUser.id,
        items: items.entries.map((e) {
          final product = currentState.products.firstWhere(
            (p) => p.id == e.key,
            orElse: () => throw Exception('Producto no encontrado en catálogo'),
          );

          return TransactionItem(
            productId: e.key,
            productName: product.name,
            quantity: e.value,
          );
        }).toList(),
      );

      // Turso ejecuta la transacción atómica y devuelve los saldos exactos en nube
      final reconciledMap = await repository.registerTransaction(transaction);

      final Map<String, StockStatus> stockMap = {
        for (final s in currentState.stockList) s.productId: s,
      };

      final now = DateTime.now();
      for (final entry in items.entries) {
        final existing = stockMap[entry.key];
        final fallbackQty = type == TransactionType.inbound
            ? (existing?.currentQuantity ?? 0.0) + entry.value
            : (existing?.currentQuantity ?? 0.0) - entry.value;

        stockMap[entry.key] = StockStatus(
          productId: entry.key,
          currentQuantity: reconciledMap[entry.key] ?? fallbackQty,
          lastUpdated: now,
        );
      }

      emit(
        currentState.copyWith(
          stockList: stockMap.values.toList(),
          lastSyncedAt: now,
          actionMessage: type == TransactionType.inbound
              ? 'Entrada registrada correctamente'
              : 'Salida registrada correctamente',
          isActionError: false,
        ),
      );
      return true;
    } on InsufficientStockException catch (e) {
      // Refrescamos stock desde Turso para reflejar la disponibilidad real en pantalla
      await loadInventory();
      final refreshed = state;
      if (refreshed is InventoryLoaded) {
        emit(
          refreshed.copyWith(
            actionMessage: e.toString(),
            isActionError: true,
          ),
        );
      }
      return false;
    } catch (e) {
      emit(
        currentState.copyWith(
          actionMessage: 'No se pudo registrar el movimiento: $e',
          isActionError: true,
        ),
      );
      return false;
    }
  }

  Future<bool> addProduct({
    required String name,
    required String unit,
    required AppUser currentUser,
    String? sku,
    double minStock = 5.0,
  }) async {
    final currentState = state;
    if (currentState is! InventoryLoaded) return false;

    if (!currentUser.canManageCatalog) {
      emit(
        currentState.copyWith(
          actionMessage: 'No tienes permisos para modificar el catálogo.',
          isActionError: true,
        ),
      );
      return false;
    }

    try {
      final newProduct = Product(
        id: _uuid.v4(),
        name: name.trim(),
        unit: unit.toLowerCase(),
        sku: sku?.trim().isEmpty == true ? null : sku?.trim(),
        minStock: minStock,
        isActive: true,
      );

      await repository.saveProduct(newProduct, userId: currentUser.id);

      final updatedProducts = [...currentState.products, newProduct]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      emit(
        currentState.copyWith(
          products: updatedProducts,
          lastSyncedAt: DateTime.now(),
          actionMessage: 'Producto añadido al catálogo',
          isActionError: false,
        ),
      );
      return true;
    } catch (e) {
      emit(
        currentState.copyWith(
          actionMessage: 'Error al crear producto: $e',
          isActionError: true,
        ),
      );
      return false;
    }
  }

  Future<bool> updateProduct(
    Product updatedProduct, {
    required AppUser currentUser,
  }) async {
    final currentState = state;
    if (currentState is! InventoryLoaded) return false;

    if (!currentUser.canManageCatalog) {
      emit(
        currentState.copyWith(
          actionMessage: 'No tienes permisos para modificar el catálogo.',
          isActionError: true,
        ),
      );
      return false;
    }

    try {
      final normalized = updatedProduct.copyWith(
        name: updatedProduct.name.trim(),
        unit: updatedProduct.unit.toLowerCase(),
      );

      await repository.updateProduct(normalized, userId: currentUser.id);

      final updatedProducts = currentState.products
          .map((p) => p.id == normalized.id ? normalized : p)
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      emit(
        currentState.copyWith(
          products: updatedProducts,
          lastSyncedAt: DateTime.now(),
          actionMessage: 'Producto actualizado',
          isActionError: false,
        ),
      );
      return true;
    } catch (e) {
      emit(
        currentState.copyWith(
          actionMessage: 'Error al actualizar producto: $e',
          isActionError: true,
        ),
      );
      return false;
    }
  }
}