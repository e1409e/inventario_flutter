import '../../core/entities/product.dart';

class ProductModel extends Product {
  const ProductModel({
    required super.id,
    required super.name,
    required super.unit,
    super.sku,
    super.minStock,
    super.isActive,
  });

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'].toString(),
      name: json['name'].toString(),
      unit: json['unit'].toString().toLowerCase(),
      sku: json['sku']?.toString(),
      minStock: (json['min_stock'] as num?)?.toDouble(),
      isActive: (json['is_active'] ?? 1) == 1 || json['is_active'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'unit': unit.toLowerCase(),
      'sku': sku,
      'min_stock': minStock,
      'is_active': isActive,
    };
  }
}