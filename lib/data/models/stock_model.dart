import '../../core/entities/stock_status.dart';

class StockModel extends StockStatus {
  const StockModel({
    required super.productId,
    required super.currentQuantity,
    required super.lastUpdated,
  });

  factory StockModel.fromJson(Map<String, dynamic> json) {
    final rawUpdated = json['last_updated']?.toString();
    final parsedUpdated = rawUpdated != null
        ? (DateTime.tryParse(rawUpdated)?.toLocal() ?? DateTime.now())
        : DateTime.now();

    return StockModel(
      productId: json['product_id'].toString(),
      currentQuantity: (json['current_quantity'] as num?)?.toDouble() ?? 0.0,
      lastUpdated: parsedUpdated,
    );
  }
}