abstract class RemoteDataSource {
  // --- USUARIOS ---
  Future<List<Map<String, dynamic>>> fetchUsers({bool onlyActive = true});
  Future<Map<String, dynamic>?> verifyUserPin(String userId, String pinHash);
  Future<void> upsertUser(Map<String, dynamic> userJson);

  // --- CATÁLOGO ---
  Future<List<Map<String, dynamic>>> fetchProducts();
  Future<void> uploadProduct(Map<String, dynamic> productJson);

  // --- STOCK Y MOVIMIENTOS ---
  Future<Map<String, double>> uploadTransaction(
    Map<String, dynamic> transactionJson,
  );
  Future<List<Map<String, dynamic>>> fetchStockStatus();
  Future<Map<String, dynamic>> fetchTransactionsPaginated({
    required int limit,
    required int offset,
    String? type,
    String? category,
    String? searchQuery,
  });
  Future<List<Map<String, dynamic>>> fetchDailyMovementsSummary({
    required String datePrefix,
    required String type,
    String? category,
  });

  // --- MANTENIMIENTO ---
  Future<List<Map<String, dynamic>>> fetchTransactionsOlderThan(
    String cutoffIso,
  );
  Future<int> deleteTransactionsOlderThan(String cutoffIso);
}

