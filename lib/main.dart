import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'injection_container.dart' as di;
import 'presentation/desktop/desktop_shell.dart';
import 'presentation/mobile/mobile_shell.dart';
import 'presentation/shared/app_theme.dart';
import 'presentation/shared/user_selector_screen.dart';
import 'presentation/state/auth_cubit.dart';
import 'presentation/state/auth_state.dart';
import 'presentation/state/inventory_cubit.dart';
import 'presentation/state/transactions_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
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
        title: 'Triple AAA | Warehouse',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const _AuthGate(),
      ),
    );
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