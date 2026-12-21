import 'package:equatable/equatable.dart';
import '../../../core/entities/product.dart';
import '../../../core/entities/stock_status.dart';

abstract class InventoryState extends Equatable {
  const InventoryState();

  @override
  List<Object?> get props => [];
}

class InventoryLoading extends InventoryState {}

class InventoryLoaded extends InventoryState {
  final List<Product> products;
  final List<StockStatus> stockList;
  final DateTime lastSyncedAt;
  final bool isSyncing;
  final String? actionMessage;
  final bool isActionError;

  const InventoryLoaded({
    required this.products,
    required this.stockList,
    required this.lastSyncedAt,
    this.isSyncing = false,
    this.actionMessage,
    this.isActionError = false,
  });

  InventoryLoaded copyWith({
    List<Product>? products,
    List<StockStatus>? stockList,
    DateTime? lastSyncedAt,
    bool? isSyncing,
    String? actionMessage,
    bool? isActionError,
    bool clearMessage = false,
  }) {
    return InventoryLoaded(
      products: products ?? this.products,
      stockList: stockList ?? this.stockList,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      isSyncing: isSyncing ?? this.isSyncing,
      actionMessage: clearMessage ? null : (actionMessage ?? this.actionMessage),
      isActionError: clearMessage ? false : (isActionError ?? this.isActionError),
    );
  }

  @override
  List<Object?> get props => [
        products,
        stockList,
        lastSyncedAt,
        isSyncing,
        actionMessage,
        isActionError,
      ];
}

class InventoryError extends InventoryState {
  final String message;
  const InventoryError(this.message);

  @override
  List<Object?> get props => [message];
}