import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/entities/app_user.dart';
import '../../core/entities/inventory_transaction.dart';
import '../../core/entities/product.dart';
import '../shared/app_theme.dart';
import '../shared/format_helpers.dart';
import '../shared/status_badges.dart';
import '../state/inventory_cubit.dart';
import '../state/inventory_state.dart';

Future<void> showMobileMovementSheet(
  BuildContext context, {
  required AppUser currentUser,
  VoidCallback? onMovementCreated,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: false,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _MobileMovementSheet(
      currentUser: currentUser,
      onMovementCreated: onMovementCreated,
    ),
  );
}

class _MobileMovementSheet extends StatefulWidget {
  final AppUser currentUser;
  final VoidCallback? onMovementCreated;

  const _MobileMovementSheet({
    required this.currentUser,
    this.onMovementCreated,
  });

  @override
  State<_MobileMovementSheet> createState() => _MobileMovementSheetState();
}

class _MobileMovementSheetState extends State<_MobileMovementSheet> {
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final Map<String, double> _selectedItems = {};

  int _step = 0; // 0: Datos, 1: Productos, 2: Resumen
  TransactionType _type = TransactionType.inbound;
  late String _category;
  DateTime _selectedDate = DateTime.now();
  bool _onlySelected = false;
  bool _isSubmitting = false;

  Color get _accent =>
      _type == TransactionType.inbound ? AppColors.inbound : AppColors.outbound;

  @override
  void initState() {
    super.initState();
    _category = _firstAllowedCategory(_type);
  }

