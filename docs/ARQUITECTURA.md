# Arquitectura del Sistema (`v2.0.0`)

## 1. Principios rectores

1. **Clean Architecture en tres capas (`core`, `data`, `presentation`)** con inyección de dependencias mediante `get_it` en `lib/injection_container.dart`.
2. **Turso como única fuente de verdad:** El inventario en Flutter alimenta la misma base libSQL que lee la aplicación web de cajeras en Vercel. Por eso **no existe lectura offline desde SQLite ni cola *Outbox* local**; cualquier lectura de contingencia local rompería la consistencia con lo que ven las cajeras.
3. **Drift exclusivamente para archivo histórico:** La base SQLite local solo almacena los movimientos archivados al ejecutar la depuración de registros mayores a 90 días.
4. **Lógica compartida, vistas separadas:** Todo el estado (`presentation/state/`) y los widgets atómicos (`presentation/shared/`) son comunes, pero escritorio y móvil viven en carpetas aisladas (`presentation/desktop/` y `presentation/mobile/`).

---

## 2. Responsabilidad por carpeta

### `lib/core/`
No depende de Flutter UI ni de paquetes de red/base de datos concretos.
- **`entities/`**
  - `app_user.dart`: `AppUser` y `UserRole` (`admin`, `operador`). Centraliza los getters de permisos (`canManageCatalog`, `canPurgeDatabase`, `canManageUsers`, `canDoInventoryAdjustment`).
  - `product.dart`: entidad `Product` (incluye `unit`, `sku`, `minStock`, `isActive`).
  - `stock_status.dart`: entidad `StockStatus` (existencia actual y marca de actualización).
  - `inventory_transaction.dart`: `InventoryTransaction`, `TransactionType` (`inbound`, `outbound`), `category`, `userId`.
  - `transaction_item.dart`: línea de producto y cantidad por transacción.
  - `paginated_transactions.dart`: `PaginatedTransactions` y `DailyProductMovement`.
- **`errors/`**
  - `inventory_exceptions.dart`: excepciones de dominio tipadas (por ejemplo `InsufficientStockException` al intentar descontar más saldo del existente en Turso).
- **`repositories/`**
  - `inventory_repository.dart`: contrato abstracto `InventoryRepository` para catálogo, stock, movimientos, paginación, resúmenes diarios y archivo histórico.
  - Contrato vacío/desacoplado `InventoryAuditHook` previsto para conectar el módulo de auditoría en `v2.3.0` sin modificar la firma de los repositorios ni las tablas.
- **`utils/`**
  - Exportación de reportes diarios (PDF y CSV con BOM UTF-8) y generación del respaldo en archivos locales.

### `lib/data/`
- **`datasources/`**
  - `remote_datasource.dart`: interfaz `RemoteDataSource` e implementación `TursoDataSource` sobre `libsql_dart`. Contiene el hashing de PIN (`hashPin`), transacciones atómicas, validación de saldo en servidor y paginación.
  - `local_database.dart` (+ `local_database.g.dart` generado): base Drift `LocalDatabase` que conserva únicamente `TransactionsTable` (incluyendo `category` y `userId`) y el constructor `LocalDatabase.forTesting(NativeDatabase.memory())` para pruebas. Se eliminaron las tablas heredadas `ProductsTable` y `StockTable`.
- **`models/`**
  - Serializadores de productos, stock y `TransactionModel.fromJson()` (centraliza el mapeo JSON que antes estaba duplicado en varios métodos).
- **`repositories/`**
  - `inventory_repository_impl.dart`: implementa `InventoryRepository` combinando `RemoteDataSource` para operación en vivo y `LocalDatabase` únicamente para el archivo > 90 días.

### `lib/presentation/`
- **`state/`** (100 % compartido):
  - `auth_cubit.dart` / `auth_state.dart`: carga usuarios activos, valida PIN, emite `AuthLoading` y `AuthAuthenticated`, gestiona el cierre de sesión.
  - `inventory_cubit.dart` / `inventory_state.dart`: administra catálogo y existencias activas.
    - **Estado blindado ante errores:** Cuando falla una acción operativa (`registerMovement`, `addProduct`, `updateProduct`), no destruye `InventoryLoaded` emitiendo `InventoryError`; emite un mensaje transitorio mediante `actionMessage` e `isActionError` para mantener catálogo y stock en pantalla.
    - **Reconciliación tras cada movimiento:** `registerTransaction` devuelve el mapa real de stock actualizado por Turso para los productos afectados y actualiza esos saldos en memoria.
    - **Nota sobre `cacheTtl`:** El `InventoryCubit` implementado en los Bloques 1–2 incluye un parámetro `cacheTtl` de 4 minutos para evitar lecturas repetidas al alternar pestañas o volver a la ventana. Dado que se decidió descartar capas de caché adicionales para este sistema, revisa si deseas mantener este TTL breve en RAM (solo evita recargar al instante en la misma sesión) o quitar la comprobación `loadInventoryIfStale()` para consultar Turso cada vez.
  - `transactions_cubit.dart`: desacoplado de `InventoryCubit`; controla paginación (`pageSize = 15`), búsqueda con *debounce*, filtros por tipo/categoría y resúmenes diarios.
- **`shared/`**:
  - `app_theme.dart` (`AppColors`, `buildAppTheme`).
  - `status_badges.dart` (`StockStatusBadge`, `RoleBadge`, `FlowBadge`, `CategoryTag`).
  - `user_selector_screen.dart` (`UserSelectorScreen`).
  - Diálogos y utilidades compartidas de gestión de usuarios, reportes diarios y respaldo/purga > 90 días.
- **`desktop/`**:
  - `desktop_shell.dart` (`DesktopShell`), `desktop_inventory_view.dart` y vistas exclusivas de escritorio (split-view de movimientos, master-detail de catálogo).
- **`mobile/`**:
  - `mobile_shell.dart` (`MobileShell`), `mobile_inventory_view.dart`, `mobile_movement_sheet.dart` (`showMobileMovementSheet`, asistente en 3 pasos), `mobile_transactions_view.dart` (paginación en `Scaffold.bottomNavigationBar`), `mobile_catalog_view.dart`, `mobile_users_sheet.dart`.

---

## 3. Flujo de arranque (`lib/main.dart`)

1. `WidgetsFlutterBinding.ensureInitialized()`.
2. Carga de variables `.env` mediante `flutter_dotenv`.
3. `di.init()` registra datasources, repositorio y Cubits en `get_it`.
4. `MultiBlocProvider` provee `AuthCubit` (ejecutando `loadUsers()`), `InventoryCubit` y `TransactionsCubit`.
5. `_AuthGate` decide la pantalla raíz:
   - `AuthLoading` → indicador de carga.
   - `AuthAuthenticated` → `Platform.isAndroid || Platform.isIOS` carga `MobileShell`; Windows/Linux carga `DesktopShell`.
   - Sin sesión → `UserSelectorScreen`.

---

## 4. Preparación arquitectónica para futuras versiones

- **`v2.1.0` (Mercancía reservada):** Añadir entidad/tabla de reservas sin alterar el cálculo actual hasta habilitar `stock_reservations`.
- **`v2.2.2` (Kardex):** Exponer consultas cronológicas por `product_id` apoyadas en `transactions` y `transaction_items`.
- **`v2.3.0` (Auditoría):** Conectar una implementación concreta de `InventoryAuditHook` y una tabla/visor de bitácora; `user_id` ya se persiste e indexa en `transactions` desde `v2.0.0`.