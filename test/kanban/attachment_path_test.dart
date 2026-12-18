import 'package:crane_task/features/kanban/data/supabase/supabase_task_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = 'https://example.supabase.co/storage/v1/object';

  test('reads the path from public, authenticated and signed URLs', () {
    for (final form in ['public', 'authenticated', 'sign']) {
      expect(
        SupabaseTaskRepository.attachmentPath(
          '$base/$form/task-attachments/board/task/file.png?token=abc',
        ),
        'board/task/file.png',
        reason: form,
      );
    }
  });

  test('ignores other buckets and outside links', () {
    expect(
      SupabaseTaskRepository.attachmentPath('$base/public/avatars/u/a.png'),
      isNull,
    );
    expect(
      SupabaseTaskRepository.attachmentPath(
        'https://cdn.example.com/task-attachments/a.png',
      ),
      isNull,
    );
    expect(
      SupabaseTaskRepository.attachmentPath('$base/public/task-attachments/'),
      isNull,
    );
  });
}
