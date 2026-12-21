import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/entities/app_user.dart';
import '../shared/app_theme.dart';
import '../shared/daily_report_dialog.dart';
import '../shared/format_helpers.dart';
import '../shared/purge_backup_dialog.dart';
import '../shared/status_badges.dart';
import '../state/auth_cubit.dart';
import '../state/auth_state.dart';
import '../state/inventory_cubit.dart';
import '../state/inventory_state.dart';
import '../state/transactions_cubit.dart';
import 'mobile_catalog_view.dart';
import 'mobile_inventory_view.dart';
import 'mobile_transactions_view.dart';
import 'mobile_users_sheet.dart';

class MobileShell extends StatefulWidget {
  final AppUser user;

  const MobileShell({super.key, required this.user});

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _txLoadedOnce = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    context.read<InventoryCubit>().loadInventoryIfStale();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<InventoryCubit>().loadInventoryIfStale();
    }
  }

  void _onTabSelected(int index) {
    setState(() => _selectedIndex = index);
    if (index == 1 && !_txLoadedOnce) {
      _txLoadedOnce = true;
      context.read<TransactionsCubit>().loadPage(page: 1);
    }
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

  @override
  Widget build(BuildContext context) {
    const titles = ['Inventario', 'Movimientos', 'Catálogo'];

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
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          title: Text(titles[_selectedIndex].toUpperCase()),
          actions: [
            BlocBuilder<InventoryCubit, InventoryState>(
              builder: (context, state) {
                final syncing = state is InventoryLoaded && state.isSyncing;
                final lastSync = state is InventoryLoaded
                    ? DateFormat('HH:mm').format(state.lastSyncedAt)
                    : '--:--';

                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      lastSync,
                      style: const TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: Colors.white54,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Sincronizar con Turso',
                      icon: syncing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.sync_rounded, size: 20),
                      onPressed: syncing
                          ? null
                          : () =>
                              context.read<InventoryCubit>().loadInventory(),
                    ),
                  ],
                );
              },
            ),
            PopupMenuButton<String>(
              color: AppColors.card,
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (value) {
                switch (value) {
                  case 'reports':
                    _openReportsSheet();
                  case 'users':
                    showMobileUsersSheet(context);
                  case 'purge':
                    showPurgeBackupDialog(context, widget.user);
                  case 'logout':
                    context.read<AuthCubit>().logout();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem<String>(
                  enabled: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.user.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      RoleBadge(role: widget.user.role),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: 'reports',
                  child: Row(
                    children: [
                      Icon(
                        Icons.assessment_outlined,
                        size: 18,
                        color: AppColors.warning,
                      ),
                      SizedBox(width: 10),
                      Text('Reportes diarios'),
                    ],
                  ),
                ),
                if (widget.user.isAdmin) ...[
                  const PopupMenuItem<String>(
                    value: 'users',
                    child: Row(
                      children: [
                        Icon(
                          Icons.manage_accounts_outlined,
                          size: 18,
                          color: AppColors.catalog,
                        ),
                        SizedBox(width: 10),
                        Text('Usuarios y PIN'),
                      ],
                    ),
                  ),
                  const PopupMenuItem<String>(
                    value: 'purge',
                    child: Row(
                      children: [
                        Icon(
                          Icons.cleaning_services_rounded,
                          size: 18,
                          color: AppColors.danger,
                        ),
                        SizedBox(width: 10),
                        Text('Respaldo (>90d)'),
                      ],
                    ),
                  ),
                ],
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: 'logout',
                  child: Row(
                    children: [
                      Icon(Icons.logout_rounded, size: 18),
                      SizedBox(width: 10),
                      Text('Cambiar usuario'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        body: IndexedStack(
          index: _selectedIndex,
          children: [
            const MobileInventoryView(),
            MobileTransactionsView(currentUser: widget.user),
            MobileCatalogView(currentUser: widget.user),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: AppColors.sidebar,
          indicatorColor: AppColors.primary.withValues(alpha: 0.2),
          selectedIndex: _selectedIndex,
          onDestinationSelected: _onTabSelected,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon:
                  Icon(Icons.inventory_2_rounded, color: AppColors.primary),
              label: 'Inventario',
            ),
            NavigationDestination(
              icon: Icon(Icons.swap_vert_rounded),
              selectedIcon:
                  Icon(Icons.swap_vert_rounded, color: AppColors.primary),
              label: 'Movimientos',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon:
                  Icon(Icons.settings_rounded, color: AppColors.primary),
              label: 'Catálogo',
            ),
          ],
        ),
      ),
    );
  }
}