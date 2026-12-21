import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/entities/app_user.dart';
import '../shared/app_theme.dart';
import '../shared/format_helpers.dart';
import '../shared/purge_backup_dialog.dart';
import '../shared/status_badges.dart';
import '../shared/users_management_dialog.dart';
import '../state/auth_cubit.dart';
import '../state/auth_state.dart';
import '../state/inventory_cubit.dart';
import '../state/inventory_state.dart';
import '../state/transactions_cubit.dart';
import 'desktop_catalog_view.dart';
import 'desktop_inventory_view.dart';
import 'desktop_transactions_view.dart';

class DesktopShell extends StatefulWidget {
  final AppUser user;

  const DesktopShell({super.key, required this.user});

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _txLoadedOnce = false;

  final FocusNode _inventorySearchFocus = FocusNode();
  final FocusNode _txSearchFocus = FocusNode();
  final FocusNode _catalogSearchFocus = FocusNode();

  final GlobalKey<DesktopInventoryViewState> _inventoryKey = GlobalKey();
  final GlobalKey<DesktopTransactionsViewState> _txKey = GlobalKey();
  final GlobalKey<DesktopCatalogViewState> _catalogKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    context.read<InventoryCubit>().loadInventoryIfStale();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _inventorySearchFocus.dispose();
    _txSearchFocus.dispose();
    _catalogSearchFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<InventoryCubit>().loadInventoryIfStale();
    }
  }

  void _goTo(int index) {
    setState(() => _selectedIndex = index);
    if (index == 1 && !_txLoadedOnce) {
      _txLoadedOnce = true;
      context.read<TransactionsCubit>().loadPage(page: 1);
    }
  }

  void _focusSearch() {
    switch (_selectedIndex) {
      case 0:
        _inventorySearchFocus.requestFocus();
      case 1:
        _txSearchFocus.requestFocus();
      case 2:
        _catalogSearchFocus.requestFocus();
    }
  }

  void _triggerNew() {
    if (_selectedIndex == 1) {
      _txKey.currentState?.focusNewMovement();
    } else if (_selectedIndex == 2) {
      _catalogKey.currentState?.startNewProduct();
    } else {
      _goTo(1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _txKey.currentState?.focusNewMovement();
      });
    }
  }

  void _handleEscape() {
    FocusScope.of(context).unfocus();
    switch (_selectedIndex) {
      case 0:
        _inventoryKey.currentState?.clearActiveFilters();
      case 1:
        _txKey.currentState?.clearHistorySearch();
      case 2:
        _catalogKey.currentState?.startNewProduct();
        _catalogKey.currentState?.clearSearch();
    }
  }

  @override
  Widget build(BuildContext context) {
    const titles = [
      'INVENTARIO DISPONIBLE',
      'MOVIMIENTOS E HISTORIAL',
      'CATÁLOGO MAESTRO',
    ];

    return MultiBlocListener(
      listeners: [
        BlocListener<InventoryCubit, InventoryState>(
          listener: (context, state) {
            if (state is InventoryLoaded && state.actionMessage != null) {
              showAppSnackBar(
                context,
                state.actionMessage!,
                isError: state.isActionError,
              );
            }
          },
        ),
        BlocListener<AuthCubit, AuthState>(
          listenWhen: (prev, curr) =>
              curr is AuthAuthenticated && curr.feedbackMessage != null,
          listener: (context, state) {
            final auth = state as AuthAuthenticated;
            showAppSnackBar(
              context,
              auth.feedbackMessage!,
              isError: auth.isErrorFeedback,
            );
          },
        ),
      ],
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.f5): () =>
              context.read<InventoryCubit>().loadInventory(),
          const SingleActivator(LogicalKeyboardKey.keyR, control: true): () =>
              context.read<InventoryCubit>().loadInventory(),
          const SingleActivator(LogicalKeyboardKey.keyF, control: true):
              _focusSearch,
          const SingleActivator(LogicalKeyboardKey.keyN, control: true):
              _triggerNew,
          const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
              _goTo(0),
          const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
              _goTo(1),
          const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
              _goTo(2),
          const SingleActivator(LogicalKeyboardKey.keyL, control: true): () =>
              context.read<AuthCubit>().logout(),
          const SingleActivator(LogicalKeyboardKey.escape): _handleEscape,
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: AppColors.bg,
            body: Row(
              children: [
                _buildSidebar(),
                Expanded(
                  child: Column(
                    children: [
                      _buildTopBar(titles[_selectedIndex]),
                      Expanded(
                        child: IndexedStack(
                          index: _selectedIndex,
                          children: [
                            DesktopInventoryView(
                              key: _inventoryKey,
                              searchFocusNode: _inventorySearchFocus,
                            ),
                            DesktopTransactionsView(
                              key: _txKey,
                              currentUser: widget.user,
                              searchFocusNode: _txSearchFocus,
                            ),
                            DesktopCatalogView(
                              key: _catalogKey,
                              currentUser: widget.user,
                              searchFocusNode: _catalogSearchFocus,
                            ),
                          ],
                        ),
                      ),
                      _buildStatusBar(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 224,
      decoration: const BoxDecoration(
        color: AppColors.sidebar,
        border: Border(right: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.5),
                    ),
                  ),
                  child: const Icon(
                    Icons.warehouse_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TRIPLE AAA',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                        ),
                      ),
                      Text(
                        'WAREHOUSE v1.1',
                        style: TextStyle(
                          fontSize: 10,
                          fontFamily: 'monospace',
                          color: Colors.white38,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          const SizedBox(height: 12),
          _navItem(0, Icons.inventory_2_outlined, 'Inventario', 'Ctrl+1'),
          _navItem(1, Icons.swap_vert_rounded, 'Movimientos', 'Ctrl+2'),
          _navItem(2, Icons.settings_outlined, 'Catálogo Maestro', 'Ctrl+3'),
          if (widget.user.isAdmin) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 20, 18, 8),
              child: Text(
                'ADMINISTRACIÓN',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: Colors.white38,
                ),
              ),
            ),
            _actionItem(
              Icons.manage_accounts_outlined,
              'Usuarios y PIN',
              AppColors.catalog,
              () => showUsersManagementDialog(context),
            ),
            _actionItem(
              Icons.cleaning_services_rounded,
              'Respaldo (>90d)',
              AppColors.danger,
              () => showPurgeBackupDialog(context, widget.user),
            ),
          ],
          const Spacer(),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: (widget.user.isAdmin
                              ? AppColors.catalog
                              : AppColors.primary)
                          .withValues(alpha: 0.18),
                      child: Text(
                        widget.user.name.isNotEmpty
                            ? widget.user.name[0].toUpperCase()
                            : '?',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: widget.user.isAdmin
                              ? AppColors.catalog
                              : AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          RoleBadge(role: widget.user.role),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => context.read<AuthCubit>().logout(),
                  icon: const Icon(Icons.logout_rounded, size: 15),
                  label: const Text(
                    'CAMBIAR USUARIO',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _navItem(int index, IconData icon, String label, String shortcut) {
    final selected = _selectedIndex == index;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Material(
        color: selected
            ? AppColors.primary.withValues(alpha: 0.16)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _goTo(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: selected ? AppColors.primary : Colors.white54,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          selected ? FontWeight.w800 : FontWeight.w500,
                      color: selected ? Colors.white : Colors.white70,
                    ),
                  ),
                ),
                Text(
                  shortcut,
                  style: const TextStyle(
                    fontSize: 9,
                    fontFamily: 'monospace',
                    color: Colors.white24,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionItem(
    IconData icon,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              Icon(icon, size: 18, color: color.withValues(alpha: 0.85)),
              const SizedBox(width: 10),
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(String title) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: AppColors.sidebar,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
            ),
          ),
          const Spacer(),
          BlocBuilder<InventoryCubit, InventoryState>(
            builder: (context, state) {
              final syncing = state is InventoryLoaded && state.isSyncing;
              final lastSync = state is InventoryLoaded
                  ? DateFormat('HH:mm:ss').format(state.lastSyncedAt)
                  : '--:--:--';

              return Row(
                children: [
                  Text(
                    'SYNC: $lastSync',
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: Colors.white54,
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: syncing
                        ? null
                        : () => context.read<InventoryCubit>().loadInventory(),
                    icon: syncing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync_rounded, size: 16),
                    label: const Text(
                      'SINCRONIZAR (F5)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBar() {
    return BlocBuilder<InventoryCubit, InventoryState>(
      builder: (context, state) {
        final hasError = state is InventoryError ||
            (state is InventoryLoaded && state.isActionError);
        final color = hasError ? AppColors.danger : AppColors.primary;

        return Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.sidebar,
            border: const Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    hasError
                        ? Icons.cloud_off_rounded
                        : Icons.cloud_done_rounded,
                    size: 13,
                    color: color,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    hasError
                        ? 'ATENCIÓN EN ÚLTIMA OPERACIÓN REMOTA'
                        : 'TURSO CLOUD CONECTADO  •  BÓVEDA HISTÓRICA LOCAL ACTIVA',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: color,
                    ),
                  ),
                ],
              ),
              const Text(
                'Ctrl+F Buscar • Ctrl+N Nuevo • Ctrl+1/2/3 Secciones • F5 Sincronizar • Ctrl+L Salir • Esc Limpiar',
                style: TextStyle(
                  fontSize: 9,
                  fontFamily: 'monospace',
                  color: Colors.white38,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}