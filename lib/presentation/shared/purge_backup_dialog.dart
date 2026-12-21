import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/entities/app_user.dart';
import '../../core/utils/backup_exporter.dart';
import '../state/inventory_cubit.dart';
import 'app_theme.dart';
import 'format_helpers.dart';

Future<void> showPurgeBackupDialog(
  BuildContext context,
  AppUser currentUser,
) async {
  if (!currentUser.canPurgeDatabase) {
    showAppSnackBar(
      context,
      'Solo un Administrador puede respaldar y depurar el historial.',
      isError: true,
    );
    return;
  }

  final repository = context.read<InventoryCubit>().repository;
  final cutoffDate = DateTime.now().subtract(const Duration(days: 90));
  final cutoffFormatted = DateFormat('dd/MM/yyyy').format(cutoffDate);

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );

  try {
    final oldTransactions =
        await repository.getTransactionsOlderThan(cutoffDate);

    if (!context.mounted) return;
    Navigator.pop(context);

    if (oldTransactions.isEmpty) {
      showAppSnackBar(
        context,
        'No existen movimientos anteriores al $cutoffFormatted (> 3 meses).',
      );
      return;
    }

    bool exportJson = true;
    bool exportExcel = true;
    bool exportPdf = true;
    bool isProcessing = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: AppColors.danger, width: 0.8),
              ),
              title: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: AppColors.danger),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'RESPALDO Y DEPURACIÓN HISTÓRICA',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Se detectaron ${oldTransactions.length} movimientos anteriores al $cutoffFormatted.',
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '• Se archivarán en la bóveda SQLite local (con categoría y usuario).\n'
                      '• El stock actual en Turso permanece intacto.\n'
                      '• Formatos adicionales de respaldo:',
                      style: TextStyle(fontSize: 11, color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    CheckboxListTile(
                      value: exportJson,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeColor: AppColors.primary,
                      title: const Text(
                        'Respaldo JSON (estructura completa)',
                        style: TextStyle(fontSize: 12),
                      ),
                      onChanged: isProcessing
                          ? null
                          : (v) => setDialogState(() => exportJson = v ?? true),
                    ),
                    CheckboxListTile(
                      value: exportExcel,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeColor: AppColors.inbound,
                      title: const Text(
                        'Respaldo Excel (CSV detallado)',
                        style: TextStyle(fontSize: 12),
                      ),
                      onChanged: isProcessing
                          ? null
                          : (v) =>
                              setDialogState(() => exportExcel = v ?? true),
                    ),
                    CheckboxListTile(
                      value: exportPdf,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeColor: AppColors.danger,
                      title: const Text(
                        'Reporte PDF de auditoría',
                        style: TextStyle(fontSize: 12),
                      ),
                      onChanged: isProcessing
                          ? null
                          : (v) => setDialogState(() => exportPdf = v ?? true),
                    ),
                    if (isProcessing) ...[
                      const SizedBox(height: 12),
                      const Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Generando respaldos y depurando Turso...',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.warning,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isProcessing
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text(
                    'CANCELAR',
                    style: TextStyle(color: Colors.white54),
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.danger,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isProcessing
                      ? null
                      : () async {
                          if (!exportJson && !exportExcel && !exportPdf) {
                            showAppSnackBar(
                              context,
                              'Selecciona al menos un formato antes de continuar.',
                              isError: true,
                            );
                            return;
                          }

                          setDialogState(() => isProcessing = true);
                          try {
                            final backupPath =
                                await BackupExporter.generateFullBackupFiles(
                              transactions: oldTransactions,
                              cutoffDate: cutoffDate,
                              exportJson: exportJson,
                              exportExcel: exportExcel,
                              exportPdf: exportPdf,
                            );

                            final deletedCount = await repository
                                .archiveLocallyAndDeleteFromCloud(
                              oldTransactions,
                              cutoffDate,
                              userId: currentUser.id,
                            );

                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                            if (context.mounted) {
                              showAppSnackBar(
                                context,
                                'Mantenimiento completado: $deletedCount movimientos archivados.\n$backupPath',
                                duration: const Duration(seconds: 6),
                              );
                            }
                          } catch (e) {
                            setDialogState(() => isProcessing = false);
                            if (context.mounted) {
                              showAppSnackBar(
                                context,
                                'Operación abortada sin cambios en Turso: $e',
                                isError: true,
                              );
                            }
                          }
                        },
                  icon: const Icon(Icons.backup_rounded, size: 16),
                  label: const Text(
                    'RESPALDAR Y DEPURAR',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  } catch (e) {
    if (context.mounted) {
      Navigator.pop(context);
      showAppSnackBar(
        context,
        'Error consultando registros históricos: $e',
        isError: true,
      );
    }
  }
}