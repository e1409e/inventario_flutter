import 'package:material_ui/material_ui.dart';
import '../../core/utils/demo_license_guard.dart';
import 'app_theme.dart';

class DemoLockScreen extends StatefulWidget {
  final DemoAccessStatus status;
  final DemoLicenseGuard guard;
  final VoidCallback onUnlocked;
  final Future<void> Function() onRetry;

  const DemoLockScreen({
    super.key,
    required this.status,
    required this.guard,
    required this.onUnlocked,
    required this.onRetry,
  });

  @override
  State<DemoLockScreen> createState() => _DemoLockScreenState();
}

class _DemoLockScreenState extends State<DemoLockScreen> {
  final TextEditingController _keyController = TextEditingController();
  bool _obscureKey = true;
  bool _isSubmitting = false;
  bool _isRetrying = false;
  String? _errorMessage;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  (IconData icon, Color color, String title, String description) _statusCopy() {
    switch (widget.status) {
      case DemoAccessStatus.clockTampered:
        return (
          Icons.schedule_rounded,
          AppColors.warning,
          'RELOJ DEL SISTEMA ALTERADO',
          'Se detectó un cambio hacia atrás en la fecha u hora del equipo. Restablece la hora correcta de Windows o ingresa una clave de activación.',
        );
      case DemoAccessStatus.tampered:
        return (
          Icons.gpp_bad_outlined,
          AppColors.danger,
          'CONTROL DE EVALUACIÓN INVÁLIDO',
          'El archivo local de control fue modificado o está dañado. Ingresa la clave de activación para continuar usando esta copia.',
        );
      case DemoAccessStatus.expired:
      case DemoAccessStatus.active:
      case DemoAccessStatus.unlocked:
        return (
          Icons.lock_clock_rounded,
          AppColors.danger,
          'PERÍODO DE EVALUACIÓN FINALIZADO',
          'Esta copia de demostración completó sus 24 horas de prueba o alcanzó su fecha límite. Ingresa la clave de activación para desbloquearla.',
        );
    }
  }

  Future<void> _submit() async {
    final key = _keyController.text.trim();
    if (key.isEmpty || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final ok = await widget.guard.unlockWithKey(key);
    if (!mounted) return;

    if (ok) {
      widget.onUnlocked();
      return;
    }

    setState(() {
      _isSubmitting = false;
      _errorMessage = 'Clave incorrecta. Verifica e intenta de nuevo.';
    });
  }

  Future<void> _retry() async {
    if (_isRetrying) return;
    setState(() {
      _isRetrying = true;
      _errorMessage = null;
    });
    await widget.onRetry();
    if (!mounted) return;
    setState(() => _isRetrying = false);
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, description) = _statusCopy();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: color.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Icon(icon, color: color, size: 30),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'INVENTARIO PRO  •  DEMO LOCAL',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                        color: Colors.white38,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      description,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _keyController,
                      enabled: !_isSubmitting && !_isRetrying,
                      obscureText: _obscureKey,
                      autofocus: true,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        letterSpacing: 1.2,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Clave de activación',
                        hintText: 'Ingresa la clave entregada',
                        prefixIcon: const Icon(Icons.key_rounded, size: 18),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureKey
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 18,
                          ),
                          onPressed: () =>
                              setState(() => _obscureKey = !_obscureKey),
                        ),
                      ),
                      onChanged: (_) {
                        if (_errorMessage != null) {
                          setState(() => _errorMessage = null);
                        }
                      },
                      onSubmitted: (_) => _submit(),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 44,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed:
                            (_isSubmitting || _isRetrying) ? null : _submit,
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.lock_open_rounded, size: 18),
                        label: Text(
                          _isSubmitting ? 'VERIFICANDO...' : 'ACTIVAR ACCESO',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ),
                    if (widget.status == DemoAccessStatus.clockTampered) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed:
                            (_isSubmitting || _isRetrying) ? null : _retry,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: Text(
                          _isRetrying ? 'COMPROBANDO...' : 'VOLVER A COMPROBAR',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}