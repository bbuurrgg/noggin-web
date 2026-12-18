import 'package:crane_task/features/user_management/domain/system_board.dart';
import 'package:crane_task/features/user_management/domain/system_user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SystemUser', () {
    test('parses json map cleanly with super_admin role and defaults', () {
      final user = SystemUser.fromMap({
        'user_id': 'u-123',
        'email': 'admin@crane.internal',
        'username': 'chief_admin',
        'display_name': 'Chief Admin',
        'avatar_url': 'https://example.com/avatar.png',
        'is_super_admin': true,
        'system_role': 'super_admin',
        'created_at': '2026-01-15T08:00:00Z',
        'board_count': 5,
      });

      expect(user.userId, 'u-123');
      expect(user.email, 'admin@crane.internal');
      expect(user.username, 'chief_admin');
      expect(user.displayName, 'Chief Admin');
      expect(user.avatarUrl, 'https://example.com/avatar.png');
      expect(user.isSuperAdmin, isTrue);
      expect(user.isElevatedAdmin, isTrue);
      expect(user.effectiveRoleLabel, 'Super Admin');
      expect(user.boardCount, 5);
      expect(user.handle, '@chief_admin');
      expect(user.initials, 'CA');
    });

    test('defaults regular member gracefully', () {
      final user = SystemUser.fromMap({
        'user_id': 'u-456',
        'email': 'jane@example.com',
        'username': 'jane',
        'display_name': 'Jane',
        'board_count': 0,
      });

      expect(user.userId, 'u-456');
      expect(user.isSuperAdmin, isFalse);
      expect(user.isElevatedAdmin, isFalse);
      expect(user.effectiveRoleLabel, 'Member');
      expect(user.initials, 'J');
    });

    test('supports admin role without full super_admin', () {
      final user = SystemUser.fromMap({
        'user_id': 'u-789',
        'email': 'mod@example.com',
        'username': 'moderator',
        'display_name': 'Board Moderator',
        'system_role': 'admin',
        'is_super_admin': false,
      });

      expect(user.isSuperAdmin, isFalse);
      expect(user.isElevatedAdmin, isTrue);
      expect(user.effectiveRoleLabel, 'Admin');
    });

    test('copyWith modifies fields properly', () {
      final user = SystemUser(
        userId: '1',
        email: 'test@example.com',
        username: 'test',
        displayName: 'Test User',
        createdAt: DateTime(2026, 1, 1),
      );

      final promoted = user.copyWith(
        isSuperAdmin: true,
        systemRole: 'super_admin',
      );

      expect(promoted.isSuperAdmin, isTrue);
      expect(promoted.effectiveRoleLabel, 'Super Admin');
      expect(promoted.userId, '1');
    });
  });

  group('SystemBoard', () {
    test('parses project board correctly from map', () {
      final board = SystemBoard.fromMap({
        'id': 'b-100',
        'name': 'Alpha Mobile App',
        'board_type': 'project',
        'owner_id': 'u-1',
        'owner_email': 'alice@example.com',
        'owner_display_name': 'Alice Smith',
        'owner_username': 'alice',
        'created_at': '2026-02-01T10:00:00Z',
        'updated_at': '2026-02-02T12:00:00Z',
        'member_count': 4,
        'task_count': 18,
      });

      expect(board.id, 'b-100');
      expect(board.name, 'Alpha Mobile App');
      expect(board.boardType, 'project');
      expect(board.isProject, isTrue);
      expect(board.isList, isFalse);
      expect(board.typeLabel, 'Project');
      expect(board.ownerEmail, 'alice@example.com');
      expect(board.ownerDisplayName, 'Alice Smith');
      expect(board.ownerLabel, 'Alice Smith (alice@example.com)');
      expect(board.memberCount, 4);
      expect(board.taskCount, 18);
    });

    test('parses list board correctly from map', () {
      final board = SystemBoard.fromMap({
        'id': 'b-200',
        'name': 'Weekly Groceries & Supplies',
        'board_type': 'list',
        'owner_id': 'u-2',
        'owner_email': 'bob@example.com',
        'created_at': '2026-02-05T08:30:00Z',
        'member_count': 1,
        'task_count': 9,
      });

      expect(board.id, 'b-200');
      expect(board.isProject, isFalse);
      expect(board.isList, isTrue);
      expect(board.typeLabel, 'List');
      expect(board.ownerLabel, 'bob@example.com');
    });

    test('copyWith updates properties', () {
      final board = SystemBoard(
        id: 'b-300',
        name: 'Sprint 1',
        boardType: 'project',
        ownerId: 'u-3',
        ownerEmail: 'carol@example.com',
        ownerDisplayName: 'Carol',
        ownerUsername: 'carol',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 2),
      );

      final updated = board.copyWith(name: 'Sprint 1 (Renamed)', taskCount: 25);

      expect(updated.name, 'Sprint 1 (Renamed)');
      expect(updated.taskCount, 25);
      expect(updated.id, 'b-300');
    });
  });
}
