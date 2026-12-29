import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/entities/app_user.dart';
import '../../core/entities/inventory_transaction.dart';
import '../../core/entities/product.dart';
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

class DesktopTransactionsView extends StatefulWidget {
  final AppUser currentUser;
  final FocusNode searchFocusNode;

  const DesktopTransactionsView({
    super.key,
    required this.currentUser,
    required this.searchFocusNode,
  });

  @override
  State<DesktopTransactionsView> createState() => DesktopTransactionsViewState();
}

class DesktopTransactionsViewState extends State<DesktopTransactionsView> {
  final TextEditingController _historySearchController = TextEditingController();
  final GlobalKey<_MovementEntryPanelState> _formKey = GlobalKey();
  Timer? _debounce;

  void focusNewMovement() {
    _formKey.currentState?.focusCatalogSearch();
  }

  void clearHistorySearch() {
    _historySearchController.clear();
    context.read<TransactionsCubit>().resetFilters();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _historySearchController.dispose();
    super.dispose();
  }

  void _onHistorySearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        context.read<TransactionsCubit>().setSearchQuery(value);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Panel izquierdo: Registro rápido
          SizedBox(
            width: 390,
            child: _MovementEntryPanel(
              key: _formKey,
              currentUser: widget.currentUser,
              onMovementCreated: () =>
                  context.read<TransactionsCubit>().loadPage(page: 1),
            ),
          ),
          const SizedBox(width: 16),

