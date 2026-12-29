import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'local_database.g.dart';

/// Bóveda histórica local para transacciones purgadas de Turso (> 90 días).
class TransactionsTable extends Table {
  TextColumn get id => text()();
  DateTimeColumn get timestamp => dateTime()();
  TextColumn get type => text()();
  TextColumn get category =>
      text().withDefault(const Constant('Sin Definir'))();
  TextColumn get description => text().nullable()();
  TextColumn get userId => text().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

class TransactionItemsTable extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get transactionId => text().references(TransactionsTable, #id)();
  TextColumn get productId => text()();
  TextColumn get productName => text()();
  RealColumn get quantity => real()();
}

@DriftDatabase(tables: [TransactionsTable, TransactionItemsTable])
class LocalDatabase extends _$LocalDatabase {
  LocalDatabase() : super(_openConnection());

  /// Constructor útil para pruebas unitarias en memoria.
  LocalDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.addColumn(transactionsTable, transactionsTable.category);
            await m.addColumn(transactionsTable, transactionsTable.userId);
            await customStatement('DROP TABLE IF EXISTS stock_table');
            await customStatement('DROP TABLE IF EXISTS products_table');
          }
        },
      );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'inventario_db.sqlite'));
    return NativeDatabase(file);
  });
}