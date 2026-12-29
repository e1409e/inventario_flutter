import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/entities/app_user.dart';
import '../../core/entities/product.dart';
import '../shared/app_theme.dart';
import '../shared/format_helpers.dart';
import '../shared/status_badges.dart';
import '../state/inventory_cubit.dart';
import '../state/inventory_state.dart';

class DesktopCatalogView extends StatefulWidget {
  final AppUser currentUser;
  final FocusNode searchFocusNode;

  const DesktopCatalogView({
    super.key,
    required this.currentUser,
    required this.searchFocusNode,
  });

  @override
  State<DesktopCatalogView> createState() => DesktopCatalogViewState();
}

class DesktopCatalogViewState extends State<DesktopCatalogView> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _skuController = TextEditingController();
  final TextEditingController _minStockController =
      TextEditingController(text: '5');
  final FocusNode _nameFocusNode = FocusNode();

  Product? _editingProduct;
  String _selectedUnit = 'unidad';
  bool _isActive = true;
  bool _showInactive = false;
  bool _isSaving = false;

  void startNewProduct() {
    setState(() {
      _editingProduct = null;
      _nameController.clear();
      _skuController.clear();
      _minStockController.text = '5';
      _selectedUnit = 'unidad';
      _isActive = true;
    });
    if (widget.currentUser.canManageCatalog) {
      _nameFocusNode.requestFocus();
    }
  }

  void clearSearch() {
    setState(() => _searchController.clear());
  }

  void _startEdit(Product p) {
    final normalizedUnit = p.unit.toLowerCase();
    setState(() {
      _editingProduct = p;
      _nameController.text = p.name;
      _skuController.text = p.sku ?? '';
      _minStockController.text = formatQty(p.minStock ?? 5.0);
      _selectedUnit = normalizedUnit;
      _isActive = p.isActive;
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _nameController.dispose();
    _skuController.dispose();
    _minStockController.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  Future<void> _saveProduct() async {
    final name = _nameController.text.trim();
    final sku = _skuController.text.trim();
    final minStock = parseFlexibleDouble(_minStockController.text) ?? 5.0;

    if (name.isEmpty) {
      showAppSnackBar(
        context,
        'El nombre del producto es obligatorio.',
        isError: true,
      );
      return;
    }

    setState(() => _isSaving = true);
    final cubit = context.read<InventoryCubit>();
    bool ok;

    if (_editingProduct == null) {
      ok = await cubit.addProduct(
        name: name,
        unit: _selectedUnit,
        sku: sku.isEmpty ? null : sku,
        minStock: minStock,
        currentUser: widget.currentUser,
      );
    } else {
      ok = await cubit.updateProduct(
        _editingProduct!.copyWith(
          name: name,
          unit: _selectedUnit,
          sku: sku.isEmpty ? null : sku,
          minStock: minStock,
          isActive: _isActive,
        ),
        currentUser: widget.currentUser,
      );
    }

    if (!mounted) return;
    setState(() => _isSaving = false);
    if (ok) startNewProduct();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Panel izquierdo: tabla del catálogo
          Expanded(
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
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
                        const SizedBox(width: 12),
                        FilterChip(
                          label: const Text(
                            'MOSTRAR INACTIVOS',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          selected: _showInactive,
                          onSelected: (v) => setState(() => _showInactive = v),
                          selectedColor:
                              AppColors.catalog.withValues(alpha: 0.2),
                        ),
                        if (widget.currentUser.canManageCatalog) ...[
                          const SizedBox(width: 10),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.catalog,
                              foregroundColor: Colors.black,
                            ),
                            onPressed: startNewProduct,
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text(
                              'NUEVO (Ctrl+N)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Divider(),
                  Expanded(
                    child: BlocBuilder<InventoryCubit, InventoryState>(
                      builder: (context, state) {
                        if (state is! InventoryLoaded) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        final q = _searchController.text.trim().toLowerCase();
                        final stockMap = {
                          for (final s in state.stockList)
                            s.productId: s.currentQuantity,
                        };
                        final filtered = state.products.where((p) {
                          if (!_showInactive && !p.isActive) return false;
                          if (q.isEmpty) return true;
                          return p.name.toLowerCase().contains(q) ||
                              (p.sku?.toLowerCase().contains(q) ?? false);
                        }).toList();

                        return LayoutBuilder(
                          builder: (context, constraints) {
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
                                    columns: const [
                                      DataColumn(label: Text('PRODUCTO')),
                                      DataColumn(label: Text('SKU')),
                                      DataColumn(label: Text('UNIDAD')),
                                      DataColumn(
                                        label: Text('STOCK MÍN.'),
                                        numeric: true,
                                      ),
                                      DataColumn(
                                        label: Text('STOCK ACTUAL'),
                                        numeric: true,
                                      ),
                                      DataColumn(label: Text('ESTADO')),
                                      DataColumn(label: Text('ACCIÓN')),
                                    ],
                                    rows: filtered.map((p) {
                                      final isEditing =
                                          _editingProduct?.id == p.id;
                                      final qty = stockMap[p.id] ?? 0.0;
                                      return DataRow(
                                        selected: isEditing,
                                        color: WidgetStateProperty.resolveWith(
                                          (_) => isEditing
                                              ? AppColors.catalog
                                                  .withValues(alpha: 0.12)
                                              : null,
                                        ),
                                        cells: [
                                          DataCell(
                                            Text(
                                              p.name,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                color: p.isActive
                                                    ? Colors.white
                                                    : Colors.white38,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              p.sku ?? 'N/A',
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 12,
                                                color: Colors.white60,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(p.unit.toUpperCase()),
                                          ),
                                          DataCell(
                                            Text(
                                              formatQty(p.minStock ?? 5.0),
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              formatQty(qty),
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            StockStatusBadge(
                                              stock: qty,
                                              minStock: p.minStock ?? 5.0,
                                              isActive: p.isActive,
                                            ),
                                          ),
                                          DataCell(
                                            IconButton(
                                              icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 18,
                                              ),
                                              tooltip: 'Editar producto',
                                              onPressed: widget.currentUser
                                                      .canManageCatalog
                                                  ? () => _startEdit(p)
                                                  : null,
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
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),

          // Panel derecho: Editor
          SizedBox(
            width: 350,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: widget.currentUser.canManageCatalog
                    ? _buildEditorForm()
                    : _buildReadOnlyNotice(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditorForm() {
    final unitOptions = kUnitOptions.contains(_selectedUnit)
        ? kUnitOptions
        : [...kUnitOptions, _selectedUnit];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _editingProduct == null
              ? 'REGISTRAR NUEVO PRODUCTO'
              : 'EDITAR PRODUCTO',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AppColors.catalog,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _nameController,
          focusNode: _nameFocusNode,
          decoration: const InputDecoration(
            labelText: 'Nombre del Producto',
            prefixIcon: Icon(Icons.shopping_bag_outlined, size: 18),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _skuController,
          decoration: const InputDecoration(
            labelText: 'SKU / Código Interno (opcional)',
            prefixIcon: Icon(Icons.qr_code_rounded, size: 18),
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          key: ValueKey('unit_$_selectedUnit'),
          initialValue: _selectedUnit,
          dropdownColor: AppColors.input,
          decoration: const InputDecoration(
            labelText: 'Unidad de Medida',
            prefixIcon: Icon(Icons.straighten_rounded, size: 18),
          ),
          items: unitOptions
              .map(
                (u) => DropdownMenuItem(
                  value: u,
                  child: Text(u.toUpperCase(), style: const TextStyle(fontSize: 12)),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) setState(() => _selectedUnit = v);
          },
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _minStockController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Stock Mínimo (alerta)',
            prefixIcon: Icon(Icons.warning_amber_rounded, size: 18),
          ),
        ),
        if (_editingProduct != null) ...[
          const SizedBox(height: 14),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Producto activo en catálogo',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Los inactivos no aparecen para nuevos movimientos',
              style: TextStyle(fontSize: 10, color: Colors.white54),
            ),
            value: _isActive,
            activeThumbColor: AppColors.inbound,
            onChanged: (v) => setState(() => _isActive = v),
          ),
        ],
        const Spacer(),
        Row(
          children: [
            if (_editingProduct != null) ...[
              Expanded(
                child: OutlinedButton(
                  onPressed: startNewProduct,
                  child: const Text('CANCELAR'),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 44,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.catalog,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: _isSaving ? null : _saveProduct,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: Text(
                    _editingProduct == null ? 'GUARDAR' : 'ACTUALIZAR',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReadOnlyNotice() {
    return const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.lock_outline_rounded, size: 42, color: Colors.white24),
        SizedBox(height: 12),
        Text(
          'MODO SOLO LECTURA',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: 1.0,
            color: Colors.white70,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Tu rol Operador puede consultar productos, pero solo un Administrador puede crearlos o modificarlos.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Colors.white54),
        ),
      ],
    );
  }
}