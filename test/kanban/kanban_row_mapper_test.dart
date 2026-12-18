import 'package:crane_task/features/kanban/data/supabase/kanban_row_mapper.dart';
import 'package:crane_task/features/kanban/domain/kanban_task.dart';
import 'package:crane_task/features/kanban/domain/name_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _taskRow([Map<String, dynamic> overrides = const {}]) => {
  'id': 't1',
  'board_id': 'b1',
  'item_number': 12,
  'item_type': 'story',
  'title': 'Sign in with Google',
  'description': null,
  'status': 'Doing',
  'stage_id': 's2',
  'priority': 'high',
  'sort_order': 3,
  'created_at': '2026-12-01T10:00:00Z',
  'updated_at': '2026-12-02T10:00:00Z',
  'assignee_id': 'u1',
  'parent_task_id': 'e1',
  'story_points': 5,
  'acceptance_criteria': [
    {'id': 'a1', 'text': 'Works on web', 'is_completed': true},
    {'id': 'a2', 'text': '', 'is_completed': false},
  ],
  'due_at': '2026-12-20T00:00:00Z',
  'attachment_urls': ['https://example.com/a.png'],
  'task_tags': ['auth', 'web'],
  ...overrides,
};

void main() {
  group('KanbanRowMapper.task', () {
    test('maps every column', () {
      final task = KanbanRowMapper.task(_taskRow());

      expect(task.itemNumber, 12);
      expect(task.status, 'Doing');
      expect(task.stageId, 's2');
      expect(task.itemType, KanbanItemType.story);
      expect(task.priority, TaskPriority.high);
      expect(task.parentTaskId, 'e1');
      expect(task.storyPoints, 5);
      expect(task.dueAt, DateTime.utc(2026, 12, 20));
      expect(task.attachmentUrls, ['https://example.com/a.png']);
      expect(task.tags, ['auth', 'web']);
    });

    test('drops acceptance criteria without text', () {
      final task = KanbanRowMapper.task(_taskRow());

      expect(task.acceptanceCriteria.map((c) => c.text), ['Works on web']);
      expect(task.acceptanceCriteria.single.isCompleted, isTrue);
    });

    test('falls back to safe defaults for missing or unknown values', () {
      final task = KanbanRowMapper.task(
        _taskRow({
          'item_type': 'unknown',
          'priority': null,
          'story_points': null,
          'acceptance_criteria': 'not a list',
          'task_tags': null,
          'due_at': null,
        }),
      );

      expect(task.itemType, KanbanItemType.defaultValue);
      expect(task.priority, TaskPriority.defaultValue);
      expect(task.storyPoints, isNull);
      expect(task.acceptanceCriteria, isEmpty);
      expect(task.tags, isEmpty);
      expect(task.dueAt, isNull);
    });
  });

  test('KanbanRowMapper.board treats anything but "list" as a project', () {
    final row = {
      'id': 'b1',
      'name': 'Launch',
      'board_type': 'something-else',
      'created_at': '2026-12-01T10:00:00Z',
      'updated_at': '2026-12-01T10:00:00Z',
    };

    expect(KanbanRowMapper.board(row).isProject, isTrue);
    expect(
      KanbanRowMapper.board({...row, 'board_type': 'list'}).isList,
      isTrue,
    );
  });

  test('KanbanRowMapper.notification reads the actor name from metadata', () {
    final notification = KanbanRowMapper.notification({
      'id': 'n1',
      'recipient_id': 'u1',
      'notification_type': 'mention',
      'source_key': 'k',
      'created_at': '2026-12-01T10:00:00Z',
      'metadata': {'actor_email': 'ana@example.com'},
    });

    expect(notification.actorDisplayName, 'ana@example.com');
  });

  group('NameFormatter', () {
    test('trims and collapses whitespace', () {
      expect(
        const NameFormatter(sentenceCase: false).format('  Release   notes '),
        'Release notes',
      );
    });

    test('applies sentence case when enabled', () {
      expect(
        const NameFormatter(sentenceCase: true).format('fix LOGIN redirect'),
        'Fix login redirect',
      );
    });
  });
}
