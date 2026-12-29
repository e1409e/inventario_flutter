import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import '../../core/entities/inventory_transaction.dart';
import '../../core/entities/paginated_transactions.dart';
import '../../core/utils/excel_report_exporter.dart';
import '../../core/utils/pdf_report_generator.dart';
import '../state/transactions_cubit.dart';
import 'app_theme.dart';
import 'format_helpers.dart';

Future<void> showDailyReportDialog(BuildContext context) {
  return showDialog(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: const DailyReportPanel(),
      ),
    ),
  );
}

class DailyReportPanel extends StatefulWidget {
  const DailyReportPanel({super.key});

  @override
  State<DailyReportPanel> createState() => _DailyReportPanelState();
}

class _DailyReportPanelState extends State<DailyReportPanel> {
  DateTime _selectedDate = DateTime.now();
  bool _isLoading = true;
  String? _error;

  String? _selectedInboundCategory;
  String? _selectedOutboundCategory;

  List<DailyProductMovement> _inboundMovements = [];
  List<DailyProductMovement> _outboundMovements = [];

  @override
  void initState() {
    super.initState();
    _loadDailyData();
  }

  Future<void> _loadDailyData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final cubit = context.read<TransactionsCubit>();
      final results = await Future.wait([
        cubit.getDailySummary(
          date: _selectedDate,
          type: TransactionType.inbound,
          category: _selectedInboundCategory,
        ),
        cubit.getDailySummary(
          date: _selectedDate,
          type: TransactionType.outbound,
          category: _selectedOutboundCategory,
        ),
      ]);

      if (!mounted) return;
      setState(() {
        _inboundMovements = results[0];
        _outboundMovements = results[1];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showAppDatePicker(
      context,
      initialDate: _selectedDate,
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
      await _loadDailyData();
    }
  }

  Future<void> _exportPdf(TransactionType type) async {
    final isInbound = type == TransactionType.inbound;
    final data = isInbound ? _inboundMovements : _outboundMovements;
    final category =
        isInbound ? _selectedInboundCategory : _selectedOutboundCategory;

    if (data.isEmpty) {
      showAppSnackBar(
        context,
        'No hay registros para exportar con este filtro.',
        isError: true,
      );
      return;
    }

    try {
      final pdfBytes = await PdfReportGenerator.generateDailyMovementReport(
        movements: data,
        reportDate: _selectedDate,
        type: type,
        category: category,
      );
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final tipoStr = isInbound ? 'Entradas' : 'Salidas';
      final catSuffix =
          category != null ? '_${category.replaceAll(' ', '')}' : '';

      if (!mounted) return;
      await Printing.layoutPdf(
        onLayout: (format) async => pdfBytes,
        name: 'Reporte_$tipoStr${catSuffix}_$dateStr.pdf',
      );
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Error al generar PDF: $e', isError: true);
      }
    }
  }

  Future<void> _exportExcel(TransactionType type) async {
    final isInbound = type == TransactionType.inbound;
    final data = isInbound ? _inboundMovements : _outboundMovements;
    final category =
        isInbound ? _selectedInboundCategory : _selectedOutboundCategory;

    if (data.isEmpty) {
      showAppSnackBar(
        context,
        'No hay registros para exportar con este filtro.',
        isError: true,
      );
      return;
    }

    try {
      final resultPath =
          await ExcelReportExporter.exportDailyMovementToExcelCsv(
        movements: data,
        reportDate: _selectedDate,
        type: type,
        category: category,
      );
      if (mounted) {
        showAppSnackBar(context, 'Excel (CSV) listo: $resultPath');
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Error al exportar Excel: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final formattedDate = DateFormat('dd/MM/yyyy').format(_selectedDate);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'REPORTES DIARIOS POR FLUJO',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Filtra por fecha operativa y categoría',
                    style: TextStyle(fontSize: 11, color: Colors.white54),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            children: [
              const Text(
                'FECHA:',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: Colors.white70,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(
                    Icons.calendar_month_rounded,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  label: Text(
                    formattedDate,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Error al consultar el día: $_error',
                style: const TextStyle(color: AppColors.danger, fontSize: 12),
              ),
            )
          else ...[
            _buildSection(
              title: 'REPORTE DE ENTRADAS',
              subtitle:
                  '${_inboundMovements.length} productos (${_selectedInboundCategory ?? 'Todas'})',
              color: AppColors.inbound,
              icon: Icons.arrow_downward_rounded,
              categories: TransactionCategories.inboundCategories,
              selectedCategory: _selectedInboundCategory,
              onCategoryChanged: (val) {
                setState(() => _selectedInboundCategory = val);
                _loadDailyData();
              },
              hasData: _inboundMovements.isNotEmpty,
              onPdf: () => _exportPdf(TransactionType.inbound),
              onExcel: () => _exportExcel(TransactionType.inbound),
            ),
            const SizedBox(height: 12),
            _buildSection(
              title: 'REPORTE DE SALIDAS',
              subtitle:
                  '${_outboundMovements.length} productos (${_selectedOutboundCategory ?? 'Todas'})',
              color: AppColors.outbound,
              icon: Icons.arrow_upward_rounded,
              categories: TransactionCategories.outboundCategories,
              selectedCategory: _selectedOutboundCategory,
              onCategoryChanged: (val) {
                setState(() => _selectedOutboundCategory = val);
                _loadDailyData();
              },
              hasData: _outboundMovements.isNotEmpty,
              onPdf: () => _exportPdf(TransactionType.outbound),
              onExcel: () => _exportExcel(TransactionType.outbound),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required String subtitle,
    required Color color,
    required IconData icon,
    required List<String> categories,
    required String? selectedCategory,
    required ValueChanged<String?> onCategoryChanged,
    required bool hasData,
    required VoidCallback onPdf,
    required VoidCallback onExcel,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: hasData ? color.withValues(alpha: 0.4) : AppColors.border,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: color.withValues(alpha: 0.14),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  value: selectedCategory,
                  dropdownColor: AppColors.input,
                  style: const TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: Colors.white,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('TODAS'),
                    ),
                    ...categories.map(
                      (c) => DropdownMenuItem<String?>(
                        value: c,
                        child: Text(c.toUpperCase()),
                      ),
                    ),
                  ],
                  onChanged: onCategoryChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: hasData ? onPdf : null,
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                  label: const Text(
                    'PDF / IMPRIMIR',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.danger,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: hasData ? onExcel : null,
                  icon: const Icon(Icons.table_view_rounded, size: 16),
                  label: const Text(
                    'EXCEL (CSV)',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.inbound,
                    side: BorderSide(
                      color: hasData
                          ? AppColors.inbound.withValues(alpha: 0.6)
                          : AppColors.border,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}