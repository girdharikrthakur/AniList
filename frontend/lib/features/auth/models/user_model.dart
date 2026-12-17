import 'package:anitrack/shared/models/anime_model.dart';

class UserModel {
  final int id;
  final String email;
  final String username;
  final String? avatarUrl;
  final List<String> avatarHistory;
  final String role;
  final bool isVerified;
  final bool hasPassword;
  final bool phoneVerified;
  final String? phoneNumber;
  final String? countryCode;
  final bool profileCompleted;
  final DateTime? usernameUpdatedAt;
  final DateTime? usernameNextChangeAt;
  final bool isActive;
  final bool isPro;
  final bool isSupporter;
  final List<String> permissions;
  final bool hasExplicitPermissions;

  const UserModel({
    required this.id,
    required this.email,
    required this.username,
    this.avatarUrl,
    this.avatarHistory = const [],
    this.role = 'user',
    this.isVerified = false,
    this.hasPassword = true,
    this.phoneVerified = false,
    this.phoneNumber,
    this.countryCode,
    this.profileCompleted = true,
    this.usernameUpdatedAt,
    this.usernameNextChangeAt,
    this.isActive = true,
    this.isPro = false,
    this.isSupporter = false,
    this.permissions = const [],
    this.hasExplicitPermissions = false,
  });

  bool get isUsernameCooldownActive =>
      profileCompleted &&
      usernameNextChangeAt != null &&
      usernameNextChangeAt!.isAfter(DateTime.now().toUtc());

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
  bool get hasUnlimitedEdit => isPro || isSupporter || isAdmin || canModerate;
  bool get canUseSupporterEmblems =>
      isPro || isSupporter || isAdmin || permissions.contains('supporter:emblems');

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final rawPerms = json['permissions'];
    final parsedPerms = rawPerms is List
        ? rawPerms.whereType<String>().map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    final rawUsernameUpdatedAt = json['username_updated_at'] as String?;
    final rawNextChangeAt = json['username_next_change_at'] as String?;
    final rawAvatarHistory = json['avatar_history'];
    final parsedHistory = rawAvatarHistory is List
        ? rawAvatarHistory
            .whereType<String>()
            .map((u) => resolveMediaUrl(u))
            .whereType<String>()
            .where((u) => u.trim().isNotEmpty)
            .toList()
        : const <String>[];
    return UserModel(
      id: json['id'] as int,
      email: json['email'] as String,
      username: json['username'] as String,
      avatarUrl: resolveMediaUrl(json['avatar_url']),
      avatarHistory: parsedHistory,
      role: json['role'] as String? ?? 'user',
      isVerified: json['is_verified'] as bool? ?? false,
      hasPassword: json['has_password'] as bool? ?? true,
      phoneVerified: json['phone_verified'] as bool? ?? false,
      phoneNumber: json['phone_number'] as String?,
      countryCode: (json['country_code'] as String?)?.trim().toUpperCase(),
      profileCompleted: json['profile_completed'] as bool? ?? true,
      usernameUpdatedAt: rawUsernameUpdatedAt != null
          ? DateTime.tryParse(rawUsernameUpdatedAt)?.toUtc()
          : null,
      usernameNextChangeAt: rawNextChangeAt != null
          ? DateTime.tryParse(rawNextChangeAt)?.toUtc()
          : null,
      isActive: json['is_active'] as bool? ?? true,
      isPro: json['is_pro'] == true,
      isSupporter: json['is_supporter'] == true || json['supporter'] == true || json['is_pro'] == true,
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
      'avatar_history': avatarHistory,
      'role': role,
      'is_verified': isVerified,
      'has_password': hasPassword,
      'phone_verified': phoneVerified,
      'phone_number': phoneNumber,
      'country_code': countryCode,
      'profile_completed': profileCompleted,
      'username_updated_at': usernameUpdatedAt?.toIso8601String(),
      'username_next_change_at': usernameNextChangeAt?.toIso8601String(),
      'is_active': isActive,
      'is_pro': isPro,
      'is_supporter': isSupporter,
      'permissions': permissions,
    };
  }
}
