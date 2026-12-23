import 'kanban_task.dart';

// When an item is done is decided by the database: each board has one done
// stage (stages.is_done), and whether a story or epic is ready to resolve
// comes from TaskRepository.listItemsReadyToResolve. These helpers only read
// what the database marked; they never guess from stage names.

/// The board's done stage, or null while the stages are loading.
KanbanStage? doneStageOf(Iterable<KanbanStage> stages) {
  for (final stage in stages) {
    if (stage.isDone) return stage;
  }
  return null;
}

/// Whether [task] is in its board's done stage. [stages] may hold the stages
/// of several boards.
bool isTaskDone(KanbanTask task, Iterable<KanbanStage> stages) {
  final stageId = task.stageId;
  if (stageId == null) return false;
  return stages.any((stage) => stage.isDone && stage.id == stageId);
}
