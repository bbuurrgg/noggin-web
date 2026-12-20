import 'dart:convert';

import 'package:crane_task/features/kanban/presentation/kanban_board.dart';
import 'package:crane_task/features/kanban/presentation/task_editor_sheet.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_kanban_repository.dart';
import 'image_upload_test.dart' show pngBytes;

/// Drops [files] onto the first drop zone on screen, as the desktop would.
Future<void> dropFiles(WidgetTester tester, List<DropItem> files) async {
  final target = tester.widget<DropTarget>(find.byType(DropTarget).first);
  target.onDragEntered?.call(
    DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero),
  );
  await tester.pump();
  expect(find.text('Drop images to attach'), findsOne);
  target.onDragDone?.call(
    DropDoneDetails(
      files: files,
      localPosition: Offset.zero,
      globalPosition: Offset.zero,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('dropping images on an item', () {
    testWidgets('details: images are uploaded and other files refused', (
      tester,
    ) async {
      final task = buildTestTask();
      final repository = FakeKanbanRepository(tasks: [task]);
      await pumpTestApp(
        tester,
        TaskDetailsSheet(task: task, canEdit: true, onEdit: () {}),
        repository: repository,
      );

      await dropFiles(tester, [
        DropItemFile.fromData(pngBytes, name: 'shot.png', path: 'shot.png'),
        DropItemFile.fromData(
          utf8.encode('hello'),
          name: 'notes.png',
          path: 'notes.png',
        ),
      ]);

      expect(repository.calls, contains('upload:shot.png:image/png'));
      expect(repository.calls, isNot(contains(startsWith('upload:notes'))));
      expect(
        repository.calls,
        contains('attach:task-1:https://files.test/shot.png'),
      );
      expect(
        find.text('"notes.png" is not a PNG, JPEG, GIF or WebP image.'),
        findsOne,
      );
      expect(find.text('Drop images to attach'), findsNothing);
    });

    testWidgets('details: viewers cannot drop images', (tester) async {
      final task = buildTestTask();
      await pumpTestApp(
        tester,
        TaskDetailsSheet(task: task, canEdit: false, onEdit: () {}),
        repository: FakeKanbanRepository(tasks: [task]),
      );

      final target = tester.widget<DropTarget>(find.byType(DropTarget));
      expect(target.enable, isFalse);
    });

    testWidgets('editor: a dropped image is attached to the item', (
      tester,
    ) async {
      final task = buildTestTask();
      final repository = FakeKanbanRepository(tasks: [task]);
      await pumpTestApp(
        tester,
        TaskEditorSheet(boardId: 'board-1', initialStatus: 'To Do', task: task),
        repository: repository,
      );

      await dropFiles(tester, [
        DropItemFile.fromData(
          pngBytes,
          name: 'diagram.heic',
          path: 'diagram.heic',
        ),
      ]);

      // The name follows the content, so the stored file is a .png.
      expect(repository.calls, contains('upload:diagram.png:image/png'));
      expect(
        repository.calls,
        contains('attach:task-1:https://files.test/diagram.png'),
      );
    });
  });
}
