import 'package:drift/drift.dart';
import '../../core/entities/inventory_transaction.dart';
import '../../core/entities/transaction_item.dart';
import '../datasources/local_database.dart';

class TransactionModel extends InventoryTransaction {
  const TransactionModel({
    required super.id,
    required super.timestamp,
    required super.type,
    super.category = TransactionCategories.defaultCategory,
    required super.description,
    required super.items,
    super.isSynced = true,
    super.userId,
  });

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    final rawTime = json['timestamp'];
    final parsedTime = rawTime is String
        ? (DateTime.tryParse(rawTime)?.toLocal() ?? DateTime.now())
        : DateTime.now();

    final List itemsList = (json['items'] as List?) ?? [];

    return TransactionModel(
      id: json['id'].toString(),
      timestamp: parsedTime,
      type: json['type'] == 'inbound'
          ? TransactionType.inbound
          : TransactionType.outbound,
      category: json['category']?.toString() ??
          TransactionCategories.defaultCategory,
      description: json['description']?.toString() ?? 'Sin descripcion',
      isSynced: true,
      userId: json['user_id']?.toString(),
      items: itemsList
          .map(
            (item) => TransactionItem(
              productId: item['product_id'].toString(),
              productName: item['product_name'].toString(),
              quantity: (item['quantity'] as num).toDouble(),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'timestamp': timestamp.toIso8601String(),
      'type': type == TransactionType.inbound ? 'inbound' : 'outbound',
      'category': category,
      'description': description,
      'user_id': userId,
      'is_synced': isSynced,
      'items': items
          .map(
            (item) => {
              'product_id': item.productId,
              'product_name': item.productName,
              'quantity': item.quantity,
            },
          )
          .toList(),
    };
  }

  TransactionsTableCompanion toDrift() {
    return TransactionsTableCompanion.insert(
      id: id,
      timestamp: timestamp,
      type: type == TransactionType.inbound ? 'inbound' : 'outbound',
      category: Value(category),
      description: Value(description),
      userId: Value(userId),
      isSynced: Value(isSynced),
    );
  }

  static List<TransactionItemsTableCompanion> itemsToDrift(
    String txId,
    List<TransactionItem> items,
  ) {
    return items
        .map(
          (item) => TransactionItemsTableCompanion.insert(
            transactionId: txId,
            productId: item.productId,
            productName: item.productName,
            quantity: item.quantity,
          ),
        )
        .toList();
  }
}