          // Panel derecho: Historial paginado conectado a TransactionsCubit
          Expanded(
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHistoryToolbar(),
                  const Divider(),
                  Expanded(child: _buildHistoryList()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryToolbar() {
    return BlocBuilder<TransactionsCubit, TransactionsState>(
      builder: (context, txState) {
        final cubit = context.read<TransactionsCubit>();
        final availableCategories = txState.filterType != null
            ? TransactionCategories.forType(txState.filterType!)
            : <String>{
                ...TransactionCategories.inboundCategories,
                ...TransactionCategories.outboundCategories,
              }.toList();

        return Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _historySearchController,
                  focusNode: widget.searchFocusNode,
                  onChanged: _onHistorySearchChanged,
                  decoration: const InputDecoration(
                    hintText: 'Buscar nota o producto... (Ctrl+F)',
                    prefixIcon: Icon(Icons.search, size: 18),
                  ),
                ),
              ),
              _typeChip('TODOS', null, txState.filterType, cubit),
              _typeChip(
                'ENTRADAS',
                TransactionType.inbound,
                txState.filterType,
                cubit,
              ),
              _typeChip(
                'SALIDAS',
                TransactionType.outbound,
                txState.filterType,
                cubit,
              ),
              Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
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
                    value: txState.filterCategory,
                    dropdownColor: AppColors.input,
                    hint: const Text(
                      'CATEGORÍA: TODAS',
                      style: TextStyle(fontSize: 11, color: Colors.white60),
                    ),
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: Colors.white,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('CATEGORÍA: TODAS'),
                      ),
                      ...availableCategories.map(
                        (cat) => DropdownMenuItem<String?>(
                          value: cat,
                          child: Text(cat.toUpperCase()),
                        ),
                      ),
                    ],
                    onChanged: cubit.setCategoryFilter,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => showDailyReportDialog(context),
                icon: const Icon(
                  Icons.assessment_outlined,
                  size: 16,
                  color: AppColors.warning,
                ),
                label: const Text(
                  'REPORTES',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Recargar historial',
                icon: const Icon(Icons.refresh_rounded, size: 18),
                onPressed: () => cubit.loadPage(),
              ),
            ],
          ),
        );
      },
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

  Widget _buildHistoryList() {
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
        if (txState.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (txState.errorMessage != null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                txState.errorMessage!,
                style: const TextStyle(color: AppColors.danger),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final paginated = txState.paginated;
        final items = paginated?.items ?? [];

        if (items.isEmpty) {
          return const Center(
            child: Text(
              'No hay movimientos registrados para este filtro.',
              style: TextStyle(color: Colors.white38),
            ),
          );
        }

        return Column(
          children: [
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final tx = items[index];
                  final isInbound = tx.type == TransactionType.inbound;
                  final accent =
                      isInbound ? AppColors.inbound : AppColors.outbound;
                  final dateStr =
                      DateFormat('dd/MM/yyyy • hh:mm a').format(tx.timestamp);
                  final author = tx.userId != null
                      ? (userNames[tx.userId!] ?? tx.userId!)
                      : null;

                  return Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: accent.withValues(alpha: 0.25)),
                    ),
                    child: ExpansionTile(
                      shape: const Border(),
                      collapsedShape: const Border(),
                      leading: CircleAvatar(
                        radius: 17,
                        backgroundColor: accent.withValues(alpha: 0.14),
                        child: Icon(
                          isInbound
                              ? Icons.arrow_downward_rounded
                              : Icons.arrow_upward_rounded,
                          color: accent,
                          size: 18,
                        ),
                      ),
                      title: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FlowBadge(type: tx.type),
                          CategoryTag(category: tx.category),
                          Text(
                            dateStr,
                            style: const TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              color: Colors.white60,
                            ),
                          ),
                          if (author != null)
                            Text(
                              '• $author',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white54,
                              ),
                            ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          tx.description.isNotEmpty
                              ? tx.description
                              : 'Sin nota adicional',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                      trailing: Text(
                        '${tx.items.length} ítem${tx.items.length == 1 ? '' : 's'}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: Colors.white54,
                        ),
                      ),
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.22),
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(8),
                            ),
                          ),
                          child: Column(
                            children: tx.items.map((item) {
                              final unit = unitMap[item.productId] ?? 'und';
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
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
                                        color: Colors.white,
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
            ),
            _buildPaginationBar(
              currentPage: paginated!.currentPage,
              totalPages: paginated.totalPages,
              totalCount: paginated.totalCount,
            ),
          ],
        );
      },
    );
  }

  Widget _buildPaginationBar({
    required int currentPage,
    required int totalPages,
    required int totalCount,
  }) {
    final cubit = context.read<TransactionsCubit>();
    const maxVisible = 9;
    List<int> pageNums;
    if (totalPages <= maxVisible) {
      pageNums = List.generate(totalPages, (i) => i + 1);
    } else {
      int start = currentPage - 4;
      int end = currentPage + 4;
      if (start < 1) {
        start = 1;
        end = maxVisible;
      } else if (end > totalPages) {
        end = totalPages;
        start = totalPages - maxVisible + 1;
      }
      pageNums = List.generate(end - start + 1, (i) => start + i);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: AppColors.sidebar,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'TOTAL: $totalCount MOVIMIENTOS  •  PÁGINA $currentPage DE $totalPages',
            style: const TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              color: Colors.white54,
            ),
          ),
          Row(
            children: [
              _pageBtn(
                Icons.first_page_rounded,
                currentPage > 1,
                () => cubit.loadPage(page: 1),
              ),
              _pageBtn(
                Icons.chevron_left_rounded,
                currentPage > 1,
                () => cubit.loadPage(page: currentPage - 1),
              ),
              ...pageNums.map((page) {
                final isCurrent = page == currentPage;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: isCurrent ? null : () => cubit.loadPage(page: page),
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 30,
                        minHeight: 30,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isCurrent ? AppColors.primary : AppColors.input,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color:
                              isCurrent ? AppColors.primary : AppColors.border,
                        ),
                      ),
                      child: Text(
                        '$page',
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          fontWeight:
                              isCurrent ? FontWeight.bold : FontWeight.normal,
                          color: isCurrent ? Colors.white : Colors.white70,
                        ),
                      ),
                    ),
                  ),
                );
              }),
              _pageBtn(
                Icons.chevron_right_rounded,
                currentPage < totalPages,
                () => cubit.loadPage(page: currentPage + 1),
              ),
              _pageBtn(
                Icons.last_page_rounded,
                currentPage < totalPages,
                () => cubit.loadPage(page: totalPages),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pageBtn(IconData icon, bool enabled, VoidCallback onTap) {
    return IconButton(
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 18, color: enabled ? Colors.white70 : Colors.white24),
      onPressed: enabled ? onTap : null,
    );
  }
}

class _MovementEntryPanel extends StatefulWidget {
  final AppUser currentUser;
  final VoidCallback onMovementCreated;

  const _MovementEntryPanel({
    super.key,
    required this.currentUser,
    required this.onMovementCreated,
  });

  @override
  State<_MovementEntryPanel> createState() => _MovementEntryPanelState();
}

class _MovementEntryPanelState extends State<_MovementEntryPanel> {
  TransactionType _type = TransactionType.inbound;
  late String _category;
  DateTime? _customDate;
  bool _isSubmitting = false;

  final TextEditingController _catalogSearchController = TextEditingController();
  final FocusNode _catalogSearchFocus = FocusNode();
  final TextEditingController _noteController = TextEditingController();

  final Map<String, double> _quantities = {};
  final Map<String, TextEditingController> _qtyControllers = {};

  @override
  void initState() {
    super.initState();
    _category = _allowedCategories().first;
  }

