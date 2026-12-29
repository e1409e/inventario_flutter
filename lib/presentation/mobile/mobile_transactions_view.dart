import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/entities/app_user.dart';
import '../../core/entities/inventory_transaction.dart';
import '../shared/app_theme.dart';
import '../shared/daily_report_dialog.dart';
import '../shared/format_helpers.dart';
import '../shared/status_badges.dart';
import '../state/auth_cubit.dart';
import '../state/auth_state.dart';
import '../state/inventory_cubit.dart';
import '../state/inventory_state.dart';
import '../state/transactions_cubit.dart';
import '../state/transactions_state.dart';
import 'mobile_movement_sheet.dart';

class MobileTransactionsView extends StatefulWidget {
  final AppUser currentUser;

  const MobileTransactionsView({super.key, required this.currentUser});

  @override
  State<MobileTransactionsView> createState() => _MobileTransactionsViewState();
}

class _MobileTransactionsViewState extends State<MobileTransactionsView> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        context.read<TransactionsCubit>().setSearchQuery(value);
      }
    });
  }

  Future<void> _goToPage(TransactionsCubit cubit, int page) async {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    await cubit.loadPage(page: page);
  }

  Future<void> _openReportsSheet() {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => const SingleChildScrollView(child: DailyReportPanel()),
    );
  }

  Future<void> _openPagePicker({
    required TransactionsCubit cubit,
    required int currentPage,
    required int totalPages,
  }) async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.45,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'IR A PÁGINA',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                        ),
                      ),
                      Text(
                        '$totalPages págs.',
                        style: const TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: List.generate(totalPages, (index) {
                          final page = index + 1;
                          final isCurrent = page == currentPage;
                          return SizedBox(
                            width: 48,
                            height: 40,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: EdgeInsets.zero,
                                backgroundColor: isCurrent
                                    ? AppColors.primary.withValues(alpha: 0.2)
                                    : AppColors.input,
                                side: BorderSide(
                                  color: isCurrent
                                      ? AppColors.primary
                                      : AppColors.border,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: () => Navigator.pop(ctx, page),
                              child: Text(
                                '$page',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: isCurrent
                                      ? AppColors.primary
                                      : Colors.white70,
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (selected != null && selected != currentPage && mounted) {
      await _goToPage(cubit, selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthCubit>().state;
    final Map<String, String> userNames = authState is AuthAuthenticated
        ? {for (final u in authState.allUsers) u.id: u.name}
        : {};

    final invState = context.watch<InventoryCubit>().state;
    final Map<String, String> unitMap = invState is InventoryLoaded
        ? {for (final p in invState.products) p.id: p.unit}
        : {};

    return BlocBuilder<TransactionsCubit, TransactionsState>(
      builder: (context, txState) {
        final cubit = context.read<TransactionsCubit>();
        final paginated = txState.paginated;
        final availableCategories = txState.filterType != null
            ? TransactionCategories.forType(txState.filterType!)
            : <String>{
                ...TransactionCategories.inboundCategories,
                ...TransactionCategories.outboundCategories,
              }.toList();

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'fab_mobile_movement',
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            onPressed: () => showMobileMovementSheet(
              context,
              currentUser: widget.currentUser,
              onMovementCreated: () => _goToPage(cubit, 1),
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'MOVIMIENTO',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
          // Al ir en bottomNavigationBar, el FAB flota por encima y no tapa las flechas.
          bottomNavigationBar: (paginated != null && paginated.totalCount > 0)
              ? _buildPaginationBar(
                  currentPage: paginated.currentPage,
                  totalPages: paginated.totalPages,
                  totalCount: paginated.totalCount,
                  itemsCount: paginated.items.length,
                  pageSize: cubit.pageSize,
                  isLoading: txState.isLoading,
                  cubit: cubit,
                )
              : null,
          body: Column(
            children: [
              // Buscador + Reportes
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        decoration: InputDecoration(
                          hintText: 'Buscar nota o producto...',
                          prefixIcon: const Icon(Icons.search, size: 18),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close, size: 16),
                                  onPressed: () {
                                    _debounce?.cancel();
                                    _searchController.clear();
                                    setState(() {});
                                    cubit.setSearchQuery('');
                                  },
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: 'Reportes diarios',
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.input,
                        foregroundColor: AppColors.warning,
                      ),
                      icon: const Icon(Icons.assessment_outlined, size: 20),
                      onPressed: _openReportsSheet,
                    ),
                  ],
                ),
              ),

              // Chips de flujo y selector de categoría
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    _typeChip('TODOS', null, txState.filterType, cubit),
                    const SizedBox(width: 6),
                    _typeChip(
                      'ENT.',
                      TransactionType.inbound,
                      txState.filterType,
                      cubit,
                    ),
                    const SizedBox(width: 6),
                    _typeChip(
                      'SAL.',
                      TransactionType.outbound,
                      txState.filterType,
                      cubit,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: AppColors.input,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: txState.filterCategory != null
                                ? AppColors.warning
                                : AppColors.border,
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            isExpanded: true,
                            value: txState.filterCategory,
                            dropdownColor: AppColors.input,
                            hint: const Text(
                              'CATEGORÍA',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.white60,
                              ),
                            ),
                            style: const TextStyle(
                              fontSize: 10,
                              fontFamily: 'monospace',
                              color: Colors.white,
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('TODAS'),
                              ),
                              ...availableCategories.map(
                                (c) => DropdownMenuItem<String?>(
                                  value: c,
                                  child: Text(
                                    c.toUpperCase(),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: cubit.setCategoryFilter,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),

              // Lista de movimientos
              Expanded(
                child: _buildBody(txState, cubit, userNames, unitMap),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(
    TransactionsState txState,
    TransactionsCubit cubit,
    Map<String, String> userNames,
    Map<String, String> unitMap,
  ) {
    if (txState.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (txState.errorMessage != null) {
      return RefreshIndicator(
        onRefresh: () => cubit.loadPage(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 70),
            Text(
              txState.errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.danger, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Center(
              child: ElevatedButton.icon(
                onPressed: () => cubit.loadPage(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('REINTENTAR'),
              ),
            ),
          ],
        ),
      );
    }

    final items = txState.paginated?.items ?? [];
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => cubit.loadPage(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 90),
            Center(
              child: Text(
                'No hay movimientos registrados para este filtro.',
                style: TextStyle(color: Colors.white38, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => cubit.loadPage(),
      child: ListView.separated(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 86),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final tx = items[index];
          final isInbound = tx.type == TransactionType.inbound;
          final accent = isInbound ? AppColors.inbound : AppColors.outbound;
          final dateStr = DateFormat('dd/MM/yy • hh:mm a').format(tx.timestamp);
          final author = tx.userId != null ? userNames[tx.userId!] : null;

          return Container(
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: accent.withValues(alpha: 0.25)),
            ),
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: accent.withValues(alpha: 0.14),
                child: Icon(
                  isInbound
                      ? Icons.arrow_downward_rounded
                      : Icons.arrow_upward_rounded,
                  color: accent,
                  size: 16,
                ),
              ),
              title: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FlowBadge(type: tx.type),
                  CategoryTag(category: tx.category),
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx.description.isNotEmpty
                          ? tx.description
                          : 'Sin nota adicional',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      author != null ? '$dateStr • $author' : dateStr,
                      style: const TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: Colors.white38,
                      ),
                    ),
                  ],
                ),
              ),
              trailing: Text(
                '${tx.items.length}',
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.22),
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(10),
                    ),
                  ),
                  child: Column(
                    children: tx.items.map((item) {
                      final unit = unitMap[item.productId] ?? 'und';
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                item.productName,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            Text(
                              '${formatQty(item.quantity)} ${unit.toUpperCase()}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _typeChip(
    String label,
    TransactionType? value,
    TransactionType? current,
    TransactionsCubit cubit,
  ) {
    final selected = value == current;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => cubit.setTypeFilter(value),
      selectedColor: AppColors.primary.withValues(alpha: 0.2),
      backgroundColor: AppColors.input,
      labelStyle: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w800,
        color: selected ? AppColors.primary : Colors.white60,
      ),
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
    );
  }

  Widget _buildPaginationBar({
    required int currentPage,
    required int totalPages,
    required int totalCount,
    required int itemsCount,
    required int pageSize,
    required bool isLoading,
    required TransactionsCubit cubit,
  }) {
    final start = itemsCount == 0 ? 0 : ((currentPage - 1) * pageSize) + 1;
    final end = itemsCount == 0 ? 0 : start + itemsCount - 1;
    final canPrev = !isLoading && currentPage > 1;
    final canNext = !isLoading && currentPage < totalPages;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const BoxDecoration(
        color: AppColors.sidebar,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$start–$end de $totalCount mov.',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                ),
                const Text(
                  'Toca el número para saltar',
                  style: TextStyle(
                    fontSize: 9,
                    color: Colors.white38,
                  ),
                ),
              ],
            ),
          ),
          if (totalPages > 2)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Primera página',
              icon: Icon(
                Icons.first_page_rounded,
                size: 20,
                color: canPrev ? Colors.white : Colors.white24,
              ),
              onPressed: canPrev ? () => _goToPage(cubit, 1) : null,
            ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Anterior',
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 22,
              color: canPrev ? Colors.white : Colors.white24,
            ),
            onPressed: canPrev ? () => _goToPage(cubit, currentPage - 1) : null,
          ),
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: (!isLoading && totalPages > 1)
                ? () => _openPagePicker(
                      cubit: cubit,
                      currentPage: currentPage,
                      totalPages: totalPages,
                    )
                : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.input,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: totalPages > 1
                      ? AppColors.primary.withValues(alpha: 0.5)
                      : AppColors.border,
                ),
              ),
              child: Text(
                '$currentPage/$totalPages',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  color: totalPages > 1 ? AppColors.primary : Colors.white60,
                ),
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Siguiente',
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: canNext ? Colors.white : Colors.white24,
            ),
            onPressed: canNext ? () => _goToPage(cubit, currentPage + 1) : null,
          ),
          if (totalPages > 2)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Última página',
              icon: Icon(
                Icons.last_page_rounded,
                size: 20,
                color: canNext ? Colors.white : Colors.white24,
              ),
              onPressed:
                  canNext ? () => _goToPage(cubit, totalPages) : null,
            ),
        ],
      ),
    );
  }
}