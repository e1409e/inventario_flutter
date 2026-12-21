# Triple AAA | Warehouse & Inventory System (`inventario_pro`)

![Version](https://img.shields.io/badge/version-2.0.0-0ea5e9)
![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white)
![Turso](https://img.shields.io/badge/Turso-libSQL%20Cloud-4FF8D2?logo=turso&logoColor=black)
![Drift](https://img.shields.io/badge/Drift-SQLite%20Archive-blue?logo=sqlite&logoColor=white)
![Architecture](https://img.shields.io/badge/Architecture-Clean%20%2B%20BLoC-purple)

Sistema multiplataforma de gestión de almacén, control de existencias en tiempo real y reportería operativa para **Inversiones Las 3 AAA C.A. (Triple AAA Food Distribution)** (Depósito 1).

En la **v2.0.0**, la aplicación opera bajo **Turso (libSQL)** como única fuente de verdad (consumida también por la aplicación web de cajeras desplegada en Vercel), reserva **Drift (SQLite)** exclusivamente como bóveda local de archivo histórico (> 90 días), incorpora acceso por **usuario y PIN con roles** y separa por completo la interfaz de escritorio (Windows/Linux) de la interfaz táctil (Android).

---

## Documentación técnica

| Documento | Qué encontrarás |
| --- | --- |
| [docs/ARQUITECTURA.md](docs/ARQUITECTURA.md) | Capas de Clean Architecture, flujo de Cubits, separación Desktop/Mobile, manejo de errores y contrato base de auditoría |
| [docs/BASE_DE_DATOS.md](docs/BASE_DE_DATOS.md) | Esquema de Turso, los 6 índices B-Tree, Drift local, migraciones seguras en `libsql_dart`, zona horaria y purga > 90 días |
| [docs/OPERACION_Y_ROLES.md](docs/OPERACION_Y_ROLES.md) | Permisos `admin` vs `operador`, categorías operativas, atajos de escritorio, flujo móvil en 3 pasos, reportes y respaldos |
| [docs/DESARROLLO_Y_RELEASES.md](docs/DESARROLLO_Y_RELEASES.md) | Requisitos, variables `.env`, pruebas, deuda técnica conocida y publicación multiplataforma en GitHub Actions |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Alcance de `v2.0.0`, versiones planificadas (`v2.1.0`, `v2.2.2`, `v2.3.0`) y decisiones descartadas/pospuestas |

---

## Características principales (v2.0.0)

- **Fuente única de verdad en Turso:** Lecturas y escrituras directas sobre libSQL para evitar desincronización con la vista web de cajeras en Vercel.
- **Acceso por usuario y PIN con roles:** Selección rápida de usuario + PIN numérico (4–6 dígitos, hash SHA-256) con permisos diferenciados entre `admin` y `operador`.
- **UI dedicada por plataforma:**
  - **Escritorio (Windows / Linux):** `NavigationRail`, tablas anchas (`DataTable`), vista dividida en movimientos, *master-detail* en catálogo y atajos de teclado (`Ctrl+F`, `Ctrl+N`, `F5`/`Ctrl+R`, `Enter`, `Esc`).
  - **Móvil (Android):** `NavigationBar` inferior, flujo de registro en **3 pasos** (*Datos → Productos → Resumen*) sin saltos de layout y paginación anclada en `bottomNavigationBar`.
- **Registro atómico de movimientos y control de sobregiro:** Transacciones ACID en Turso con validación de saldo disponible directamente en servidor y reconciliación del stock real tras cada `COMMIT`.
- **Categorización y fecha contable retroactiva:**
  - *Salidas (`outbound`):* `Facturas`, `Tienda`, `Deposito 2`, `Averia`, `Ajuste de inventario`, `Prestamo`, `Sin Definir`.
  - *Entradas (`inbound`):* `Entrega`, `Devolucion`, `Traslado`, `Prestadas`, `Sin Definir`.
- **Historial paginado en servidor:** `TransactionsCubit` gestiona bloques de 15 registros (`LIMIT / OFFSET` + `SELECT COUNT(*)`) con búsqueda y filtros por tipo/categoría.
- **Reportes diarios:** Cierres consolidados por fecha, flujo y categoría con exportación a **PDF** y **CSV (UTF-8 BOM para Excel)**.
- **Bóveda histórica (> 90 días):** Respaldo en 4 capas (SQLite local via Drift conservando `category` y `user_id`, JSON estructurado, CSV y PDF) antes de depurar la nube sin alterar el stock actual.
- **Base preparada para auditoría:** Columna `user_id` indexada en `transactions` y contrato `InventoryAuditHook` desacoplado (el módulo visual llegará en `v2.3.0`).

---

## Estructura del proyecto

```text
lib/
├── core/
│   ├── entities/          # AppUser/UserRole, Product, StockStatus, InventoryTransaction, TransactionItem, PaginatedTransactions
│   ├── errors/            # Excepciones de dominio (InsufficientStockException, etc.)
│   ├── repositories/      # Contratos abstractos (InventoryRepository) y hooks (InventoryAuditHook)
│   └── utils/             # Generadores de reportes PDF/CSV y exportador de respaldos
├── data/
│   ├── datasources/       # RemoteDataSource/TursoDataSource (libSQL) y LocalDatabase (Drift)
│   ├── models/            # ProductModel, StockModel, TransactionModel.fromJson()
│   └── repositories/      # InventoryRepositoryImpl
├── presentation/
│   ├── state/             # Cubits compartidos: AuthCubit, InventoryCubit, TransactionsCubit
│   ├── shared/            # Tema, badges, selector de usuario/PIN, reportes diarios y purga > 90d
│   ├── desktop/           # Vistas exclusivas para Windows y Linux (DesktopShell)
│   └── mobile/            # Vistas exclusivas para Android (MobileShell)
├── injection_container.dart # Registro de dependencias con get_it
└── main.dart              # Arranque, carga de .env, MultiBlocProvider y _AuthGate
```

---

## Arranque rápido en desarrollo

### 1. Prerrequisitos

- Flutter SDK (en CI se compila con canal `stable` compatible con Gradle 9.5 / AGP 9.3.1 / Kotlin 2.4.20) y Dart 3.x.
- Instancia de **Turso (libSQL)** con el esquema descrito en [docs/BASE_DE_DATOS.md](docs/BASE_DE_DATOS.md).
- En Linux: `clang`, `cmake`, `ninja-build`, `pkg-config`, `gtk3-devel` (Fedora) o `libgtk-3-dev liblzma-dev libstdc++-12-dev libfuse2` (Ubuntu/Debian).
- Para Android: Java 17 y toolchain compatible con Gradle 9.5.

### 2. Variables de entorno

Copia `.env.example` como `.env` (apuntando a una **rama de pruebas** en Turso, nunca commits con credenciales reales):

```env
TURSO_URL=libsql://tu-base-de-datos.turso.io
TURSO_TOKEN=tu_token_jwt_de_turso
```

### 3. Comandos base

```bash
flutter pub get
dart run build_runner build    # Si modificas tablas de Drift
flutter analyze
flutter test
flutter run -d linux           # o -d windows / dispositivo Android
```

---

## Releases multiplataforma

Los instaladores se generan en paralelo mediante `.github/workflows/release.yml` al publicar un tag `v*` (o mediante ejecución manual en GitHub Actions):

- **Android:** `Inventario-AAA-Android.apk`
- **Windows (x64):** `Inventario-AAA-Windows-x64.zip`
- **Linux Portable:** `Inventario-AAA-Linux-x86_64.AppImage`
- **Linux Instalador (menú de aplicaciones):** `Inventario-AAA-Linux-Installer.tar.gz`

El procedimiento completo y el checklist previo a cada release están en [docs/DESARROLLO_Y_RELEASES.md](docs/DESARROLLO_Y_RELEASES.md).