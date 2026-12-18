import '../domain/kanban_task.dart';

String findDoneStageName(List<KanbanStage> stages) {
  for (final s in stages) {
    if (s.name.trim().toLowerCase() == 'done') {
      return s.name;
    }
  }
  for (final s in stages) {
    final lower = s.name.trim().toLowerCase();
    if (lower.contains('done') ||
        lower.contains('complete') ||
        lower.contains('closed')) {
      return s.name;
    }
  }
  return stages.isNotEmpty ? stages.last.name : 'Done';
}

bool isStoryReadyToResolve(KanbanTask story, List<KanbanTask> allBoardTasks) {
  if (!story.isStory || story.status.trim().toLowerCase() == 'done') {
    return false;
  }

  final hasCriteria = story.acceptanceCriteria.isNotEmpty;
  final allCriteriaDone =
      hasCriteria && story.acceptanceCriteria.every((c) => c.isCompleted);

  final childTasks =
      allBoardTasks.where((t) => t.parentTaskId == story.id).toList();
  final hasChildTasks = childTasks.isNotEmpty;
  final allChildTasksDone =
      hasChildTasks &&
      childTasks.every((t) => t.status.trim().toLowerCase() == 'done');

  if (!hasCriteria && !hasChildTasks) {
    return false;
  }
  if (hasCriteria && !allCriteriaDone) {
    return false;
  }
  if (hasChildTasks && !allChildTasksDone) {
    return false;
  }
  return true;
}

bool isEpicReadyToResolve(KanbanTask epic, List<KanbanTask> allBoardTasks) {
  if (!epic.isEpic || epic.status.trim().toLowerCase() == 'done') {
    return false;
  }

  final childStories =
      allBoardTasks
          .where((t) => t.parentTaskId == epic.id && t.isStory)
          .toList();
  if (childStories.isEmpty) {
    return false;
  }
  return childStories.every((s) => s.status.trim().toLowerCase() == 'done');
}

bool willTaskCompletionFinishStory({
  required KanbanTask completedTask,
  required KanbanTask parentStory,
  required List<KanbanTask> allBoardTasks,
}) {
  if (parentStory.status.trim().toLowerCase() == 'done') {
    return false;
  }

  final hasCriteria = parentStory.acceptanceCriteria.isNotEmpty;
  final allCriteriaDone =
      parentStory.acceptanceCriteria.isEmpty ||
      parentStory.acceptanceCriteria.every((c) => c.isCompleted);
  if (hasCriteria && !allCriteriaDone) {
    return false;
  }

  final siblings =
      allBoardTasks.where((t) => t.parentTaskId == parentStory.id).toList();
  if (siblings.isEmpty) {
    return hasCriteria && allCriteriaDone;
  }

  final allTasksWillBeDone = siblings.every(
    (t) => t.id == completedTask.id || t.status.trim().toLowerCase() == 'done',
  );
  return allTasksWillBeDone;
}

bool willStoryCompletionFinishEpic({
  required KanbanTask completedStory,
  required KanbanTask parentEpic,
  required List<KanbanTask> allBoardTasks,
}) {
  if (parentEpic.status.trim().toLowerCase() == 'done') {
    return false;
  }

  final childStories =
      allBoardTasks
          .where((t) => t.parentTaskId == parentEpic.id && t.isStory)
          .toList();
  if (childStories.isEmpty) {
    return false;
  }

  return childStories.every(
    (s) => s.id == completedStory.id || s.status.trim().toLowerCase() == 'done',
  );
}
