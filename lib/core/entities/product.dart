class Product {
  final String id;
  final String name;
  final String unit;
  final String? sku;
  final double? minStock;
  final bool isActive;

  const Product({
    required this.id,
    required this.name,
    required this.unit,
    this.sku,
    this.minStock,
    this.isActive = true,
  });

  const Product.empty()
      : id = '',
        name = '',
        unit = 'unidad',
        sku = null,
        minStock = 5.0,
        isActive = true;

  Product copyWith({
    String? name,
    String? unit,
    String? sku,
    double? minStock,
    bool? isActive,
  }) {
    return Product(
      id: id,
      name: name ?? this.name,
      unit: unit ?? this.unit,
      sku: sku ?? this.sku,
      minStock: minStock ?? this.minStock,
      isActive: isActive ?? this.isActive,
    );
  }
}