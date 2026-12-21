import 'package:equatable/equatable.dart';
import '../../../core/entities/inventory_transaction.dart';
import '../../../core/entities/paginated_transactions.dart';

class TransactionsState extends Equatable {
  final bool isLoading;
  final PaginatedTransactions? paginated;
  final TransactionType? filterType;
  final String? filterCategory;
  final String searchQuery;
  final int currentPage;
  final String? errorMessage;

  const TransactionsState({
    this.isLoading = false,
    this.paginated,
    this.filterType,
    this.filterCategory,
    this.searchQuery = '',
    this.currentPage = 1,
    this.errorMessage,
  });

  TransactionsState copyWith({
    bool? isLoading,
    PaginatedTransactions? paginated,
    TransactionType? filterType,
    bool clearFilterType = false,
    String? filterCategory,
    bool clearFilterCategory = false,
    String? searchQuery,
    int? currentPage,
    String? errorMessage,
    bool clearError = false,
  }) {
    return TransactionsState(
      isLoading: isLoading ?? this.isLoading,
      paginated: paginated ?? this.paginated,
      filterType: clearFilterType ? null : (filterType ?? this.filterType),
      filterCategory:
          clearFilterCategory ? null : (filterCategory ?? this.filterCategory),
      searchQuery: searchQuery ?? this.searchQuery,
      currentPage: currentPage ?? this.currentPage,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        isLoading,
        paginated,
        filterType,
        filterCategory,
        searchQuery,
        currentPage,
        errorMessage,
      ];
}