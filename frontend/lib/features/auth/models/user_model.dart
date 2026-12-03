class UserModel {
  final int id;
  final String email;
  final String username;
  final String? avatarUrl;
  final String role;
  final bool isVerified;
  final bool phoneVerified;
  final bool isActive;
  final List<String> permissions;
  final bool hasExplicitPermissions;

  const UserModel({
    required this.id,
    required this.email,
    required this.username,
    this.avatarUrl,
    this.role = 'user',
    this.isVerified = false,
    this.phoneVerified = false,
    this.isActive = true,
    this.permissions = const [],
    this.hasExplicitPermissions = false,
  });

  static const Set<String> staffRoles = {
    'admin',
    'super_admin',
    'catalog_editor',
    'moderator',
    'analyst',
  };

  static const Map<String, Set<String>> _roleDefaultPermissions = {
    'user': {},
    'analyst': {'analytics:read'},
    'moderator': {'analytics:read', 'posts:moderate', 'reports:manage'},
    'catalog_editor': {
      'analytics:read',
      'catalog:write',
      'curations:write',
      'posts:publish',
      'sync:trigger',
    },
    'admin': {
      'analytics:read',
      'catalog:write',
      'curations:write',
      'posts:publish',
      'posts:moderate',
      'reports:manage',
      'sync:trigger',
      'settings:read',
    },
  };

  String get normalizedRole => role.trim().toLowerCase();
  bool get isAdmin => staffRoles.contains(normalizedRole);
  bool get isSuperAdmin => normalizedRole == 'super_admin';

  bool hasPermission(String permission) {
    if (isSuperAdmin) return true;
    if (hasExplicitPermissions || permissions.isNotEmpty) {
      return permissions.contains(permission);
    }
    final defaults = _roleDefaultPermissions[normalizedRole] ?? const <String>{};
    return defaults.contains(permission);
  }

  bool hasAnyPermission(Iterable<String> required) {
    if (isSuperAdmin) return true;
    return required.any(hasPermission);
  }

  bool get canManageCatalog => hasPermission('catalog:write');
  bool get canManageCurations => hasPermission('curations:write');
  bool get canModerate => hasPermission('posts:moderate');
  bool get canPublishPosts => hasPermission('posts:publish');
  bool get canViewAnalytics => hasPermission('analytics:read');
  bool get canManageUsers => hasPermission('users:manage');
  bool get canManageReports => hasPermission('reports:manage');
  bool get canTriggerSync => hasAnyPermission(const ['sync:trigger', 'backups:create']);
  bool get canReadSettings => hasAnyPermission(const ['settings:read', 'settings:write']);

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final rawPerms = json['permissions'];
    final parsedPerms = rawPerms is List
        ? rawPerms.whereType<String>().map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    return UserModel(
      id: json['id'] as int,
      email: json['email'] as String,
      username: json['username'] as String,
      avatarUrl: json['avatar_url'] as String?,
      role: json['role'] as String? ?? 'user',
      isVerified: json['is_verified'] as bool? ?? false,
      phoneVerified: json['phone_verified'] as bool? ?? false,
      isActive: json['is_active'] as bool? ?? true,
      permissions: parsedPerms,
      hasExplicitPermissions: rawPerms is List,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'username': username,
      'avatar_url': avatarUrl,
      'role': role,
      'is_verified': isVerified,
      'phone_verified': phoneVerified,
      'is_active': isActive,
      'permissions': permissions,
    };
  }
}
