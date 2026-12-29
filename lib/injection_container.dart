import 'package:get_it/get_it.dart';
import 'core/audit/inventory_audit_hook.dart';
import 'core/repositories/auth_repository.dart';
import 'core/repositories/inventory_repository.dart';
import 'data/datasources/local_database.dart';
import 'data/datasources/local_demo_datasource.dart';
import 'data/datasources/remote_datasource.dart';
import 'data/repositories/auth_repository_impl.dart';
import 'data/repositories/inventory_repository_impl.dart';
import 'presentation/state/auth_cubit.dart';
import 'presentation/state/inventory_cubit.dart';
import 'presentation/state/transactions_cubit.dart';

final sl = GetIt.instance;

Future<void> init() async {
  // Base de datos SQLite 100 % local (sin red ni credenciales)
  final localDemoDs = LocalDemoDataSource();
  await localDemoDs.initializeSchema();

  sl.registerLazySingleton(() => LocalDatabase());
  sl.registerLazySingleton<RemoteDataSource>(() => localDemoDs);

  // Hook de auditoría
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