  @override
  void dispose() {
    _catalogSearchController.dispose();
    _catalogSearchFocus.dispose();
    _noteController.dispose();
    for (final c in _qtyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void focusCatalogSearch() {
    _catalogSearchFocus.requestFocus();
  }

  List<String> _allowedCategories() {
    return TransactionCategories.forType(_type).where((c) {
      if (c == 'Ajuste de inventario' &&
          !widget.currentUser.canDoInventoryAdjustment) {
        return false;
      }
      return true;
    }).toList();
  }

  void _switchType(TransactionType next) {
    if (_type == next) return;
    setState(() {
      _type = next;
      _category = _allowedCategories().first;
    });
  }

  void _addOrToggleProduct(Product p, double available) {
    if (_quantities.containsKey(p.id)) {
      setState(() {
        _quantities.remove(p.id);
        _qtyControllers.remove(p.id)?.dispose();
      });
      return;
    }

    if (_type == TransactionType.outbound && available <= 0) {
      showAppSnackBar(
        context,
        "'${p.name}' está agotado (Stock: 0 ${p.unit}).",
        isError: true,
      );
      return;
    }

    setState(() {
      _quantities[p.id] = 0;
      _qtyControllers[p.id] = TextEditingController();
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showAppDatePicker(
      context,
      initialDate: _customDate ?? now,
    );
    if (picked == null) return;
    setState(() {
      final isToday = picked.year == now.year &&
          picked.month == now.month &&
          picked.day == now.day;
      _customDate = isToday
          ? null
          : DateTime(picked.year, picked.month, picked.day, 23, 59, 0);
    });
  }

  Future<void> _submit(
    List<Product> products,
    Map<String, double> stockMap,
  ) async {
    final validItems = Map<String, double>.fromEntries(
      _quantities.entries.where((e) => e.value > 0),
    );
    if (validItems.isEmpty) {
      showAppSnackBar(
        context,
        'Agrega al menos un producto con cantidad mayor a 0.',
        isError: true,
      );
      return;
    }

    if (_type == TransactionType.outbound) {
      for (final entry in validItems.entries) {
        final available = stockMap[entry.key] ?? 0.0;
        if (entry.value > available) {
          final name =
              products.firstWhere((p) => p.id == entry.key).name;
          showAppSnackBar(
            context,
            "Stock insuficiente en '$name' (Disp: ${formatQty(available)})",
            isError: true,
          );
          return;
        }
      }
    }

    setState(() => _isSubmitting = true);
    final ok = await context.read<InventoryCubit>().registerMovement(
          type: _type,
          items: validItems,
          currentUser: widget.currentUser,
          category: _category,
          description: _noteController.text.trim().isNotEmpty
              ? _noteController.text.trim()
              : null,
          customDate: _customDate,
        );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (ok) {
      for (final c in _qtyControllers.values) {
        c.dispose();
      }
      setState(() {
        _quantities.clear();
        _qtyControllers.clear();
        _noteController.clear();
        _customDate = null;
      });
      widget.onMovementCreated();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isInbound = _type == TransactionType.inbound;
    final accent = isInbound ? AppColors.inbound : AppColors.outbound;
    final categories = _allowedCategories();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: BlocBuilder<InventoryCubit, InventoryState>(
          builder: (context, state) {
            if (state is! InventoryLoaded) {
              return const Center(child: CircularProgressIndicator());
            }

            final stockMap = {
              for (final s in state.stockList) s.productId: s.currentQuantity,
            };
            final activeProducts =
                state.products.where((p) => p.isActive).toList();
            final query = _catalogSearchController.text.trim().toLowerCase();
            final filteredProducts = activeProducts.where((p) {
              if (query.isEmpty) return true;
              return p.name.toLowerCase().contains(query) ||
                  (p.sku?.toLowerCase().contains(query) ?? false);
            }).toList();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'REGISTRO RÁPIDO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: Colors.white54,
                  ),
                ),
                const SizedBox(height: 10),

                // Selector ENTRADA / SALIDA
                Row(
                  children: [
                    Expanded(
                      child: _flowButton(
                        label: 'ENTRADA',
                        icon: Icons.arrow_downward_rounded,
                        color: AppColors.inbound,
                        selected: isInbound,
                        onTap: () => _switchType(TransactionType.inbound),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _flowButton(
                        label: 'SALIDA',
                        icon: Icons.arrow_upward_rounded,
                        color: AppColors.outbound,
                        selected: !isInbound,
                        onTap: () => _switchType(TransactionType.outbound),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Categoría + Fecha
                Row(
                  children: [
                    Expanded(
                      flex: 6,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('cat_$_type'),
                        initialValue: categories.contains(_category)
                            ? _category
                            : categories.first,
                        dropdownColor: AppColors.input,
                        decoration:
                            const InputDecoration(labelText: 'Categoría'),
                        items: categories
                            .map(
                              (c) => DropdownMenuItem(
                                value: c,
                                child: Text(
                                  c,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _category = val);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 5,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          side: BorderSide(
                            color: _customDate != null
                                ? AppColors.warning
                                : AppColors.border,
                          ),
                        ),
                        onPressed: _pickDate,
                        icon: Icon(
                          Icons.event_rounded,
                          size: 15,
                          color: _customDate != null
                              ? AppColors.warning
                              : Colors.white70,
                        ),
                        label: Text(
                          _customDate != null
                              ? DateFormat('dd/MM/yy').format(_customDate!)
                              : 'Hoy',
                          style: TextStyle(
                            fontSize: 11,
                            color: _customDate != null
                                ? AppColors.warning
                                : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Buscador de catálogo
                TextField(
                  controller: _catalogSearchController,
                  focusNode: _catalogSearchFocus,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Agregar producto o SKU... (Ctrl+N)',
                    prefixIcon: Icon(Icons.add_shopping_cart_rounded, size: 17),
                  ),
                ),
                const SizedBox(height: 8),

                // Lista compacta del catálogo
                Expanded(
                  flex: 5,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: ListView.builder(
                      itemCount: filteredProducts.length,
                      itemBuilder: (context, index) {
                        final p = filteredProducts[index];
                        final avail = stockMap[p.id] ?? 0.0;
                        final selected = _quantities.containsKey(p.id);

                        return ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          onTap: () => _addOrToggleProduct(p, avail),
                          leading: Icon(
                            selected
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            size: 18,
                            color: selected ? accent : Colors.white38,
                          ),
                          title: Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                              color: (!isInbound && avail <= 0)
                                  ? Colors.white38
                                  : Colors.white,
                            ),
                          ),
                          trailing: Text(
                            '${formatQty(avail)} ${p.unit}',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              color: avail <= 0
                                  ? AppColors.danger
                                  : Colors.white54,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Carrito de cantidades
                Text(
                  'ÍTEMS SELECCIONADOS (${_quantities.length})',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Colors.white54,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  flex: 4,
                  child: _quantities.isEmpty
                      ? const Center(
                          child: Text(
                            'Selecciona uno o más productos arriba.',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.white38,
                            ),
                          ),
                        )
                      : ListView(
                          children: _quantities.keys.map((id) {
                            final product = activeProducts.firstWhere(
                              (p) => p.id == id,
                              orElse: () => state.products
                                  .firstWhere((p) => p.id == id),
                            );
                            final avail = stockMap[id] ?? 0.0;
                            final qty = _quantities[id] ?? 0.0;
                            final exceeds = !isInbound && qty > avail;
                            final projected =
                                isInbound ? avail + qty : avail - qty;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: exceeds
                                      ? AppColors.danger
                                      : AppColors.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          product.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          exceeds
                                              ? 'Excede disp. (${formatQty(avail)})'
                                              : '${formatQty(avail)} → ${formatQty(projected)} ${product.unit}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontFamily: 'monospace',
                                            color: exceeds
                                                ? AppColors.danger
                                                : Colors.white54,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    width: 72,
                                    child: TextField(
                                      controller: _qtyControllers[id],
                                      textAlign: TextAlign.center,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.bold,
                                      ),
                                      decoration: const InputDecoration(
                                        hintText: '0',
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 8,
                                        ),
                                      ),
                                      onChanged: (v) => setState(() {
                                        _quantities[id] =
                                            parseFlexibleDouble(v) ?? 0.0;
                                      }),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: Colors.white38,
                                    ),
                                    onPressed: () =>
                                        _addOrToggleProduct(product, avail),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                ),
                const SizedBox(height: 8),

                // Nota
                TextField(
                  controller: _noteController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Nota / referencia de factura u observación...',
                  ),
                ),
                const SizedBox(height: 10),

                // Confirmar
                SizedBox(
                  height: 44,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: _isSubmitting
                        ? null
                        : () => _submit(state.products, stockMap),
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : Icon(
                            isInbound
                                ? Icons.add_circle_outline_rounded
                                : Icons.remove_circle_outline_rounded,
                            size: 18,
                          ),
                    label: Text(
                      _isSubmitting
                          ? 'GUARDANDO EN TURSO...'
                          : (isInbound
                              ? 'REGISTRAR ENTRADA'
                              : 'REGISTRAR SALIDA'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _flowButton({
    required String label,
    required IconData icon,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        backgroundColor: selected ? color.withValues(alpha: 0.16) : AppColors.input,
        foregroundColor: selected ? color : Colors.white54,
        side: BorderSide(color: selected ? color : AppColors.border),
        padding: const EdgeInsets.symmetric(vertical: 12),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(
        label,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}