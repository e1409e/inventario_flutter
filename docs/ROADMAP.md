# Roadmap del Proyecto

## `v2.0.0` — Arquitectura renovada y UI separada *(Versión actual)*
- Turso como fuente única de verdad (alineado con la web de cajeras en Vercel) y Drift dedicado únicamente a respaldos > 90 días.
- Autenticación rápida por usuario + PIN (4–6 dígitos) con roles `admin` y `operador`.
- Separación total de interfaz: `lib/presentation/desktop/` (Windows/Linux) y `lib/presentation/mobile/` (Android), compartiendo `state/` y `shared/`.
- `InventoryCubit` resistente a errores (no destruye el estado en memoria) y `TransactionsCubit` desacoplado con paginación en servidor.
- Flujo móvil de movimientos en 3 pasos y paginación fija en barra inferior.
- Bases listas para auditoría (`user_id` + índice en `transactions` y contrato `InventoryAuditHook`).
- Documentación estructurada en `README.md` y `docs/`.

---

## `v2.1.0` — Mercancía reservada / apartada *(Próxima)*
Objetivo: resolver el bloqueo de mercancía apartada sin borrar stock real antes de facturar.
- Separar visual y lógicamente tres valores: **Stock Físico**, **Stock Apartado** y **Stock Disponible** (`Físico - Apartado`).
- Nueva tabla `stock_reservations` en Turso.
- Acciones por apartado activo:
  - **Despachar completo** (registra salida en `Facturas`).
  - **Despacho parcial** (descuenta lo facturado y libera la diferencia).
  - **Liberar apartado** (devuelve la reserva a disponible).
- Verificar impacto en las consultas de la app web en Vercel antes de migrar producción.

---

## `v2.2.2` — Kardex por producto
Objetivo: trazabilidad cronológica por producto para resolver diferencias de inventario físico rápidamente.
- Vista por producto con movimientos ordenados: `Fecha • Operador • Motivo/Categoría • Saldo Anterior → Variación → Saldo Nuevo`.
- Apoyarse en índices existentes en `transactions` y `transaction_items` (evaluar índice por `product_id` en `transaction_items` si crece el volumen).

---

## `v2.3.0` — Módulo de auditoría y bitácora
Objetivo: visibilidad completa sobre quién ejecutó cada movimiento, cambio de catálogo o depuración.
- Implementar el contrato `InventoryAuditHook` ya preparado en `v2.0.0`.
- Aprovechar la columna `user_id` y el índice `idx_tx_user_id` de `transactions`.
- Añadir visor de bitácora para rol `admin` sin modificar la estructura actual de transacciones.

---

## Descartado / Pospuesto

| Elemento | Estado | Motivo |
| --- | --- | --- |
| **Confirmación puntual de PIN por acción** | Descartado por ahora | El control por sesión y rol al ingresar cubre la operación actual. |
| **Caché adicional / caché offline en disco** | Descartado por ahora | No aporta valor frente al modelo actual con Turso como fuente única de verdad. |
| **Replicación hacia Depósito 2** | Pospuesto hasta nuevo aviso | Se retomará una vez estabilizada la operación en Depósito 1. |