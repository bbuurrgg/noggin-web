/// The signed-in user's public profile (row in `user_profiles`).
class UserProfile {
  const UserProfile({
    required this.userId,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.isSuperAdmin = false,
    this.systemRole = 'member',
  });

  final String userId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final bool isSuperAdmin;
  final String systemRole;

  bool get isElevatedAdmin =>
      isSuperAdmin || systemRole == 'super_admin' || systemRole == 'admin';

  factory UserProfile.fromRow(Map<String, dynamic> row) {
    final role = (row['system_role'] as String? ?? 'member').toLowerCase();
    final isSuper = (row['is_super_admin'] as bool?) ?? (role == 'super_admin');
    return UserProfile(
      userId: row['user_id'] as String,
      username: row['username'] as String? ?? '',
      displayName: row['display_name'] as String? ?? '',
      avatarUrl: row['avatar_url'] as String?,
      isSuperAdmin: isSuper,
      systemRole: role,
    );
  }
}
