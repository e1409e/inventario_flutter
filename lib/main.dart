import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'core/utils/demo_license_guard.dart';
import 'injection_container.dart' as di;
import 'presentation/desktop/desktop_shell.dart';
import 'presentation/mobile/mobile_shell.dart';
import 'presentation/shared/app_theme.dart';
import 'presentation/shared/demo_lock_screen.dart';
import 'presentation/shared/user_selector_screen.dart';
import 'presentation/state/auth_cubit.dart';
import 'presentation/state/auth_state.dart';
import 'presentation/state/inventory_cubit.dart';
import 'presentation/state/transactions_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await di.init();
  runApp(const InventarioApp());
}

class InventarioApp extends StatelessWidget {
  const InventarioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => di.sl<AuthCubit>()..loadUsers()),
        BlocProvider(create: (_) => di.sl<InventoryCubit>()),
        BlocProvider(create: (_) => di.sl<TransactionsCubit>()),
      ],
      child: MaterialApp(
        title: 'Inventario | Demo Local',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const _DemoLicenseGate(),
      ),
    );
  }
}

class _DemoLicenseGate extends StatefulWidget {
  const _DemoLicenseGate();

  @override
  State<_DemoLicenseGate> createState() => _DemoLicenseGateState();
}

class _DemoLicenseGateState extends State<_DemoLicenseGate>
    with WidgetsBindingObserver {
  final DemoLicenseGuard _guard = DemoLicenseGuard();
  DemoLicenseResult? _result;
  Timer? _checkTimer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkLicense();
  }

  @override
  void dispose() {
    _checkTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkLicense();
    }
  }

  Future<void> _checkLicense() async {
    if (_checking) return;
    _checking = true;
    final res = await _guard.checkStatus();
    _checking = false;
    if (!mounted) return;

    setState(() => _result = res);

    if (res.status == DemoAccessStatus.active) {
      _checkTimer ??= Timer.periodic(
        const Duration(minutes: 1),
        (_) => _checkLicense(),
      );
    } else {
      _checkTimer?.cancel();
      _checkTimer = null;
    }
  }

  void _onUnlocked() {
    _checkTimer?.cancel();
    _checkTimer = null;
    setState(() {
      _result = const DemoLicenseResult(status: DemoAccessStatus.unlocked);
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!result.isAllowed) {
      return DemoLockScreen(
        status: result.status,
        guard: _guard,
        onUnlocked: _onUnlocked,
        onRetry: _checkLicense,
      );
    }

    return const _AuthGate();
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, state) {
        if (state is AuthLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (state is AuthAuthenticated) {
          final isMobile = Platform.isAndroid || Platform.isIOS;
          return isMobile
              ? MobileShell(user: state.activeUser)
              : DesktopShell(user: state.activeUser);
        }

        return const UserSelectorScreen();
      },
    );
  }
}