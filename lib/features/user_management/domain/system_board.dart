class SystemBoard {
  const SystemBoard({
    required this.id,
    required this.name,
    required this.boardType,
    required this.ownerId,
    required this.ownerEmail,
    required this.ownerDisplayName,
    required this.ownerUsername,
    required this.createdAt,
    required this.updatedAt,
    this.memberCount = 1,
    this.taskCount = 0,
  });

  final String id;
  final String name;
  final String boardType;
  final String ownerId;
  final String ownerEmail;
  final String ownerDisplayName;
  final String ownerUsername;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int memberCount;
  final int taskCount;

  bool get isProject => boardType == 'project';
  bool get isList => boardType == 'list';

  String get typeLabel => isProject ? 'Project' : 'List';

  String get ownerHandle =>
      ownerUsername.isNotEmpty ? '@$ownerUsername' : ownerEmail;

  String get ownerDisplayTitle =>
      ownerDisplayName.isNotEmpty ? ownerDisplayName : ownerEmail;

  String get ownerLabel =>
      ownerDisplayName.isNotEmpty && ownerEmail.isNotEmpty
          ? '$ownerDisplayName ($ownerEmail)'
          : (ownerDisplayName.isNotEmpty ? ownerDisplayName : ownerEmail);

  factory SystemBoard.fromMap(Map<String, dynamic> map) {
    final createdAtRaw = map['created_at'];
    final createdAt =
        createdAtRaw is String
            ? DateTime.tryParse(createdAtRaw) ?? DateTime.now()
            : createdAtRaw is DateTime
            ? createdAtRaw
            : DateTime.now();

    final updatedAtRaw = map['updated_at'];
    final updatedAt =
        updatedAtRaw is String
            ? DateTime.tryParse(updatedAtRaw) ?? DateTime.now()
            : updatedAtRaw is DateTime
            ? updatedAtRaw
            : DateTime.now();

    final memberCountRaw = map['member_count'];
    final memberCount =
        memberCountRaw is int
            ? memberCountRaw
            : memberCountRaw is num
            ? memberCountRaw.toInt()
            : int.tryParse(memberCountRaw?.toString() ?? '1') ?? 1;

    final taskCountRaw = map['task_count'];
    final taskCount =
        taskCountRaw is int
            ? taskCountRaw
            : taskCountRaw is num
            ? taskCountRaw.toInt()
            : int.tryParse(taskCountRaw?.toString() ?? '0') ?? 0;

    return SystemBoard(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? 'Untitled',
      boardType: (map['board_type'] as String? ?? 'project').toLowerCase(),
      ownerId: map['owner_id'] as String? ?? '',
      ownerEmail: map['owner_email'] as String? ?? '',
      ownerDisplayName: map['owner_display_name'] as String? ?? '',
      ownerUsername: map['owner_username'] as String? ?? '',
      createdAt: createdAt,
      updatedAt: updatedAt,
      memberCount: memberCount,
      taskCount: taskCount,
    );
  }

  SystemBoard copyWith({
    String? id,
    String? name,
    String? boardType,
    String? ownerId,
    String? ownerEmail,
    String? ownerDisplayName,
    String? ownerUsername,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? memberCount,
    int? taskCount,
  }) {
    return SystemBoard(
      id: id ?? this.id,
      name: name ?? this.name,
      boardType: boardType ?? this.boardType,
      ownerId: ownerId ?? this.ownerId,
      ownerEmail: ownerEmail ?? this.ownerEmail,
      ownerDisplayName: ownerDisplayName ?? this.ownerDisplayName,
      ownerUsername: ownerUsername ?? this.ownerUsername,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      memberCount: memberCount ?? this.memberCount,
      taskCount: taskCount ?? this.taskCount,
    );
  }
}
