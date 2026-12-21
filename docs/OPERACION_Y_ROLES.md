# Guía Operativa, Roles y Flujos

## 1. Roles y permisos

El acceso requiere seleccionar un usuario activo e ingresar su **PIN numérico (4 a 6 dígitos)**. No hay confirmación puntual de PIN por cada acción en `v2.0.0`; los permisos dependen del rol de la sesión activa (`AppUser`).

| Acción | `admin` | `operador` |
| --- | :---: | :---: |
| Consultar inventario y buscar/filtrar | Sí | Sí |
| Registrar Entradas y Salidas normales | Sí | Sí |
| Registrar `Ajuste de inventario` | Sí | No (`canDoInventoryAdjustment`) |
| Crear, editar o desactivar productos | Sí | No (`canManageCatalog`) |
| Generar reportes diarios (PDF / CSV) | Sí | Sí |
| Gestionar usuarios y cambiar PIN | Sí | No (`canManageUsers`) |
| Ejecutar respaldo y purga > 90 días | Sí | No (`canPurgeDatabase`) |

### Primer inicio y cambio de PIN
- Cuando la tabla `users` arranca recién inicializada, el único usuario disponible es **`Administrador`** (rol `admin`) con PIN por defecto **`1234`**.
- Cambia este PIN de inmediato desde **Usuarios y PIN** en la barra lateral (escritorio) o en el menú contextual superior (Android).
- *Nota de seguridad:* En `v2.0.0`, los PIN se almacenan como hash SHA-256 con un *salt* fijo compartido (`tripleaaa_warehouse_v1:$pin`). Es suficiente para 1–2 responsables de confianza, pero deberá fortalecerse con *salt* único por usuario (o API intermedia) si escala el número de operadores.

---

## 2. Categorías de movimientos y fecha contable

- **Salidas (`outbound`):** `Facturas`, `Tienda`, `Deposito 2`, `Averia`, `Ajuste de inventario`, `Prestamo`, `Sin Definir`.
- **Entradas (`inbound`):** `Entrega`, `Devolucion`, `Traslado`, `Prestadas`, `Sin Definir`.
- **Fecha contable retroactiva:** Permite asentar notas o facturas diferidas en la fecha operativa real.
- **Unidades y productos inactivos:** El catálogo soporta `minStock` e `isActive` (productos desactivados quedan ocultos al registrar nuevos movimientos).

---

## 3. Uso en escritorio (Windows / Linux)

- **Navegación lateral (`NavigationRail`):** Acceso directo a inventario, movimientos, catálogo y utilidades según rol.
- **Tabla de inventario (`DataTable`):** Ordenable y adaptada a pantalla ancha, con filtros en línea y exportación PDF.
- **Movimientos (vista dividida):** Registro a la izquierda e historial paginado en tiempo real a la derecha.
- **Atajos de teclado previstos:**
  - `Ctrl + F`: enfocar buscador.
  - `Ctrl + N`: nuevo movimiento o producto.
  - `F5` / `Ctrl + R`: sincronizar manualmente con Turso.
  - `Enter`: confirmar paso/cantidad.
  - `Esc`: cerrar panel o modal lateral.

---

## 4. Uso en móvil (Android)

- **Navegación inferior (`NavigationBar`)** con menú contextual de utilidades en la barra superior (`AppBar`) según el rol activo.
- **Registro de movimiento en 3 pasos (`showMobileMovementSheet`):**
  1. **Datos:** Entrada / Salida, categoría (bloqueando `Ajuste de inventario` para `operador`), fecha y nota opcional.
  2. **Productos:** Lista fija de productos activos. Al agregar un producto no aparece ninguna tarjeta nueva arriba que desplace el scroll: la misma fila se resalta con sus controles `– [cant] +` (tocando el número se abre diálogo decimal) y filtro opcional `SOLO AGREGADOS`.
  3. **Resumen:** Proyección de saldo en tiempo real, validación de stock disponible, botón `EDITAR` y confirmación final.
- **Historial paginado (`MobileTransactionsView`):** Bloques de 15 movimientos con la barra de paginación anclada en `Scaffold.bottomNavigationBar` (primera, anterior, página actual en *BottomSheet*, siguiente, última), evitando que el botón flotante `MOVIMIENTO` tape los controles.

---

## 5. Reportería diaria y depuración histórica (> 90 días)

### Cierres diarios
Filtra por **fecha**, **flujo** (`inbound` / `outbound`) y **categoría** para exportar:
- **PDF:** formato listo para imprimir o archivar.
- **CSV (UTF-8 BOM):** compatible con Excel sin romper tildes ni caracteres especiales.

### Protocolo de respaldo y purga (> 90 días)
Solo disponible para rol `admin`. Antes de borrar registros antiguos de Turso (sin afectar el stock actual), guarda respaldo en **4 capas**:
1. Base de datos SQLite local (Drift), preservando `category` y `user_id`.
2. Archivo JSON estructurado.
3. Archivo Excel (CSV).
4. Reporte PDF.

> **Recomendación:** Guarda periódicamente una copia externa (USB/nube) de la carpeta de respaldos fuera del equipo principal.