class UserModel {
  final int id;
  final String email;
  final String username;
  final String? avatarUrl;
  final String role;
  final bool isVerified;
  final bool isActive;

  const UserModel({
    required this.id,
    required this.email,
    required this.username,
    this.avatarUrl,
    this.role = 'user',
    this.isVerified = false,
    this.isActive = true,
  });

  static const Set<String> staffRoles = {
    'admin',
    'super_admin',
    'catalog_editor',
    'moderator',
    'analyst',
  };

  bool get isAdmin => staffRoles.contains(role);
  bool get isSuperAdmin => role == 'super_admin';
  bool get canManageCatalog =>
      const {'super_admin', 'admin', 'catalog_editor'}.contains(role);
  bool get canModerate =>
      const {'super_admin', 'admin', 'moderator'}.contains(role);
  bool get canViewAnalytics => const {
        'super_admin',
        'admin',
        'analyst',
        'moderator',
        'catalog_editor',
      }.contains(role);

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as int,
      email: json['email'] as String,
      username: json['username'] as String,
      avatarUrl: json['avatar_url'] as String?,
      role: json['role'] as String? ?? 'user',
      isVerified: json['is_verified'] as bool? ?? false,
      isActive: json['is_active'] as bool? ?? true,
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
      'is_active': isActive,
    };
  }
}
