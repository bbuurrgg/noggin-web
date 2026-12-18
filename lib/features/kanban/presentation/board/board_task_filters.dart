import '../../domain/kanban_task.dart';

const unassignedAssigneeFilter = '__unassigned__';
const noEpicFilter = '__no_epic__';

bool matchesEpicFilter(
  KanbanTask task,
  String? filter,
  List<KanbanTask> allBoardTasks,
) {
  if (filter == null) {
    return true;
  }
  if (filter == noEpicFilter) {
    if (task.isEpic) return false;
    if (task.isStory) {
      return task.parentTaskId == null || task.parentTaskId!.isEmpty;
    }
    if (task.parentTaskId == null || task.parentTaskId!.isEmpty) {
      return true;
    }
    for (final candidate in allBoardTasks) {
      if (candidate.id == task.parentTaskId) {
        return candidate.parentTaskId == null ||
            candidate.parentTaskId!.isEmpty;
      }
    }
    return true;
  }
  if (task.id == filter) {
    return true;
  }
  if (task.isStory) {
    return task.parentTaskId == filter;
  }
  if (task.isTask) {
    if (task.parentTaskId == null || task.parentTaskId!.isEmpty) {
      return false;
    }
    for (final candidate in allBoardTasks) {
      if (candidate.id == task.parentTaskId) {
        return candidate.parentTaskId == filter;
      }
    }
  }
  return false;
}

bool matchesKanbanTaskSearch(KanbanTask task, String? query) {
  if (query == null) return true;
  final clean = query.trim().toLowerCase();
  if (clean.isEmpty) return true;

  // Direct item number match (handles "12", "#12", "task 12", "story 12", "item #12", "card 12")
  final itemNumMatch = RegExp(
    r'^(?:item|card|task|story)?\s*#?(\d+)$',
  ).firstMatch(clean);
  if (itemNumMatch != null) {
    final parsedNum = int.tryParse(itemNumMatch.group(1)!);
    if (parsedNum != null && task.itemNumber == parsedNum) {
      return true;
    }
  }

  // Token-based matching: each token must match at least one attribute of the task
  final tokens =
      clean.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  if (tokens.isEmpty) return true;

  for (final token in tokens) {
    final tokenStripped =
        token.startsWith('#') ? token.substring(1).trim() : token;

    final matchesItemNum =
        task.itemNumber != null &&
        (token == task.itemNumber.toString() ||
            token == '#${task.itemNumber}' ||
            (tokenStripped.isNotEmpty &&
                tokenStripped == task.itemNumber.toString()) ||
            task.itemNumber.toString().contains(tokenStripped));

    final matchesTitle = task.title.toLowerCase().contains(token);

    final matchesDesc =
        task.description?.toLowerCase().contains(token) ?? false;

    final matchesTags = task.tags.any(
      (tag) => tag.toLowerCase().contains(token),
    );

    final matchesStatus = task.status.toLowerCase().contains(token);

    final matchesPriority = TaskPriority.label(
      task.priority,
    ).toLowerCase().contains(token);

    final matchesItemType =
        task.itemType.toLowerCase().contains(token) ||
        KanbanItemType.label(task.itemType).toLowerCase().contains(token);

    final matchesAcceptanceCriteria = task.acceptanceCriteria.any(
      (criterion) => criterion.text.toLowerCase().contains(token),
    );

    if (!matchesItemNum &&
        !matchesTitle &&
        !matchesDesc &&
        !matchesTags &&
        !matchesStatus &&
        !matchesPriority &&
        !matchesItemType &&
        !matchesAcceptanceCriteria) {
      return false;
    }
  }

  return true;
}
