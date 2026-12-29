class InsufficientStockException implements Exception {
  final String productName;
  final double available;
  final double requested;

  const InsufficientStockException({
    required this.productName,
    required this.available,
    required this.requested,
  });

  @override
  String toString() {
    final availStr = available % 1 == 0
        ? available.toStringAsFixed(0)
        : available.toStringAsFixed(2);
    final reqStr = requested % 1 == 0
        ? requested.toStringAsFixed(0)
        : requested.toStringAsFixed(2);
    return "Stock insuficiente en inventario para '$productName' (Disponible: $availStr, Solicitado: $reqStr)";
  }
}

class UnauthorizedActionException implements Exception {
  final String message;
  const UnauthorizedActionException(this.message);

  @override
  String toString() => message;
}