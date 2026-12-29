import 'package:uuid/uuid.dart';
import '../../core/entities/app_user.dart';
import '../../core/repositories/auth_repository.dart';
import '../datasources/remote_datasource.dart';
import '../../core/utils/pin_hasher.dart';

class AuthRepositoryImpl implements AuthRepository {
  final RemoteDataSource remoteDataSource;
  final Uuid _uuid = const Uuid();

  AuthRepositoryImpl({required this.remoteDataSource});

  AppUser _mapUser(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'].toString(),
      name: json['name'].toString(),
      role: json['role'] == 'admin' ? UserRole.admin : UserRole.operador,
      isActive: json['is_active'] == true,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  @override
  Future<List<AppUser>> getActiveUsers() async {
    final rows = await remoteDataSource.fetchUsers(onlyActive: true);
    return rows.map(_mapUser).toList();
  }

  @override
  Future<List<AppUser>> getAllUsers() async {
    final rows = await remoteDataSource.fetchUsers(onlyActive: false);
    return rows.map(_mapUser).toList();
  }

  @override
  Future<AppUser?> verifyPin({
    required String userId,
    required String pin,
  }) async {
    final pinHash = PinHasher.hashPin(pin);
    final row = await remoteDataSource.verifyUserPin(userId, pinHash);
    if (row == null) return null;
    return _mapUser(row);
  }

  @override
  Future<AppUser> createUser({
    required String name,
    required String pin,
    required UserRole role,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final roleStr = role == UserRole.admin ? 'admin' : 'operador';

    await remoteDataSource.upsertUser({
      'id': id,
      'name': name.trim(),
      'pin_hash': PinHasher.hashPin(pin),
      'role': roleStr,
      'is_active': true,
      'created_at': now.toIso8601String(),
    });

    return AppUser(
      id: id,
      name: name.trim(),
      role: role,
      isActive: true,
      createdAt: now,
    );
  }

  @override
  Future<void> updateUser({
    required String userId,
    String? name,
    String? newPin,
    UserRole? role,
    bool? isActive,
  }) async {
    final all = await getAllUsers();
    final existing = all.firstWhere((u) => u.id == userId);

    final effectiveRole = role ?? existing.role;
    await remoteDataSource.upsertUser({
      'id': userId,
      'name': (name ?? existing.name).trim(),
      if (newPin != null && newPin.isNotEmpty)
        'pin_hash': PinHasher.hashPin(newPin),
      'role': effectiveRole == UserRole.admin ? 'admin' : 'operador',
      'is_active': isActive ?? existing.isActive,
    });
  }
}