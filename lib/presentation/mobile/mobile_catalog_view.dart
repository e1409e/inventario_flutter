import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/entities/app_user.dart';
import '../../core/entities/product.dart';
import '../shared/app_theme.dart';
import '../shared/format_helpers.dart';
import '../shared/status_badges.dart';
import '../state/inventory_cubit.dart';
import '../state/inventory_state.dart';

class MobileCatalogView extends StatefulWidget {
  final AppUser currentUser;

  const MobileCatalogView({super.key, required this.currentUser});

  @override
  State<MobileCatalogView> createState() => _MobileCatalogViewState();
}

class _MobileCatalogViewState extends State<MobileCatalogView> {
  final TextEditingController _searchController = TextEditingController();
  bool _showInactive = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openProductForm({Product? editing}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _ProductFormSheet(
        currentUser: widget.currentUser,
        editingProduct: editing,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = widget.currentUser.canManageCatalog;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              heroTag: 'fab_mobile_catalog',
              backgroundColor: AppColors.catalog,
              foregroundColor: Colors.black,
              onPressed: () => _openProductForm(),
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'PRODUCTO',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
              ),
            )
          : null,
      body: Column(
        children: [
          if (!canEdit)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.input,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 16,
                    color: Colors.white54,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Modo solo lectura: solo un Administrador puede modificar el catálogo.',
                      style: TextStyle(fontSize: 11, color: Colors.white60),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Buscar producto o SKU...',
                      prefixIcon: Icon(Icons.search, size: 18),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text(
                    'INACT.',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                  ),
                  selected: _showInactive,
                  showCheckmark: false,
                  onSelected: (v) => setState(() => _showInactive = v),
                  selectedColor: AppColors.catalog.withValues(alpha: 0.2),
                  backgroundColor: AppColors.input,
                  side: BorderSide(
                    color: _showInactive ? AppColors.catalog : AppColors.border,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: BlocBuilder<InventoryCubit, InventoryState>(
              builder: (context, state) {
                if (state is InventoryLoading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (state is InventoryError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        state.message,
                        style: const TextStyle(color: AppColors.danger),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                final loaded = state as InventoryLoaded;
                final stockMap = {
                  for (final s in loaded.stockList)
                    s.productId: s.currentQuantity,
                };
                final q = _searchController.text.trim().toLowerCase();
                final filtered = loaded.products.where((p) {
                  if (!_showInactive && !p.isActive) return false;
                  if (q.isEmpty) return true;
                  return p.name.toLowerCase().contains(q) ||
                      (p.sku?.toLowerCase().contains(q) ?? false);
                }).toList();

                return RefreshIndicator(
                  color: AppColors.catalog,
                  onRefresh: () =>
                      context.read<InventoryCubit>().loadInventory(),
                  child: filtered.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 90),
                            Center(
                              child: Text(
                                'No se encontraron productos.',
                                style: TextStyle(color: Colors.white38),
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(
                            12,
                            4,
                            12,
                            canEdit ? 86 : 20,
                          ),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final p = filtered[index];
                            final qty = stockMap[p.id] ?? 0.0;

                            return Container(
                              decoration: BoxDecoration(
                                color: AppColors.card,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                title: Text(
                                  p.name,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: p.isActive
                                        ? Colors.white
                                        : Colors.white38,
                                  ),
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      StockStatusBadge(
                                        stock: qty,
                                        minStock: p.minStock ?? 5.0,
                                        isActive: p.isActive,
                                      ),
                                      Text(
                                        'SKU: ${p.sku ?? 'N/A'}',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontFamily: 'monospace',
                                          color: Colors.white54,
                                        ),
                                      ),
                                      Text(
                                        '${p.unit.toUpperCase()} • Mín: ${formatQty(p.minStock ?? 5.0)}',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontFamily: 'monospace',
                                          color: Colors.white38,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                trailing: canEdit
                                    ? IconButton(
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 20,
                                          color: AppColors.catalog,
                                        ),
                                        onPressed: () =>
                                            _openProductForm(editing: p),
                                      )
                                    : Text(
                                        formatQty(qty),
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                        ),
                                      ),
                              ),
                            );
                          },
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductFormSheet extends StatefulWidget {
  final AppUser currentUser;
  final Product? editingProduct;

  const _ProductFormSheet({
    required this.currentUser,
    this.editingProduct,
  });

  @override
  State<_ProductFormSheet> createState() => _ProductFormSheetState();
}

class _ProductFormSheetState extends State<_ProductFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _skuController;
  late final TextEditingController _minStockController;
  late String _selectedUnit;
  late bool _isActive;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.editingProduct;
    _nameController = TextEditingController(text: p?.name ?? '');
    _skuController = TextEditingController(text: p?.sku ?? '');
    _minStockController = TextEditingController(
      text: p != null ? formatQty(p.minStock ?? 5.0) : '5',
    );
    _selectedUnit = p != null ? p.unit.toLowerCase() : 'unidad';
    _isActive = p?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _skuController.dispose();
    _minStockController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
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

    if (widget.editingProduct == null) {
      ok = await cubit.addProduct(
        name: name,
        unit: _selectedUnit,
        sku: sku.isEmpty ? null : sku,
        minStock: minStock,
        currentUser: widget.currentUser,
      );
    } else {
      ok = await cubit.updateProduct(
        widget.editingProduct!.copyWith(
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
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final unitOptions = kUnitOptions.contains(_selectedUnit)
        ? kUnitOptions
        : [...kUnitOptions, _selectedUnit];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        14,
        18,
        18 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.editingProduct == null
                      ? 'NUEVO PRODUCTO'
                      : 'EDITAR PRODUCTO',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.catalog,
                    letterSpacing: 1.0,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nombre del Producto',
                prefixIcon: Icon(Icons.shopping_bag_outlined, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _skuController,
              decoration: const InputDecoration(
                labelText: 'SKU / Código Interno (opcional)',
                prefixIcon: Icon(Icons.qr_code_rounded, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('mob_unit_$_selectedUnit'),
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
                      child: Text(
                        u.toUpperCase(),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedUnit = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _minStockController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Stock Mínimo (alerta)',
                prefixIcon: Icon(Icons.warning_amber_rounded, size: 18),
              ),
            ),
            if (widget.editingProduct != null) ...[
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Producto activo en catálogo',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                value: _isActive,
                activeThumbColor: AppColors.inbound,
                onChanged: (v) => setState(() => _isActive = v),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 46,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.catalog,
                  foregroundColor: Colors.black,
                ),
                onPressed: _isSaving ? null : _save,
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
                  widget.editingProduct == null ? 'GUARDAR' : 'ACTUALIZAR',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}