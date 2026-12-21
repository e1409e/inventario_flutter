import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/entities/app_user.dart';
import '../../../core/repositories/auth_repository.dart';
import 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  final AuthRepository authRepository;

  AuthCubit({required this.authRepository}) : super(AuthLoading());

  Future<void> loadUsers() async {
    emit(AuthLoading());
    try {
      final users = await authRepository.getActiveUsers();
      emit(AuthUnauthenticated(availableUsers: users));
    } catch (e) {
      emit(
        AuthUnauthenticated(
          availableUsers: const [],
          errorMessage: 'Error cargando usuarios: $e',
        ),
      );
    }
  }

  Future<bool> loginWithPin({
    required AppUser selectedUser,
    required String pin,
  }) async {
    final current = state;
    final users = current is AuthUnauthenticated
        ? current.availableUsers
        : <AppUser>[selectedUser];

    try {
      final verified = await authRepository.verifyPin(
        userId: selectedUser.id,
        pin: pin,
      );

      if (verified == null) {
        emit(
          AuthUnauthenticated(
            availableUsers: users,
            errorMessage: 'PIN incorrecto para ${selectedUser.name}',
          ),
        );
        return false;
      }

      final allUsers = verified.isAdmin
          ? await authRepository.getAllUsers()
          : <AppUser>[verified];

      emit(AuthAuthenticated(activeUser: verified, allUsers: allUsers));
      return true;
    } catch (e) {
      emit(
        AuthUnauthenticated(
          availableUsers: users,
          errorMessage: 'Error de autenticación: $e',
        ),
      );
      return false;
    }
  }

  Future<void> logout() async {
    await loadUsers();
  }

  Future<void> createUser({
    required String name,
    required String pin,
    required UserRole role,
  }) async {
    final current = state;
    if (current is! AuthAuthenticated || !current.activeUser.canManageUsers) {
      return;
    }

    try {
      await authRepository.createUser(name: name, pin: pin, role: role);
      final updatedList = await authRepository.getAllUsers();
      emit(
        AuthAuthenticated(
          activeUser: current.activeUser,
          allUsers: updatedList,
          feedbackMessage: 'Usuario "$name" creado correctamente',
        ),
      );
    } catch (e) {
      emit(
        AuthAuthenticated(
          activeUser: current.activeUser,
          allUsers: current.allUsers,
          feedbackMessage: 'Error al crear usuario: $e',
          isErrorFeedback: true,
        ),
      );
    }
  }

  Future<void> updateUser({
    required String userId,
    String? name,
    String? newPin,
    UserRole? role,
    bool? isActive,
  }) async {
    final current = state;
    if (current is! AuthAuthenticated || !current.activeUser.canManageUsers) {
      return;
    }

    try {
      await authRepository.updateUser(
        userId: userId,
        name: name,
        newPin: newPin,
        role: role,
        isActive: isActive,
      );
      final updatedList = await authRepository.getAllUsers();
      final refreshedActive = updatedList.firstWhere(
        (u) => u.id == current.activeUser.id,
        orElse: () => current.activeUser,
      );

      emit(
        AuthAuthenticated(
          activeUser: refreshedActive,
          allUsers: updatedList,
          feedbackMessage: 'Usuario actualizado',
        ),
      );
    } catch (e) {
      emit(
        AuthAuthenticated(
          activeUser: current.activeUser,
          allUsers: current.allUsers,
          feedbackMessage: 'Error al actualizar usuario: $e',
          isErrorFeedback: true,
        ),
      );
    }
  }
}