import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/entities/app_user.dart';
import '../state/auth_cubit.dart';
import '../state/auth_state.dart';
import 'app_theme.dart';
import 'status_badges.dart';

class UserSelectorScreen extends StatefulWidget {
  const UserSelectorScreen({super.key});

  @override
  State<UserSelectorScreen> createState() => _UserSelectorScreenState();
}

class _UserSelectorScreenState extends State<UserSelectorScreen> {
  AppUser? _selectedUser;
  final TextEditingController _pinController = TextEditingController();
  final FocusNode _pinFocusNode = FocusNode();
  bool _isSubmitting = false;
  bool _obscurePin = true;

  @override
  void dispose() {
    _pinController.dispose();
    _pinFocusNode.dispose();
    super.dispose();
  }

  void _selectUser(AppUser user) {
    setState(() {
      _selectedUser = user;
      _pinController.clear();
    });
    _pinFocusNode.requestFocus();
  }

  void _appendDigit(String digit) {
    if (_selectedUser == null || _pinController.text.length >= 6) return;
    setState(() {
      _pinController.text = '${_pinController.text}$digit';
    });
  }

  void _backspace() {
    if (_pinController.text.isEmpty) return;
    setState(() {
      _pinController.text =
          _pinController.text.substring(0, _pinController.text.length - 1);
    });
  }

  Future<void> _submit() async {
    final user = _selectedUser;
    final pin = _pinController.text.trim();
    if (user == null || pin.length < 4 || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    final ok = await context.read<AuthCubit>().loginWithPin(
          selectedUser: user,
          pin: pin,
        );
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      if (!ok) _pinController.clear();
    });
    if (!ok) _pinFocusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) {
          if (state is AuthLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final unauth = state is AuthUnauthenticated
              ? state
              : const AuthUnauthenticated(availableUsers: []);
          final users = unauth.availableUsers;

          if (_selectedUser != null &&
              !users.any((u) => u.id == _selectedUser!.id)) {
            _selectedUser = null;
          }
          if (_selectedUser == null && users.length == 1) {
            _selectedUser = users.first;
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 780;

              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isWide ? 860 : 420),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildBrandHeader(),
                        const SizedBox(height: 24),
                        if (users.isEmpty)
                          _buildEmptyError(unauth.errorMessage)
                        else if (isWide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 5, child: _buildUsersList(users)),
                              const SizedBox(width: 24),
                              Expanded(
                                flex: 5,
                                child: _buildPinCard(unauth.errorMessage),
                              ),
                            ],
                          )
                        else
                          Column(
                            children: [
                              _buildUsersList(users),
                              const SizedBox(height: 16),
                              _buildPinCard(unauth.errorMessage),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildBrandHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.5)),
          ),
          child: const Icon(
            Icons.warehouse_rounded,
            color: AppColors.primary,
            size: 24,
          ),
        ),
        const SizedBox(width: 14),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'TRIPLE AAA | WAREHOUSE',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
              ),
            ),
            Text(
              'Selecciona tu operador e ingresa el PIN',
              style: TextStyle(fontSize: 12, color: Colors.white54),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmptyError(String? error) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              color: AppColors.danger,
              size: 40,
            ),
            const SizedBox(height: 12),
            Text(
              error ?? 'No hay usuarios activos registrados en Turso.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => context.read<AuthCubit>().loadUsers(),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('REINTENTAR'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUsersList(List<AppUser> users) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'USUARIOS DISPONIBLES',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: Colors.white54,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  tooltip: 'Recargar usuarios',
                  onPressed: () => context.read<AuthCubit>().loadUsers(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...users.map((u) {
              final selected = _selectedUser?.id == u.id;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primary.withValues(alpha: 0.14)
                      : AppColors.input,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected ? AppColors.primary : AppColors.border,
                    width: selected ? 1.5 : 1,
                  ),
                ),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  onTap: () => _selectUser(u),
                  leading: CircleAvatar(
                    backgroundColor: (u.isAdmin
                            ? AppColors.catalog
                            : AppColors.primary)
                        .withValues(alpha: 0.18),
                    child: Text(
                      u.name.isNotEmpty ? u.name[0].toUpperCase() : '?',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: u.isAdmin
                            ? AppColors.catalog
                            : AppColors.primary,
                      ),
                    ),
                  ),
                  title: Text(
                    u.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: RoleBadge(role: u.role),
                    ),
                  ),
                  trailing: selected
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.primary,
                        )
                      : const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white24,
                        ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildPinCard(String? errorMessage) {
    final hasUser = _selectedUser != null;
    final canSubmit = hasUser && _pinController.text.length >= 4 && !_isSubmitting;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              hasUser
                  ? 'PIN DE ACCESO — ${_selectedUser!.name.toUpperCase()}'
                  : 'SELECCIONA UN USUARIO',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
                color: Colors.white70,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _pinController,
              focusNode: _pinFocusNode,
              enabled: hasUser && !_isSubmitting,
              obscureText: _obscurePin,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              style: const TextStyle(
                fontSize: 22,
                letterSpacing: 8,
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                hintText: '••••',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePin
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                  onPressed: () => setState(() => _obscurePin = !_obscurePin),
                ),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
            if (errorMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                errorMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 16),
            _buildKeypad(enabled: hasUser && !_isSubmitting),
            const SizedBox(height: 16),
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
                onPressed: canSubmit ? _submit : null,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.login_rounded, size: 18),
                label: Text(
                  _isSubmitting ? 'VERIFICANDO...' : 'INGRESAR AL SISTEMA',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeypad({required bool enabled}) {
    const keys = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['C', '0', '<'],
    ];

    return Column(
      children: keys.map((row) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: row.map((key) {
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.input,
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: !enabled
                          ? null
                          : () {
                              if (key == 'C') {
                                setState(() => _pinController.clear());
                              } else if (key == '<') {
                                _backspace();
                              } else {
                                _appendDigit(key);
                              }
                            },
                      child: key == '<'
                          ? const Icon(
                              Icons.backspace_outlined,
                              size: 18,
                              color: Colors.white70,
                            )
                          : Text(
                              key,
                              style: TextStyle(
                                fontSize: 16,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                color: key == 'C'
                                    ? AppColors.warning
                                    : Colors.white,
                              ),
                            ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }
}