  @override
  void dispose() {
    _noteController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String _firstAllowedCategory(TransactionType type) {
    final cats = TransactionCategories.forType(type);
    for (final c in cats) {
      if (c != 'Ajuste de inventario' ||
          widget.currentUser.canDoInventoryAdjustment) {
        return c;
      }
    }
    return TransactionCategories.defaultCategory;
  }

  double _roundQty(double value) => double.parse(value.toStringAsFixed(2));

  void _changeType(TransactionType newType) {
    if (newType == _type) return;
    setState(() {
      _type = newType;
      _category = _firstAllowedCategory(newType);
    });
  }

  void _setQty(String productId, double newQty, double available) {
    final rounded = _roundQty(newQty);
    setState(() {
      if (rounded <= 0) {
        _selectedItems.remove(productId);
        return;
      }
      if (_type == TransactionType.outbound && rounded > available + 1e-9) {
        _selectedItems[productId] = _roundQty(available);
        showAppSnackBar(
          context,
          'Stock máximo disponible: ${formatQty(available)}.',
          isError: true,
        );
        return;
      }
      _selectedItems[productId] = rounded;
    });
  }

  void _incrementProduct(Product product, double available) {
    final current = _selectedItems[product.id] ?? 0.0;
    if (_type == TransactionType.outbound) {
      if (available <= 0) {
        showAppSnackBar(context, 'Sin stock disponible.', isError: true);
        return;
      }
      final next = current + 1.0;
      if (next > available + 1e-9) {
        if (current < available - 1e-9) {
          _setQty(product.id, available, available);
        } else {
          showAppSnackBar(
            context,
            'Ya alcanzaste el stock disponible (${formatQty(available)}).',
            isError: true,
          );
        }
        return;
      }
      _setQty(product.id, next, available);
    } else {
      _setQty(product.id, current + 1.0, available);
    }
  }

  void _decrementProduct(String productId, double available) {
    final current = _selectedItems[productId] ?? 0.0;
    _setQty(productId, current - 1.0, available);
  }

  Future<void> _openQtyDialog(Product product, double available) async {
    final current = _selectedItems[product.id] ?? 0.0;
    final result = await showDialog<double?>(
      context: context,
      builder: (_) => _QuantityInputDialog(
        product: product,
        type: _type,
        available: available,
        initialQty: current,
        accent: _accent,
      ),
    );

    if (result == null || !mounted) return;
    _setQty(product.id, result, available);
  }

  bool _hasStockIssues(Map<String, double> stockMap) {
    if (_selectedItems.isEmpty) return false;
    for (final entry in _selectedItems.entries) {
      if (entry.value <= 0) return true;
      if (_type == TransactionType.outbound) {
        final avail = stockMap[entry.key] ?? 0.0;
        if (entry.value > avail + 1e-9) return true;
      }
    }
    return false;
  }

  int _countStockIssues(Map<String, double> stockMap) {
    if (_type != TransactionType.outbound) return 0;
    int count = 0;
    for (final entry in _selectedItems.entries) {
      final avail = stockMap[entry.key] ?? 0.0;
      if (entry.value > avail + 1e-9) count++;
    }
    return count;
  }

  Future<void> _pickDate() async {
    final picked = await showAppDatePicker(
      context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submit(Map<String, double> stockMap) async {
    if (_selectedItems.isEmpty || _isSubmitting) return;
    if (_hasStockIssues(stockMap)) {
      showAppSnackBar(
        context,
        'Ajusta las cantidades que superan el stock disponible.',
        isError: true,
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final note = _noteController.text.trim();
    final ok = await context.read<InventoryCubit>().registerMovement(
          type: _type,
          items: Map<String, double>.from(_selectedItems),
          currentUser: widget.currentUser,
          category: _category,
          description: note.isEmpty ? null : note,
          customDate: _selectedDate,
        );

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (ok) {
      widget.onMovementCreated?.call();
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight = MediaQuery.sizeOf(context).height -
        MediaQuery.paddingOf(context).top -
        viewInsets;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: SizedBox(
        height: (availableHeight * 0.90).clamp(320.0, 760.0),
        child: BlocBuilder<InventoryCubit, InventoryState>(
          builder: (context, state) {
            if (state is! InventoryLoaded) {
              return Column(
                children: [
                  _buildHeader(),
                  const Divider(),
                  const Expanded(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
              );
            }

            final activeProducts =
                state.products.where((p) => p.isActive).toList()
                  ..sort(
                    (a, b) =>
                        a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                  );
            final stockMap = {
              for (final s in state.stockList) s.productId: s.currentQuantity,
            };
            final productMap = {for (final p in state.products) p.id: p};
            final issuesCount = _countStockIssues(stockMap);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(),
                _buildStepBar(),
                const Divider(),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: switch (_step) {
                      0 => _buildStepDetails(),
                      1 => _buildStepProducts(activeProducts, stockMap),
                      _ => _buildStepSummary(
                          productMap,
                          stockMap,
                          issuesCount,
                        ),
                    },
                  ),
                ),
                _buildFooter(stockMap, issuesCount),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader() {
    const titles = [
      'NUEVO MOVIMIENTO',
      'SELECCIONAR PRODUCTOS',
      'REVISAR Y CONFIRMAR',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _accent.withValues(alpha: 0.45)),
            ),
            child: Icon(
              _type == TransactionType.inbound
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
              color: _accent,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titles[_step],
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                    color: _accent,
                  ),
                ),
                Text(
                  'Paso ${_step + 1} de 3',
                  style: const TextStyle(
                    fontSize: 10,
                    fontFamily: 'monospace',
                    color: Colors.white54,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cerrar',
            icon: const Icon(Icons.close_rounded),
            onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _buildStepBar() {
    const labels = ['1. DATOS', '2. PRODUCTOS', '3. RESUMEN'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: Row(
        children: List.generate(3, (index) {
          final isCurrent = _step == index;
          final isEnabled = index < 2 || _selectedItems.isNotEmpty;
          final isDone = _step > index;

          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: index < 2 ? 6 : 0),
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: (!isEnabled || _isSubmitting)
                    ? null
                    : () => setState(() => _step = index),
                child: Column(
                  children: [
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: isCurrent
                            ? _accent
                            : isDone
                                ? _accent.withValues(alpha: 0.5)
                                : AppColors.border,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      index == 2 && _selectedItems.isNotEmpty
                          ? '${labels[index]} (${_selectedItems.length})'
                          : labels[index],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w800,
                        color: isCurrent
                            ? Colors.white
                            : isDone
                                ? Colors.white70
                                : Colors.white38,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // --- PASO 1: TIPO, CATEGORÍA, FECHA Y NOTA ---
  Widget _buildStepDetails() {
    final categories = TransactionCategories.forType(_type);
    final dateLabel = DateFormat('dd/MM/yyyy').format(_selectedDate);

    return SingleChildScrollView(
      key: const ValueKey('step_details'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'TIPO DE MOVIMIENTO',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
              color: Colors.white54,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _typeCard(
                  label: 'ENTRADA',
                  subtitle: 'Suma al stock',
                  icon: Icons.arrow_downward_rounded,
                  color: AppColors.inbound,
                  selected: _type == TransactionType.inbound,
                  onTap: () => _changeType(TransactionType.inbound),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _typeCard(
                  label: 'SALIDA',
                  subtitle: 'Resta del stock',
                  icon: Icons.arrow_upward_rounded,
                  color: AppColors.outbound,
                  selected: _type == TransactionType.outbound,
                  onTap: () => _changeType(TransactionType.outbound),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'CATEGORÍA',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
              color: Colors.white54,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: categories.map((cat) {
              final isLocked = cat == 'Ajuste de inventario' &&
                  !widget.currentUser.canDoInventoryAdjustment;
              final selected = _category == cat;

              return ChoiceChip(
                avatar: isLocked
                    ? const Icon(
                        Icons.lock_outline_rounded,
                        size: 14,
                        color: Colors.white38,
                      )
                    : null,
                label: Text(cat.toUpperCase()),
                selected: selected,
                showCheckmark: false,
                backgroundColor: AppColors.input,
                selectedColor: _accent.withValues(alpha: 0.2),
                side: BorderSide(
                  color: selected ? _accent : AppColors.border,
                ),
                labelStyle: TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  color: isLocked
                      ? Colors.white38
                      : selected
                          ? _accent
                          : Colors.white70,
                ),
                onSelected: (_) {
                  if (isLocked) {
                    showAppSnackBar(
                      context,
                      'Solo un Administrador puede registrar ajustes de inventario.',
                      isError: true,
                    );
                    return;
                  }
                  setState(() => _category = cat);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          const Text(
            'FECHA',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
              color: Colors.white54,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              backgroundColor: AppColors.input,
              side: const BorderSide(color: AppColors.border),
            ),
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_rounded, size: 16),
            label: Text(
              dateLabel,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'NOTA / DESCRIPCIÓN (OPCIONAL)',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
              color: Colors.white54,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _noteController,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'Ej: Factura #124, reposición de pasillo...',
              prefixIcon: Icon(Icons.notes_rounded, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _typeCard({
    required String label,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? color.withValues(alpha: 0.16) : AppColors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? color : AppColors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: color.withValues(alpha: 0.18),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: selected ? color : Colors.white,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- PASO 2: SELECTOR ESTABLE (NINGUNA CARD SE APILA ARRIBA) ---
  Widget _buildStepProducts(
    List<Product> activeProducts,
    Map<String, double> stockMap,
  ) {
    final q = _searchController.text.trim().toLowerCase();
    final filtered = activeProducts.where((p) {
      if (_onlySelected && !_selectedItems.containsKey(p.id)) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          (p.sku?.toLowerCase().contains(q) ?? false);
    }).toList();

    return Column(
      key: const ValueKey('step_products'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Buscar producto o SKU...',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    )
                  : null,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
          child: Row(
            children: [
              FilterChip(
                label: Text(
                  'AGREGADOS (${_selectedItems.length})',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                selected: _onlySelected,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                backgroundColor: AppColors.input,
                selectedColor: _accent.withValues(alpha: 0.2),
                side: BorderSide(
                  color: _onlySelected ? _accent : AppColors.border,
                ),
                onSelected: (v) => setState(() => _onlySelected = v),
              ),
              const Spacer(),
              Text(
                '${filtered.length} producto${filtered.length == 1 ? '' : 's'}',
                style: const TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  color: Colors.white54,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text(
                    'No hay productos para mostrar.',
                    style: TextStyle(color: Colors.white38, fontSize: 13),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final p = filtered[index];
                    final avail = stockMap[p.id] ?? 0.0;
                    final qty = _selectedItems[p.id] ?? 0.0;
                    final isSelected = qty > 0;
                    final isOutboundEmpty =
                        _type == TransactionType.outbound && avail <= 0;
                    final isOverStock = _type == TransactionType.outbound &&
                        qty > avail + 1e-9;

                    return Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? _accent.withValues(alpha: 0.10)
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isOverStock
                              ? AppColors.danger
                              : isSelected
                                  ? _accent.withValues(alpha: 0.65)
                                  : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isOutboundEmpty
                                        ? Colors.white38
                                        : Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    StockStatusBadge(
                                      stock: avail,
                                      minStock: p.minStock ?? 5.0,
                                      isActive: p.isActive,
                                    ),
                                    Text(
                                      'Stock: ${formatQty(avail)} ${p.unit.toUpperCase()}',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontFamily: 'monospace',
                                        color: Colors.white60,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (!isSelected)
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                backgroundColor: isOutboundEmpty
                                    ? Colors.transparent
                                    : _accent.withValues(alpha: 0.14),
                                side: BorderSide(
                                  color: isOutboundEmpty
                                      ? AppColors.border
                                      : _accent.withValues(alpha: 0.55),
                                ),
                              ),
                              onPressed: isOutboundEmpty
                                  ? null
                                  : () => _incrementProduct(p, avail),
                              child: Text(
                                isOutboundEmpty ? 'SIN STOCK' : '+ AGREGAR',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: isOutboundEmpty
                                      ? Colors.white24
                                      : _accent,
                                ),
                              ),
                            )
                          else
                            _buildInlineStepper(
                              product: p,
                              qty: qty,
                              available: avail,
                              isOverStock: isOverStock,
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildInlineStepper({
    required Product product,
    required double qty,
    required double available,
    required bool isOverStock,
  }) {
    final canAdd = _type == TransactionType.inbound || qty < available - 1e-9;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isOverStock ? AppColors.danger : _accent.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            constraints: const BoxConstraints(minWidth: 32, minHeight: 34),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.remove_rounded, size: 17),
            onPressed: () => _decrementProduct(product.id, available),
          ),
          InkWell(
            onTap: () => _openQtyDialog(product, available),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Text(
                formatQty(qty),
                style: TextStyle(
                  fontSize: 13,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                  color: isOverStock ? AppColors.danger : Colors.white,
                ),
              ),
            ),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 32, minHeight: 34),
            padding: EdgeInsets.zero,
            icon: Icon(
              Icons.add_rounded,
              size: 17,
              color: canAdd ? _accent : Colors.white24,
            ),
            onPressed:
                canAdd ? () => _incrementProduct(product, available) : null,
          ),
        ],
      ),
    );
  }

  // --- PASO 3: RESUMEN, PROYECCIÓN Y CONFIRMACIÓN ---
  Widget _buildStepSummary(
    Map<String, Product> productMap,
    Map<String, double> stockMap,
    int issuesCount,
  ) {
    final entries = _selectedItems.entries.toList();
    final note = _noteController.text.trim();
    final dateLabel = DateFormat('dd/MM/yyyy').format(_selectedDate);

    return Column(
      key: const ValueKey('step_summary'),
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FlowBadge(type: _type),
                        CategoryTag(category: _category),
                        Text(
                          dateLabel,
                          style: const TextStyle(
                            fontSize: 10,
                            fontFamily: 'monospace',
                            color: Colors.white54,
                          ),
                        ),
                      ],
                    ),
                    if (note.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              TextButton(
                onPressed: _isSubmitting ? null : () => setState(() => _step = 0),
                child: const Text(
                  'EDITAR',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        if (issuesCount > 0)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.danger.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AppColors.danger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$issuesCount producto${issuesCount == 1 ? '' : 's'} supera${issuesCount == 1 ? '' : 'n'} el stock disponible.',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'No quedan productos en este movimiento.',
                        style: TextStyle(color: Colors.white38, fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _step = 1),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('AGREGAR PRODUCTOS'),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final p = productMap[entry.key];
                    if (p == null) return const SizedBox.shrink();

                    final avail = stockMap[p.id] ?? 0.0;
                    final qty = entry.value;
                    final projected = _type == TransactionType.inbound
                        ? avail + qty
                        : avail - qty;
                    final isOverStock = projected < -1e-9;

                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isOverStock
                              ? AppColors.danger
                              : _accent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p.name,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Quitar',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: Colors.white54,
                                ),
                                onPressed: _isSubmitting
                                    ? null
                                    : () => _setQty(p.id, 0, avail),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Saldo: ${formatQty(avail)} → ${formatQty(projected)} ${p.unit.toUpperCase()}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w700,
                                    color:
                                        isOverStock ? AppColors.danger : _accent,
                                  ),
                                ),
                              ),
                              _buildInlineStepper(
                                product: p,
                                qty: qty,
                                available: avail,
                                isOverStock: isOverStock,
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildFooter(Map<String, double> stockMap, int issuesCount) {
    final hasItems = _selectedItems.isNotEmpty;
    final canConfirm = hasItems && issuesCount == 0 && !_isSubmitting;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      decoration: const BoxDecoration(
        color: AppColors.sidebar,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (_step > 0) ...[
            OutlinedButton.icon(
              onPressed:
                  _isSubmitting ? null : () => setState(() => _step -= 1),
              icon: const Icon(Icons.arrow_back_rounded, size: 16),
              label: Text(
                _step == 1 ? 'DATOS' : 'PRODUCTOS',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: SizedBox(
              height: 44,
              child: switch (_step) {
                0 => ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => setState(() => _step = 1),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    label: const Text(
                      'SELECCIONAR PRODUCTOS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                1 => ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.black,
                    ),
                    onPressed:
                        hasItems ? () => setState(() => _step = 2) : null,
                    icon: const Icon(Icons.checklist_rounded, size: 18),
                    label: Text(
                      hasItems
                          ? 'REVISAR (${_selectedItems.length})'
                          : 'AGREGA UN PRODUCTO',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                _ => ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: canConfirm ? () => _submit(stockMap) : null,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      _type == TransactionType.inbound
                          ? 'REGISTRAR ENTRADA'
                          : 'REGISTRAR SALIDA',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _QuantityInputDialog extends StatefulWidget {
  final Product product;
  final TransactionType type;
  final double available;
  final double initialQty;
  final Color accent;

  const _QuantityInputDialog({
    required this.product,
    required this.type,
    required this.available,
    required this.initialQty,
    required this.accent,
  });

  @override
  State<_QuantityInputDialog> createState() => _QuantityInputDialogState();
}

class _QuantityInputDialogState extends State<_QuantityInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialQty > 0 ? formatQty(widget.initialQty) : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      title: Text(
        widget.product.name,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Stock actual: ${formatQty(widget.available)} ${widget.product.unit.toUpperCase()}',
            style: const TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              color: Colors.white60,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Cantidad (${widget.product.unit.toUpperCase()})',
              hintText: 'Ej: 2.5',
            ),
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              final qty = parseFlexibleDouble(value.text) ?? 0.0;
              final projected = widget.type == TransactionType.inbound
                  ? widget.available + qty
                  : widget.available - qty;
              final invalid = widget.type == TransactionType.outbound &&
                  qty > widget.available + 1e-9;

              return Text(
                'Saldo proyectado: ${formatQty(projected)} ${widget.product.unit.toUpperCase()}',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                  color: invalid ? AppColors.danger : widget.accent,
                ),
              );
            },
          ),
        ],
      ),
      actions: [
        if (widget.initialQty > 0)
          TextButton(
            onPressed: () => Navigator.pop(context, 0.0),
            child: const Text(
              'QUITAR',
              style: TextStyle(color: AppColors.danger, fontSize: 11),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCELAR', style: TextStyle(fontSize: 11)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: widget.accent,
            foregroundColor: Colors.black,
          ),
          onPressed: () {
            final parsed = parseFlexibleDouble(_controller.text);
            if (parsed == null || parsed < 0) {
              showAppSnackBar(
                context,
                'Ingresa una cantidad válida.',
                isError: true,
              );
              return;
            }
            Navigator.pop(context, parsed);
          },
          child: const Text(
            'APLICAR',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
          ),
        ),
      ],
    );
  }
}