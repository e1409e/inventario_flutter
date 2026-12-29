import '../entities/app_user.dart';

abstract class AuthRepository {
  Future<List<AppUser>> getActiveUsers();
  Future<List<AppUser>> getAllUsers();
  Future<AppUser?> verifyPin({required String userId, required String pin});
  Future<AppUser> createUser({
    required String name,
    required String pin,
    required UserRole role,
  });
  Future<void> updateUser({
    required String userId,
    String? name,
    String? newPin,
    UserRole? role,
    bool? isActive,
  });
}