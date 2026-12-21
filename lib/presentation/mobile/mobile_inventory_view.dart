import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import '../../core/entities/product.dart';
import '../../core/entities/stock_status.dart';
import '../../core/utils/pdf_report_generator.dart';
import '../shared/app_theme.dart';
import '../shared/format_helpers.dart';
import '../shared/status_badges.dart';
import '../state/inventory_cubit.dart';
import '../state/inventory_state.dart';

enum _MobileStockFilter { all, low, out, inactive }

class MobileInventoryView extends StatefulWidget {
  const MobileInventoryView({super.key});

  @override
  State<MobileInventoryView> createState() => _MobileInventoryViewState();
}

class _MobileInventoryViewState extends State<MobileInventoryView> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedIds = {};

  _MobileStockFilter _stockFilter = _MobileStockFilter.all;
  double? _minQty;
  double? _maxQty;
  DateTime? _selectedDate;

  bool get _selectionMode => _selectedIds.isNotEmpty;
  bool get _hasAdvancedFilters =>
      _minQty != null || _maxQty != null || _selectedDate != null;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _clearAllFilters() {
    setState(() {
      _searchController.clear();
      _stockFilter = _MobileStockFilter.all;
      _minQty = null;
      _maxQty = null;
      _selectedDate = null;
      _selectedIds.clear();
    });
  }

  Future<void> _openAdvancedFilters() async {
    final result = await showModalBottomSheet<_FilterResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _InventoryFilterSheet(
        initialMin: _minQty,
        initialMax: _maxQty,
        initialDate: _selectedDate,
      ),
    );

    if (result == null || !mounted) return;
    setState(() {
      _minQty = result.min;
      _maxQty = result.max;
      _selectedDate = result.date;
    });
  }

  Future<void> _exportPdf(
    List<Product> products,
    List<StockStatus> stockList,
  ) async {
    try {
      final bytes = await PdfReportGenerator.generateStockReport(
        products: products,
        stockList: stockList,
        selectedIds: _selectedIds,
      );
      if (!mounted) return;
      await Printing.layoutPdf(
        onLayout: (format) async => bytes,
        name: 'Reporte_Inventario_TripleAAA.pdf',
      );
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Error al generar PDF: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<InventoryCubit, InventoryState>(
      builder: (context, state) {
        if (state is InventoryLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (state is InventoryError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cloud_off_rounded,
                    size: 46,
                    color: AppColors.danger,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    state.message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.danger, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () =>
                        context.read<InventoryCubit>().loadInventory(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('REINTENTAR'),
                  ),
                ],
              ),
            ),
          );
        }

        final loaded = state as InventoryLoaded;
        final Map<String, StockStatus> stockMap = {
          for (final s in loaded.stockList) s.productId: s,
        };

        final activeProducts = loaded.products.where((p) => p.isActive).toList();
        int lowCount = 0;
        int outCount = 0;
        for (final p in activeProducts) {
          final qty = stockMap[p.id]?.currentQuantity ?? 0.0;
          if (qty <= 0) {
            outCount++;
          } else if (qty <= (p.minStock ?? 5.0)) {
            lowCount++;
          }
        }

        final rows = _filterProducts(loaded.products, stockMap);

        return Column(
          children: [
            // KPIs compactos en una fila
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: _MiniKpi(
                      label: 'ACTIVOS',
                      value: '${activeProducts.length}',
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniKpi(
                      label: 'BAJO',
                      value: '$lowCount',
                      color: AppColors.warning,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniKpi(
                      label: 'AGOTADOS',
                      value: '$outCount',
                      color: AppColors.danger,
                    ),
                  ),
                ],
              ),
            ),

            // Barra de búsqueda + filtros + PDF
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Buscar producto o SKU...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 16),
                                onPressed: () =>
                                    setState(() => _searchController.clear()),
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Filtros por rango o fecha',
                    style: IconButton.styleFrom(
                      backgroundColor: _hasAdvancedFilters
                          ? AppColors.primary.withValues(alpha: 0.22)
                          : AppColors.input,
                      foregroundColor: _hasAdvancedFilters
                          ? AppColors.primary
                          : Colors.white70,
                    ),
                    icon: const Icon(Icons.tune_rounded, size: 20),
                    onPressed: _openAdvancedFilters,
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    tooltip: _selectionMode
                        ? 'Exportar PDF (${_selectedIds.length})'
                        : 'Exportar PDF',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 19),
                    onPressed: () =>
                        _exportPdf(loaded.products, loaded.stockList),
                  ),
                ],
              ),
            ),

            // Chips de filtro rápido
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                children: [
                  _filterChip('TODOS', _MobileStockFilter.all),
                  const SizedBox(width: 6),
                  _filterChip('BAJO', _MobileStockFilter.low),
                  const SizedBox(width: 6),
                  _filterChip('AGOTADOS', _MobileStockFilter.out),
                  const SizedBox(width: 6),
                  _filterChip('INACTIVOS', _MobileStockFilter.inactive),
                  if (_hasAdvancedFilters ||
                      _stockFilter != _MobileStockFilter.all ||
                      _searchController.text.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    ActionChip(
                      avatar: const Icon(
                        Icons.clear_all,
                        size: 14,
                        color: AppColors.danger,
                      ),
                      label: const Text(
                        'LIMPIAR',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.danger,
                        ),
                      ),
                      backgroundColor: AppColors.input,
                      side: const BorderSide(color: AppColors.border),
                      onPressed: _clearAllFilters,
                    ),
                  ],
                ],
              ),
            ),

            // Barra contextual cuando hay selección para PDF
            if (_selectionMode)
              Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      '${_selectedIds.length} seleccionado${_selectedIds.length == 1 ? '' : 's'}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setState(() {
                        _selectedIds.addAll(rows.map((p) => p.id));
                      }),
                      child: const Text(
                        'TODOS',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _selectedIds.clear()),
                      child: const Text(
                        'QUITAR',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Lista con Pull-to-Refresh
            Expanded(
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () =>
                    context.read<InventoryCubit>().loadInventory(),
                child: rows.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 90),
                          Center(
                            child: Text(
                              'No hay productos para mostrar con este filtro.',
                              style: TextStyle(
                                color: Colors.white38,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                        itemCount: rows.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final product = rows[index];
                          final stockEntry = stockMap[product.id];
                          final qty = stockEntry?.currentQuantity ?? 0.0;
                          final minStock = product.minStock ?? 5.0;
                          final selected = _selectedIds.contains(product.id);
                          final updatedStr = stockEntry != null
                              ? DateFormat('dd/MM/yy HH:mm')
                                  .format(stockEntry.lastUpdated)
                              : '—';

                          final qtyColor = !product.isActive
                              ? Colors.white38
                              : qty <= 0
                                  ? AppColors.danger
                                  : qty <= minStock
                                      ? AppColors.warning
                                      : AppColors.inbound;

                          return Material(
                            color: selected
                                ? AppColors.primary.withValues(alpha: 0.14)
                                : AppColors.card,
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onLongPress: () => _toggleSelection(product.id),
                              onTap: _selectionMode
                                  ? () => _toggleSelection(product.id)
                                  : null,
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: selected
                                        ? AppColors.primary
                                        : AppColors.border,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    if (_selectionMode)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 10),
                                        child: Icon(
                                          selected
                                              ? Icons.check_circle_rounded
                                              : Icons
                                                  .radio_button_unchecked_rounded,
                                          color: selected
                                              ? AppColors.primary
                                              : Colors.white38,
                                          size: 20,
                                        ),
                                      ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            product.name.toUpperCase(),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: product.isActive
                                                  ? Colors.white
                                                  : Colors.white38,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              StockStatusBadge(
                                                stock: qty,
                                                minStock: minStock,
                                                isActive: product.isActive,
                                              ),
                                              Text(
                                                'SKU: ${product.sku ?? 'N/A'}',
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  fontFamily: 'monospace',
                                                  color: Colors.white54,
                                                ),
                                              ),
                                              Text(
                                                'Mín: ${formatQty(minStock)}',
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  fontFamily: 'monospace',
                                                  color: Colors.white38,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Act: $updatedStr',
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontFamily: 'monospace',
                                              color: Colors.white38,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          formatQty(qty),
                                          style: TextStyle(
                                            fontSize: 22,
                                            fontFamily: 'monospace',
                                            fontWeight: FontWeight.w900,
                                            color: qtyColor,
                                          ),
                                        ),
                                        Text(
                                          product.unit.toUpperCase(),
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white54,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _filterChip(String label, _MobileStockFilter filter) {
    final selected = _stockFilter == filter;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _stockFilter = filter),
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

  List<Product> _filterProducts(
    List<Product> products,
    Map<String, StockStatus> stockMap,
  ) {
    final q = _searchController.text.trim().toLowerCase();

    final list = products.where((p) {
      if (_stockFilter == _MobileStockFilter.inactive) {
        if (p.isActive) return false;
      } else if (!p.isActive) {
        return false;
      }

      if (q.isNotEmpty) {
        final matchName = p.name.toLowerCase().contains(q);
        final matchSku = p.sku?.toLowerCase().contains(q) ?? false;
        if (!matchName && !matchSku) return false;
      }

      final stockEntry = stockMap[p.id];
      final qty = stockEntry?.currentQuantity ?? 0.0;
      final minStock = p.minStock ?? 5.0;

      if (_stockFilter == _MobileStockFilter.low &&
          (qty <= 0 || qty > minStock)) {
        return false;
      }
      if (_stockFilter == _MobileStockFilter.out && qty > 0) return false;
      if (_minQty != null && qty < _minQty!) return false;
      if (_maxQty != null && qty > _maxQty!) return false;

      if (_selectedDate != null) {
        final updated = stockEntry?.lastUpdated;
        if (updated == null) return false;
        if (updated.year != _selectedDate!.year ||
            updated.month != _selectedDate!.month ||
            updated.day != _selectedDate!.day) {
          return false;
        }
      }
      return true;
    }).toList();

    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }
}

class _MiniKpi extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniKpi({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
              color: Colors.white54,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterResult {
  final double? min;
  final double? max;
  final DateTime? date;

  const _FilterResult({this.min, this.max, this.date});
}

class _InventoryFilterSheet extends StatefulWidget {
  final double? initialMin;
  final double? initialMax;
  final DateTime? initialDate;

  const _InventoryFilterSheet({
    this.initialMin,
    this.initialMax,
    this.initialDate,
  });

  @override
  State<_InventoryFilterSheet> createState() => _InventoryFilterSheetState();
}

class _InventoryFilterSheetState extends State<_InventoryFilterSheet> {
  late final TextEditingController _minController;
  late final TextEditingController _maxController;
  DateTime? _date;

  @override
  void initState() {
    super.initState();
    _minController = TextEditingController(
      text: widget.initialMin != null ? formatQty(widget.initialMin!) : '',
    );
    _maxController = TextEditingController(
      text: widget.initialMax != null ? formatQty(widget.initialMax!) : '',
    );
    _date = widget.initialDate;
  }

  @override
  void dispose() {
    _minController.dispose();
    _maxController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        16,
        18,
        18 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'FILTROS AVANZADOS',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _minController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Stock mínimo'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _maxController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Stock máximo'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await showAppDatePicker(
                context,
                initialDate: _date ?? DateTime.now(),
                firstDate: DateTime(2020),
              );
              if (picked != null && mounted) {
                setState(() => _date = picked);
              }
            },
            icon: const Icon(Icons.calendar_today_rounded, size: 16),
            label: Text(
              _date != null
                  ? 'Actualizado el ${DateFormat('dd/MM/yyyy').format(_date!)}'
                  : 'Filtrar por fecha de actualización',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.pop(context, const _FilterResult()),
                  child: const Text('LIMPIAR'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(
                    context,
                    _FilterResult(
                      min: parseFlexibleDouble(_minController.text),
                      max: parseFlexibleDouble(_maxController.text),
                      date: _date,
                    ),
                  ),
                  child: const Text(
                    'APLICAR',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}