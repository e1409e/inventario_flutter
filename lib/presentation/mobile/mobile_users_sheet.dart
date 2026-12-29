import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/entities/app_user.dart';
import '../shared/app_theme.dart';
import '../shared/format_helpers.dart';
import '../shared/status_badges.dart';
import '../state/auth_cubit.dart';
import '../state/auth_state.dart';

Future<void> showMobileUsersSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => const MobileUsersSheet(),
  );
}

class MobileUsersSheet extends StatefulWidget {
  const MobileUsersSheet({super.key});

  @override
  State<MobileUsersSheet> createState() => _MobileUsersSheetState();
}

class _MobileUsersSheetState extends State<MobileUsersSheet> {
  bool _showForm = false;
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

  void _openNew() {
    setState(() {
      _editingUser = null;
      _nameController.clear();
      _pinController.clear();
      _role = UserRole.operador;
      _showForm = true;
    });
  }

  void _openEdit(AppUser user) {
    setState(() {
      _editingUser = user;
      _nameController.text = user.name;
      _pinController.clear();
      _role = user.role;
      _showForm = true;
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

    if (_editingUser != null &&
        pin.isNotEmpty &&
        (pin.length < 4 || pin.length > 6)) {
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

    if (mounted) {
      setState(() => _showForm = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, state) {
        if (state is! AuthAuthenticated) return const SizedBox.shrink();
        final users = state.allUsers;
        final active = state.activeUser;

        return Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: FractionallySizedBox(
            heightFactor: 0.85,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    children: [
                      if (_showForm)
                        IconButton(
                          icon: const Icon(Icons.arrow_back_rounded, size: 20),
                          onPressed: () => setState(() => _showForm = false),
                        ),
                      const Icon(
                        Icons.manage_accounts_rounded,
                        color: AppColors.catalog,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _showForm
                              ? (_editingUser == null
                                  ? 'NUEVO USUARIO'
                                  : 'EDITAR USUARIO')
                              : 'USUARIOS Y PIN',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Expanded(
                  child: _showForm
                      ? _buildForm(active)
                      : _buildList(users, active),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildList(List<AppUser> users, AppUser active) {
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: users.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final u = users[index];
              final isSelf = u.id == active.id;

              return Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: ListTile(
                  title: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        u.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: u.isActive ? Colors.white : Colors.white38,
                        ),
                      ),
                      RoleBadge(role: u.role),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () => _openEdit(u),
                      ),
                      if (!isSelf)
                        Switch(
                          value: u.isActive,
                          activeThumbColor: AppColors.inbound,
                          onChanged: (v) => context
                              .read<AuthCubit>()
                              .updateUser(userId: u.id, isActive: v),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.catalog,
                foregroundColor: Colors.black,
              ),
              onPressed: _openNew,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text(
                'AGREGAR USUARIO',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildForm(AppUser active) {
    final isSelf = _editingUser?.id == active.id;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
            key: ValueKey('mob_role_$_role'),
            initialValue: _role,
            dropdownColor: AppColors.input,
            decoration: const InputDecoration(
              labelText: 'Rol',
              prefixIcon: Icon(Icons.shield_outlined, size: 18),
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
            onChanged: isSelf
                ? null
                : (v) {
                    if (v != null) setState(() => _role = v);
                  },
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.catalog,
                foregroundColor: Colors.black,
              ),
              onPressed: () => _save(active),
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(
                _editingUser == null ? 'CREAR USUARIO' : 'ACTUALIZAR',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ],
      ),
    );
  }
}