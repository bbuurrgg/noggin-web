class SystemUser {
  const SystemUser({
    required this.userId,
    required this.email,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.isSuperAdmin = false,
    this.systemRole = 'member',
    required this.createdAt,
    this.boardCount = 0,
  });

  final String userId;
  final String email;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final bool isSuperAdmin;
  final String systemRole;
  final DateTime createdAt;
  final int boardCount;

  bool get isElevatedAdmin =>
      isSuperAdmin || systemRole == 'super_admin' || systemRole == 'admin';

  String get effectiveRoleLabel {
    if (isSuperAdmin || systemRole == 'super_admin') {
      return 'Super Admin';
    }
    if (systemRole == 'admin') {
      return 'Admin';
    }
    return 'Member';
  }

  String get displayTitle =>
      displayName.trim().isNotEmpty ? displayName.trim() : email;

  String get handle =>
      username.trim().isNotEmpty ? '@${username.trim()}' : email;

  String get initials {
    final title = displayTitle;
    if (title.isEmpty) return 'U';
    final parts = title.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return title.substring(0, 1).toUpperCase();
  }

  factory SystemUser.fromMap(Map<String, dynamic> map) {
    final role = (map['system_role'] as String? ?? 'member').toLowerCase();
    final isSuper = (map['is_super_admin'] as bool?) ?? (role == 'super_admin');
    final createdAtRaw = map['created_at'];
    final createdAt =
        createdAtRaw is String
            ? DateTime.tryParse(createdAtRaw) ?? DateTime.now()
            : createdAtRaw is DateTime
            ? createdAtRaw
            : DateTime.now();

    final boardCountRaw = map['board_count'];
    final boardCount =
        boardCountRaw is int
            ? boardCountRaw
            : boardCountRaw is num
            ? boardCountRaw.toInt()
            : int.tryParse(boardCountRaw?.toString() ?? '0') ?? 0;

    return SystemUser(
      userId: map['user_id'] as String? ?? '',
      email: map['email'] as String? ?? '',
      username: map['username'] as String? ?? '',
      displayName: map['display_name'] as String? ?? '',
      avatarUrl: map['avatar_url'] as String?,
      isSuperAdmin: isSuper,
      systemRole: role,
      createdAt: createdAt,
      boardCount: boardCount,
    );
  }

  SystemUser copyWith({
    String? userId,
    String? email,
    String? username,
    String? displayName,
    String? avatarUrl,
    bool? isSuperAdmin,
    String? systemRole,
    DateTime? createdAt,
    int? boardCount,
  }) {
    return SystemUser(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isSuperAdmin: isSuperAdmin ?? this.isSuperAdmin,
      systemRole: systemRole ?? this.systemRole,
      createdAt: createdAt ?? this.createdAt,
      boardCount: boardCount ?? this.boardCount,
    );
  }
}
