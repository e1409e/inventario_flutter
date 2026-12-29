import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get_it/get_it.dart';
import 'package:libsql_dart/libsql_dart.dart';
import 'core/audit/inventory_audit_hook.dart';
import 'core/repositories/auth_repository.dart';
import 'core/repositories/inventory_repository.dart';
import 'data/datasources/local_database.dart';
import 'data/datasources/remote_datasource.dart';
import 'data/repositories/auth_repository_impl.dart';
import 'data/repositories/inventory_repository_impl.dart';
import 'presentation/state/auth_cubit.dart';
import 'presentation/state/inventory_cubit.dart';
import 'presentation/state/transactions_cubit.dart';

final sl = GetIt.instance;

Future<void> init() async {
  final tursoUrl = dotenv.env['TURSO_URL'] ?? '';
  final tursoToken = dotenv.env['TURSO_TOKEN'] ?? '';

  if (tursoUrl.isEmpty || tursoToken.isEmpty) {
    throw Exception(
      'Configuración incompleta: Faltan las variables TURSO_URL o TURSO_TOKEN en el archivo .env',
    );
  }

  final tursoClient = LibsqlClient(tursoUrl, authToken: tursoToken);
  await tursoClient.connect();

  // Fuentes de datos
  sl.registerLazySingleton(() => LocalDatabase());
  sl.registerLazySingleton<RemoteDataSource>(
    () => TursoDataSource(tursoClient),
  );

  // Hook de auditoría (extensible en el futuro sin modificar repositorios)
  sl.registerLazySingleton<InventoryAuditHook>(() => const NoOpAuditHook());

  // Repositorios
  sl.registerLazySingleton<AuthRepository>(
    () => AuthRepositoryImpl(remoteDataSource: sl()),
  );
  sl.registerLazySingleton<InventoryRepository>(
    () => InventoryRepositoryImpl(
      localDb: sl(),
      remoteDataSource: sl(),
      auditHook: sl(),
    ),
  );

  // Cubits
  sl.registerFactory(() => AuthCubit(authRepository: sl()));
  sl.registerFactory(() => InventoryCubit(repository: sl()));
  sl.registerFactory(() => TransactionsCubit(repository: sl()));
}