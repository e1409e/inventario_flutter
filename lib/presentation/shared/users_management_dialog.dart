import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/entities/app_user.dart';
import '../state/auth_cubit.dart';
import '../state/auth_state.dart';
import 'app_theme.dart';
import 'format_helpers.dart';
import 'status_badges.dart';

Future<void> showUsersManagementDialog(BuildContext context) {
  return showDialog(
    context: context,
    builder: (_) => const UsersManagementDialog(),
  );
}

class UsersManagementDialog extends StatefulWidget {
  const UsersManagementDialog({super.key});

  @override
  State<UsersManagementDialog> createState() => _UsersManagementDialogState();
}

class _UsersManagementDialogState extends State<UsersManagementDialog> {
  AppUser? _editingUser;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  UserRole _role = UserRole.operador;

  @override
  void dispose() {
    _nameController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  void _startNew() {
    setState(() {
      _editingUser = null;
      _nameController.clear();
      _pinController.clear();
      _role = UserRole.operador;
    });
  }

  void _startEdit(AppUser user) {
    setState(() {
      _editingUser = user;
      _nameController.text = user.name;
      _pinController.clear();
      _role = user.role;
    });
  }

  Future<void> _save(AppUser activeUser) async {
    final name = _nameController.text.trim();
    final pin = _pinController.text.trim();

    if (name.isEmpty) {
      showAppSnackBar(context, 'El nombre es obligatorio.', isError: true);
      return;
    }

    if (_editingUser == null && (pin.length < 4 || pin.length > 6)) {
      showAppSnackBar(
        context,
        'El PIN debe tener entre 4 y 6 dígitos.',
        isError: true,
      );
      return;
    }

    if (_editingUser != null && pin.isNotEmpty && (pin.length < 4 || pin.length > 6)) {
      showAppSnackBar(
        context,
        'El nuevo PIN debe tener entre 4 y 6 dígitos.',
        isError: true,
      );
      return;
    }

    final cubit = context.read<AuthCubit>();
    if (_editingUser == null) {
      await cubit.createUser(name: name, pin: pin, role: _role);
    } else {
      await cubit.updateUser(
        userId: _editingUser!.id,
        name: name,
        newPin: pin.isNotEmpty ? pin : null,
        role: _editingUser!.id == activeUser.id ? _editingUser!.role : _role,
      );
    }
    _startNew();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, state) {
        if (state is! AuthAuthenticated) return const SizedBox.shrink();
        final users = state.allUsers;
        final active = state.activeUser;

        return Dialog(
          backgroundColor: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760, maxHeight: 540),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.manage_accounts_rounded,
                            color: AppColors.catalog,
                          ),
                          SizedBox(width: 10),
                          Text(
                            'GESTIÓN DE USUARIOS Y PIN',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: ListView.builder(
                            itemCount: users.length,
                            itemBuilder: (context, index) {
                              final u = users[index];
                              final isSelf = u.id == active.id;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _editingUser?.id == u.id
                                        ? AppColors.catalog
                                        : AppColors.border,
                                  ),
                                ),
                                child: ListTile(
                                  dense: true,
                                  title: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          u.name,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: u.isActive
                                                ? Colors.white
                                                : Colors.white38,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      RoleBadge(role: u.role),
                                      if (!u.isActive) ...[
                                        const SizedBox(width: 6),
                                        const Text(
                                          'INACTIVO',
                                          style: TextStyle(
                                            fontSize: 9,
                                            color: AppColors.danger,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                        ),
                                        tooltip: 'Editar / Cambiar PIN',
                                        onPressed: () => _startEdit(u),
                                      ),
                                      if (!isSelf)
                                        Switch(
                                          value: u.isActive,
                                          activeThumbColor: AppColors.inbound,
                                          onChanged: (val) => context
                                              .read<AuthCubit>()
                                              .updateUser(
                                                userId: u.id,
                                                isActive: val,
                                              ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const VerticalDivider(width: 28),
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                _editingUser == null
                                    ? 'NUEVO USUARIO'
                                    : 'EDITAR: ${_editingUser!.name.toUpperCase()}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.catalog,
                                  letterSpacing: 1.0,
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: _nameController,
                                decoration: const InputDecoration(
                                  labelText: 'Nombre del operador',
                                  prefixIcon: Icon(Icons.person_outline),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _pinController,
                                obscureText: true,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(6),
                                ],
                                decoration: InputDecoration(
                                  labelText: _editingUser == null
                                      ? 'PIN (4 a 6 dígitos)'
                                      : 'Nuevo PIN (opcional)',
                                  prefixIcon: const Icon(Icons.pin_outlined),
                                ),
                              ),
                              const SizedBox(height: 12),
                              DropdownButtonFormField<UserRole>(
                                initialValue: _role,
                                dropdownColor: AppColors.input,
                                decoration: const InputDecoration(
                                  labelText: 'Rol',
                                  prefixIcon:
                                      Icon(Icons.shield_outlined, size: 18),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: UserRole.admin,
                                    child: Text('ADMINISTRADOR'),
                                  ),
                                  DropdownMenuItem(
                                    value: UserRole.operador,
                                    child: Text('OPERADOR'),
                                  ),
                                ],
                                onChanged: _editingUser?.id == active.id
                                    ? null
                                    : (val) {
                                        if (val != null) {
                                          setState(() => _role = val);
                                        }
                                      },
                              ),
                              const Spacer(),
                              Row(
                                children: [
                                  if (_editingUser != null)
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: _startNew,
                                        child: const Text('CANCELAR'),
                                      ),
                                    ),
                                  if (_editingUser != null)
                                    const SizedBox(width: 8),
                                  Expanded(
                                    flex: 2,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.catalog,
                                        foregroundColor: Colors.black,
                                      ),
                                      onPressed: () => _save(active),
                                      icon: const Icon(Icons.save_outlined,
                                          size: 18),
                                      label: Text(
                                        _editingUser == null
                                            ? 'CREAR'
                                            : 'ACTUALIZAR',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}