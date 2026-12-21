import 'package:material_ui/material_ui.dart';
import '../../core/entities/app_user.dart';
import '../../core/entities/inventory_transaction.dart';
import 'app_theme.dart';

class StockStatusBadge extends StatelessWidget {
  final double stock;
  final double minStock;
  final bool isActive;

  const StockStatusBadge({
    super.key,
    required this.stock,
    required this.minStock,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    final (String label, Color color) = !isActive
        ? ('INACTIVO', Colors.white38)
        : stock <= 0
            ? ('AGOTADO', AppColors.danger)
            : stock <= minStock
                ? ('BAJO', AppColors.warning)
                : ('OK', AppColors.inbound);

    return _PillBadge(label: label, color: color);
  }
}

class RoleBadge extends StatelessWidget {
  final UserRole role;

  const RoleBadge({super.key, required this.role});

  @override
  Widget build(BuildContext context) {
    final isAdmin = role == UserRole.admin;
    return _PillBadge(
      label: isAdmin ? 'ADMIN' : 'OPERADOR',
      color: isAdmin ? AppColors.catalog : AppColors.primary,
    );
  }
}

class FlowBadge extends StatelessWidget {
  final TransactionType type;

  const FlowBadge({super.key, required this.type});

  @override
  Widget build(BuildContext context) {
    final isInbound = type == TransactionType.inbound;
    return _PillBadge(
      label: isInbound ? 'ENTRADA' : 'SALIDA',
      color: isInbound ? AppColors.inbound : AppColors.outbound,
    );
  }
}

class CategoryTag extends StatelessWidget {
  final String category;

  const CategoryTag({super.key, required this.category});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: Colors.white12),
      ),
      child: Text(
        category.toUpperCase(),
        style: const TextStyle(
          fontSize: 10,
          fontFamily: 'monospace',
          fontWeight: FontWeight.w700,
          color: Colors.white70,
        ),
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _PillBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontFamily: 'monospace',
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}