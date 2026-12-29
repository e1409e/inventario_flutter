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

enum _StockFilter { all, low, out, inactive }

class DesktopInventoryView extends StatefulWidget {
  final FocusNode searchFocusNode;

  const DesktopInventoryView({super.key, required this.searchFocusNode});

  @override
  State<DesktopInventoryView> createState() => DesktopInventoryViewState();
}

class DesktopInventoryViewState extends State<DesktopInventoryView> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _minController = TextEditingController();
  final TextEditingController _maxController = TextEditingController();
  final Set<String> _selectedIds = {};

  _StockFilter _stockFilter = _StockFilter.all;
  DateTime? _selectedDate;
  int _sortColumnIndex = 1; // Producto
  bool _sortAscending = true;

  void clearActiveFilters() {
    setState(() {
      _searchController.clear();
      _minController.clear();
      _maxController.clear();
      _selectedDate = null;
      _stockFilter = _StockFilter.all;
      _selectedIds.clear();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _minController.dispose();
    _maxController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showAppDatePicker(
      context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2020),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 48,
                  color: AppColors.danger,
                ),
                const SizedBox(height: 12),
                Text(
                  state.message,
                  style: const TextStyle(color: AppColors.danger),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () =>
                      context.read<InventoryCubit>().loadInventory(),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('REINTENTAR CONEXIÓN'),
                ),
              ],
            ),
          );
        }

        final loaded = state as InventoryLoaded;
        final Map<String, StockStatus> stockMap = {
          for (final s in loaded.stockList) s.productId: s,
        };

        // KPIs solo sobre productos activos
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

        final rows = _filterAndSort(loaded.products, stockMap);

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. KPIs compactos a todo lo ancho
              Row(
                children: [
                  Expanded(
                    child: _KpiCard(
                      label: 'PRODUCTOS ACTIVOS',
                      value: '${activeProducts.length}',
                      color: AppColors.primary,
                      icon: Icons.inventory_2_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _KpiCard(
                      label: 'STOCK BAJO',
                      value: '$lowCount',
                      color: AppColors.warning,
                      icon: Icons.warning_amber_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _KpiCard(
                      label: 'AGOTADOS',
                      value: '$outCount',
                      color: AppColors.danger,
                      icon: Icons.remove_shopping_cart_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _KpiCard(
                      label: 'SELECCIONADOS (PDF)',
                      value: _selectedIds.isEmpty
                          ? 'Todos (${rows.length})'
                          : '${_selectedIds.length}',
                      color: AppColors.inbound,
                      icon: Icons.picture_as_pdf_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 2. Barra de filtros inline desktop
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 280,
                        child: TextField(
                          controller: _searchController,
                          focusNode: widget.searchFocusNode,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            hintText: 'Buscar producto o SKU... (Ctrl+F)',
                            prefixIcon: Icon(Icons.search, size: 18),
                          ),
                        ),
                      ),
                      _buildFilterChip('TODOS', _StockFilter.all),
                      _buildFilterChip('STOCK BAJO', _StockFilter.low),
                      _buildFilterChip('AGOTADOS', _StockFilter.out),
                      _buildFilterChip('INACTIVOS', _StockFilter.inactive),
                      SizedBox(
                        width: 96,
                        child: TextField(
                          controller: _minController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(hintText: 'Mín.'),
                        ),
                      ),
                      SizedBox(
                        width: 96,
                        child: TextField(
                          controller: _maxController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(hintText: 'Máx.'),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.calendar_today, size: 14),
                        label: Text(
                          _selectedDate != null
                              ? DateFormat('dd/MM/yy').format(_selectedDate!)
                              : 'Fecha act.',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      if (_hasActiveFilters)
                        TextButton.icon(
                          onPressed: clearActiveFilters,
                          icon: const Icon(
                            Icons.clear_all,
                            size: 16,
                            color: AppColors.danger,
                          ),
                          label: const Text(
                            'LIMPIAR',
                            style: TextStyle(color: AppColors.danger),
                          ),
                        ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.danger,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () =>
                            _exportPdf(loaded.products, loaded.stockList),
                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                        label: Text(
                          _selectedIds.isEmpty
                              ? 'EXPORTAR PDF'
                              : 'PDF (${_selectedIds.length})',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 3. Tabla a ancho completo
              Expanded(
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: rows.isEmpty
                      ? const Center(
                          child: Text(
                            'No hay productos que coincidan con el filtro.',
                            style: TextStyle(color: Colors.white38),
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final allVisibleSelected = rows.isNotEmpty &&
                                rows.every((p) => _selectedIds.contains(p.id));

                            return SingleChildScrollView(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minWidth: constraints.maxWidth,
                                  ),
                                  child: DataTable(
                                    headingRowColor: WidgetStateProperty.all(
                                      AppColors.sidebar,
                                    ),
                                    dataRowMinHeight: 46,
                                    dataRowMaxHeight: 52,
                                    columnSpacing: 22,
                                    sortColumnIndex: _sortColumnIndex,
                                    sortAscending: _sortAscending,
                                    columns: [
                                      DataColumn(
                                        label: Checkbox(
                                          value: allVisibleSelected,
                                          activeColor: AppColors.primary,
                                          onChanged: (checked) {
                                            setState(() {
                                              if (checked == true) {
                                                _selectedIds.addAll(
                                                  rows.map((p) => p.id),
                                                );
                                              } else {
                                                _selectedIds.removeAll(
                                                  rows.map((p) => p.id),
                                                );
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                      DataColumn(
                                        label: const Text('PRODUCTO'),
                                        onSort: (i, asc) => setState(() {
                                          _sortColumnIndex = i;
                                          _sortAscending = asc;
                                        }),
                                      ),
                                      DataColumn(
                                        label: const Text('SKU / IPN'),
                                        onSort: (i, asc) => setState(() {
                                          _sortColumnIndex = i;
                                          _sortAscending = asc;
                                        }),
                                      ),
                                      const DataColumn(label: Text('UNIDAD')),
                                      DataColumn(
                                        label: const Text('STOCK ACTUAL'),
                                        numeric: true,
                                        onSort: (i, asc) => setState(() {
                                          _sortColumnIndex = i;
                                          _sortAscending = asc;
                                        }),
                                      ),
                                      const DataColumn(
                                        label: Text('MÍNIMO'),
                                        numeric: true,
                                      ),
                                      const DataColumn(label: Text('ESTADO')),
                                      DataColumn(
                                        label: const Text('ÚLT. ACTUALIZACIÓN'),
                                        onSort: (i, asc) => setState(() {
                                          _sortColumnIndex = i;
                                          _sortAscending = asc;
                                        }),
                                      ),
                                    ],
                                    rows: rows.map((product) {
                                      final stockEntry = stockMap[product.id];
                                      final qty =
                                          stockEntry?.currentQuantity ?? 0.0;
                                      final minStock = product.minStock ?? 5.0;
                                      final updatedStr = stockEntry != null
                                          ? DateFormat('dd/MM/yy HH:mm')
                                              .format(stockEntry.lastUpdated)
                                          : '—';
                                      final selected =
                                          _selectedIds.contains(product.id);
                                      final qtyColor = !product.isActive
                                          ? Colors.white38
                                          : qty <= 0
                                              ? AppColors.danger
                                              : qty <= minStock
                                                  ? AppColors.warning
                                                  : AppColors.inbound;

                                      return DataRow(
                                        selected: selected,
                                        color: WidgetStateProperty.resolveWith(
                                          (states) => selected
                                              ? AppColors.primary
                                                  .withValues(alpha: 0.1)
                                              : null,
                                        ),
                                        cells: [
                                          DataCell(
                                            Checkbox(
                                              value: selected,
                                              activeColor: AppColors.primary,
                                              onChanged: (_) => setState(() {
                                                if (selected) {
                                                  _selectedIds
                                                      .remove(product.id);
                                                } else {
                                                  _selectedIds.add(product.id);
                                                }
                                              }),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              product.name.toUpperCase(),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                color: product.isActive
                                                    ? Colors.white
                                                    : Colors.white38,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              product.sku ?? 'N/A',
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 12,
                                                color: Colors.white60,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              product.unit.toUpperCase(),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: Colors.white70,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              formatQty(qty),
                                              style: TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 14,
                                                fontWeight: FontWeight.w900,
                                                color: qtyColor,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              formatQty(minStock),
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 12,
                                                color: Colors.white54,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            StockStatusBadge(
                                              stock: qty,
                                              minStock: minStock,
                                              isActive: product.isActive,
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              updatedStr,
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 11,
                                                color: Colors.white54,
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  bool get _hasActiveFilters =>
      _searchController.text.isNotEmpty ||
      _minController.text.isNotEmpty ||
      _maxController.text.isNotEmpty ||
      _selectedDate != null ||
      _stockFilter != _StockFilter.all ||
      _selectedIds.isNotEmpty;

  Widget _buildFilterChip(String label, _StockFilter filter) {
    final selected = _stockFilter == filter;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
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

  List<Product> _filterAndSort(
    List<Product> products,
    Map<String, StockStatus> stockMap,
  ) {
    final q = _searchController.text.trim().toLowerCase();
    final minVal = parseFlexibleDouble(_minController.text);
    final maxVal = parseFlexibleDouble(_maxController.text);

    final filtered = products.where((p) {
      if (_stockFilter == _StockFilter.inactive) {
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

      if (_stockFilter == _StockFilter.low && (qty <= 0 || qty > minStock)) {
        return false;
      }
      if (_stockFilter == _StockFilter.out && qty > 0) return false;
      if (minVal != null && qty < minVal) return false;
      if (maxVal != null && qty > maxVal) return false;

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

    filtered.sort((a, b) {
      int cmp;
      switch (_sortColumnIndex) {
        case 2:
          cmp = (a.sku ?? '').compareTo(b.sku ?? '');
        case 4:
          final qa = stockMap[a.id]?.currentQuantity ?? 0.0;
          final qb = stockMap[b.id]?.currentQuantity ?? 0.0;
          cmp = qa.compareTo(qb);
        case 7:
          final da = stockMap[a.id]?.lastUpdated ?? DateTime(2000);
          final db = stockMap[b.id]?.lastUpdated ?? DateTime(2000);
          cmp = da.compareTo(db);
        default:
          cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }
      return _sortAscending ? cmp : -cmp;
    });

    return filtered;
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: Colors.white54,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}