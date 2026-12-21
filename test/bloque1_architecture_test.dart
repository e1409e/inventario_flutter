import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_pro/core/entities/app_user.dart';
import 'package:inventario_pro/core/entities/inventory_transaction.dart';
import 'package:inventario_pro/core/entities/product.dart';
import 'package:inventario_pro/core/entities/stock_status.dart';
import 'package:inventario_pro/core/entities/transaction_item.dart';
import 'package:inventario_pro/core/errors/inventory_exceptions.dart';
import 'package:inventario_pro/core/repositories/inventory_repository.dart';
import 'package:inventario_pro/data/datasources/local_database.dart';
import 'package:inventario_pro/data/datasources/remote_datasource.dart';
import 'package:inventario_pro/data/repositories/inventory_repository_impl.dart';
import 'package:inventario_pro/presentation/state/inventory_cubit.dart';
import 'package:inventario_pro/presentation/state/inventory_state.dart';
import 'package:mocktail/mocktail.dart';

class MockInventoryRepository extends Mock implements InventoryRepository {}

class MockRemoteDataSource extends Mock implements RemoteDataSource {}

class FakeProduct extends Fake implements Product {}

void main() {
  late MockInventoryRepository mockRepo;
  late InventoryCubit cubit;

  final adminUser = AppUser(
    id: 'u-admin',
    name: 'Admin',
    role: UserRole.admin,
    createdAt: DateTime(2026, 1, 1),
  );

  final operatorUser = AppUser(
    id: 'u-op',
    name: 'Operador',
    role: UserRole.operador,
    createdAt: DateTime(2026, 1, 1),
  );

  const sampleProduct = Product(
    id: 'p-1',
    name: 'Harina PAN',
    unit: 'bulto',
    sku: 'HAR-01',
    minStock: 5,
  );

setUpAll(() {
    registerFallbackValue(
      InventoryTransaction(
        id: 'fallback',
        timestamp: DateTime(2026, 1, 1),
        type: TransactionType.inbound,
        description: '',
        items: const [],
      ),
    );
    registerFallbackValue(FakeProduct());
  });

  setUp(() {
    mockRepo = MockInventoryRepository();
    when(() => mockRepo.getAllProducts())
        .thenAnswer((_) async => [sampleProduct]);
    when(() => mockRepo.getAllStockStatus()).thenAnswer(
      (_) async => [
        StockStatus(
          productId: 'p-1',
          currentQuantity: 10,
          lastUpdated: DateTime(2026, 1, 1),
        ),
      ],
    );
    cubit = InventoryCubit(
      repository: mockRepo,
      cacheTtl: const Duration(minutes: 4),
    );
  });

  tearDown(() => cubit.close());


  test('Caché RAM con TTL evita lecturas repetidas en Turso', () async {
    await cubit.loadInventoryIfStale();
    await cubit.loadInventoryIfStale();

    verify(() => mockRepo.getAllProducts()).called(1);
    verify(() => mockRepo.getAllStockStatus()).called(1);
  });

  test('InventoryCubit no borra el catálogo ante stock insuficiente en Turso',
      () async {
    await cubit.loadInventory();

    when(() => mockRepo.registerTransaction(any())).thenThrow(
      const InsufficientStockException(
        productName: 'Harina PAN',
        available: 4,
        requested: 8,
      ),
    );

    final ok = await cubit.registerMovement(
      type: TransactionType.outbound,
      items: {'p-1': 8},
      currentUser: adminUser,
      category: 'Facturas',
    );

    expect(ok, isFalse);
    expect(cubit.state, isA<InventoryLoaded>());
    final loaded = cubit.state as InventoryLoaded;
    expect(loaded.products.length, 1);
    expect(loaded.isActionError, isTrue);
    expect(loaded.actionMessage, contains('Stock insuficiente'));
  });

  test('Operador tiene bloqueado Ajuste de inventario y edición de catálogo',
      () async {
    await cubit.loadInventory();

    final adjustOk = await cubit.registerMovement(
      type: TransactionType.outbound,
      items: {'p-1': 1},
      currentUser: operatorUser,
      category: 'Ajuste de inventario',
    );
    expect(adjustOk, isFalse);

    final addProdOk = await cubit.addProduct(
      name: 'Arroz',
      unit: 'bulto',
      currentUser: operatorUser,
    );
    expect(addProdOk, isFalse);
    verifyNever(() => mockRepo.saveProduct(any(), userId: any(named: 'userId')));
  });

  test('Drift archiva category y userId intactos al purgar historial', () async {
    final inMemoryDb = LocalDatabase.forTesting(NativeDatabase.memory());
    final mockRemote = MockRemoteDataSource();
    final repo = InventoryRepositoryImpl(
      localDb: inMemoryDb,
      remoteDataSource: mockRemote,
    );

    final cutoff = DateTime(2026, 9, 1);
    final oldTx = InventoryTransaction(
      id: 'tx-old-1',
      timestamp: DateTime(2026, 7, 15),
      type: TransactionType.outbound,
      category: 'Deposito 2',
      description: 'Traslado mensual',
      userId: 'u-admin',
      items: const [
        TransactionItem(
          productId: 'p-1',
          productName: 'Harina PAN',
          quantity: 12,
        ),
      ],
    );

    when(() => mockRemote.deleteTransactionsOlderThan(any()))
        .thenAnswer((_) async => 1);

    final deleted = await repo.archiveLocallyAndDeleteFromCloud(
      [oldTx],
      cutoff,
      userId: 'u-admin',
    );

    expect(deleted, 1);
    final savedRows =
        await inMemoryDb.select(inMemoryDb.transactionsTable).get();
    expect(savedRows.length, 1);
    expect(savedRows.first.category, 'Deposito 2');
    expect(savedRows.first.userId, 'u-admin');

    await inMemoryDb.close();
  });
}