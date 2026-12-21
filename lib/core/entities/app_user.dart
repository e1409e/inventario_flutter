enum UserRole { admin, operador }

class AppUser {
  final String id;
  final String name;
  final UserRole role;
  final bool isActive;
  final DateTime createdAt;

  const AppUser({
    required this.id,
    required this.name,
    required this.role,
    this.isActive = true,
    required this.createdAt,
  });

  bool get isAdmin => role == UserRole.admin;

  // Permisos operativos por rol
  bool get canManageCatalog => isAdmin;
  bool get canPurgeDatabase => isAdmin;
  bool get canManageUsers => isAdmin;
  bool get canDoInventoryAdjustment => isAdmin;

  AppUser copyWith({
    String? name,
    UserRole? role,
    bool? isActive,
  }) {
    return AppUser(
      id: id,
      name: name ?? this.name,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
    );
  }
}