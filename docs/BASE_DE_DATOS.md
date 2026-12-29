# Base de Datos y Esquema (Turso + Drift)

## 1. Rol de cada motor

| Motor | Paquete | Rol en `v2.0.0` |
| --- | --- | --- |
| **Turso (libSQL Cloud)** | `libsql_dart` | Única fuente de verdad en vivo. Compartida con la web de cajeras en Vercel. |
| **SQLite local (Drift)** | `drift` (`^2.33.0`) | Bóveda local exclusiva para archivar transacciones mayores a 90 días. No se lee para operación diaria. |

---

## 2. Tablas en Turso (libSQL)

### `users` (nueva en `v2.0.0`)
```sql
CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  pin_hash TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'operador',
  is_active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL
);
```
- Roles válidos: `'admin'` y `'operador'`.
- Si la tabla se crea vacía mediante el bootstrap inicial, el usuario semilla es `user-admin-default` (`Administrador`, rol `'admin'`, PIN inicial `1234` — **cambiar inmediatamente en producción**).

### `transactions` (columnas evolutivas de `v2.0.0`)
Además de las columnas base heredadas de `v1.x` (verificar con `PRAGMA table_info(transactions);`), `v2.0.0` requiere:
- `category TEXT DEFAULT 'Sin Definir'`
- `user_id TEXT`

### Otras tablas operativas existentes
`products`, `stock` y `transaction_items` (ver estructura exacta en tu instancia de Turso con `PRAGMA table_info(<tabla>);` antes de aplicar cambios manuales).

---

## 3. Índices B-Tree requeridos en Turso

Todos deben existir en la rama de pruebas y en la base de producción para evitar *Full Table Scans* y reducir consumo de `Rows Read`:

```sql
CREATE INDEX IF NOT EXISTS idx_tx_items_tx_id ON transaction_items(transaction_id);
CREATE INDEX IF NOT EXISTS idx_tx_timestamp ON transactions(timestamp DESC);
CREATE INDEX IF NOT EXISTS idx_tx_type_timestamp ON transactions(type, timestamp DESC);
CREATE INDEX IF NOT EXISTS idx_tx_category ON transactions(category);
CREATE INDEX IF NOT EXISTS idx_tx_user_id ON transactions(user_id);
CREATE INDEX IF NOT EXISTS idx_stock_prod_id ON stock(product_id);
```

---

## 4. Regla crítica de migraciones (`libsql_dart` y `ALTER TABLE`)

> **Advertencia:** No ejecutes sentencias `ALTER TABLE ... ADD COLUMN` a ciegas dentro de `try/catch` en Dart al arrancar la app.

En `libsql_dart` sobre Hrana, cuando SQLite devuelve `duplicate column name` en un `ALTER TABLE`, la capa nativa en Rust ejecuta `unwrap()` y **aborta todo el proceso** (`SIGABRT` en `src/api/connection.rs:48:14`) antes de que Dart pueda capturar la excepción.

**Procedimiento obligatorio al evolucionar el esquema en Turso:**
1. Ejecuta las sentencias DDL manualmente en el CLI o panel de Turso (primero en la rama de pruebas, luego en producción).
2. Verifica las columnas reales con:
   ```sql
   PRAGMA table_info(transactions);
   SELECT COUNT(*) FROM users;
   ```
3. Si en algún caso necesitas DDL defensivo desde código, consulta primero `PRAGMA table_info(<tabla>)` y ejecuta el `ALTER TABLE` solo si la columna no existe.
4. En producción, `initializeSchema()` no debe contener `ALTER TABLE` ciegos (o puede retirarse por completo una vez creado y verificado el esquema en Turso).

---

## 5. Integridad transaccional y zona horaria

- **Prevención de stock negativo en concurrencia:** `TursoDataSource.uploadTransaction()` valida el saldo disponible en el servidor dentro de la transacción SQL antes de descontar inventario. Si dos equipos intentan despachar más de lo disponible, el servidor rechaza la operación y el repositorio lanza `InsufficientStockException` sin dejar saldos negativos visibles para las cajeras.
- **Paginación en servidor:** `fetchTransactionsPaginated` ejecuta `SELECT COUNT(*)` y consulta páginas ordenadas por `timestamp DESC` con `LIMIT ? OFFSET ?` (tamaño por defecto: `15`).
- **Zona horaria (Venezuela `-04:00` vs UTC):** SQLite `datetime('now')` devuelve UTC sin offset; después de las 8:00 PM hora local, la fecha UTC ya avanza al día siguiente. Al realizar cambios en consultas o filtros de fecha, verifica siempre consistencia con la hora local (`-04:00`).

---

## 6. Bóveda local en Drift (archivo histórico > 90 días)

- `LocalDatabase` conserva **`TransactionsTable`** incluyendo `category` y `userId` para que ningún metadato se pierda al purgar Turso.
- Tras modificar tablas de Drift en `lib/data/datasources/local_database.dart`, regenera el código con:
  ```bash
  dart run build_runner build
  ```
  *(El flag `--delete-conflicting-outputs` fue retirado en versiones recientes de `build_runner`; la limpieza ya ocurre por defecto).*
- Para pruebas automatizadas se usa `LocalDatabase.forTesting(NativeDatabase.memory())`, sin tocar archivos en disco ni Turso.