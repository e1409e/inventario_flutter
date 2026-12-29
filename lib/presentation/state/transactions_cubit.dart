import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/entities/inventory_transaction.dart';
import '../../../core/entities/paginated_transactions.dart';
import '../../../core/repositories/inventory_repository.dart';
import 'transactions_state.dart';

class TransactionsCubit extends Cubit<TransactionsState> {
  final InventoryRepository repository;
  final int pageSize;

  TransactionsCubit({
    required this.repository,
    this.pageSize = 15,
  }) : super(const TransactionsState(isLoading: true));

  Future<void> loadPage({int? page}) async {
    final targetPage = page ?? state.currentPage;
    emit(
      state.copyWith(
        isLoading: true,
        currentPage: targetPage,
        clearError: true,
      ),
    );

    try {
      final result = await repository.getTransactionsPaginated(
        page: targetPage,
        pageSize: pageSize,
        type: state.filterType,
        category: state.filterCategory,
        searchQuery: state.searchQuery,
      );

      emit(state.copyWith(isLoading: false, paginated: result));
    } catch (e) {
      emit(
        state.copyWith(
          isLoading: false,
          errorMessage: 'Error al cargar historial: $e',
        ),
      );
    }
  }

  Future<void> setTypeFilter(TransactionType? type) async {
    emit(
      state.copyWith(
        filterType: type,
        clearFilterType: type == null,
        clearFilterCategory: true,
        currentPage: 1,
      ),
    );
    await loadPage(page: 1);
  }

  Future<void> setCategoryFilter(String? category) async {
    emit(
      state.copyWith(
        filterCategory: category,
        clearFilterCategory: category == null,
        currentPage: 1,
      ),
    );
    await loadPage(page: 1);
  }

  Future<void> setSearchQuery(String query) async {
    emit(state.copyWith(searchQuery: query.trim(), currentPage: 1));
    await loadPage(page: 1);
  }

  Future<void> resetFilters() async {
    emit(const TransactionsState(isLoading: true));
    await loadPage(page: 1);
  }

  Future<List<DailyProductMovement>> getDailySummary({
    required DateTime date,
    required TransactionType type,
    String? category,
  }) {
    return repository.getDailyMovementsSummary(
      date: date,
      type: type,
      category: category,
    );
  }
}