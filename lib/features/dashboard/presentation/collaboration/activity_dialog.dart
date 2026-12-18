import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/friendly_error_message.dart';
import '../../../kanban/data/kanban_providers.dart';
import '../../../kanban/domain/kanban_task.dart';

class ActivityDialog extends ConsumerStatefulWidget {
  const ActivityDialog({super.key, required this.boardId});

  final String boardId;

  @override
  ConsumerState<ActivityDialog> createState() => _ActivityDialogState();
}

class _ActivityDialogState extends ConsumerState<ActivityDialog> {
  static const _activityPageSize = 50;

  final _scrollController = ScrollController();
  final List<KanbanActivityEvent> _olderEvents = [];
  bool _loadingOlder = false;
  bool _hasOlderEvents = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_maybeLoadOlderActivity);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_maybeLoadOlderActivity);
    _scrollController.dispose();
    super.dispose();
  }

  void _maybeLoadOlderActivity() {
    if (!_scrollController.hasClients ||
        _scrollController.position.extentAfter > 120) {
      return;
    }
    _loadOlderActivity();
  }

  Future<void> _loadOlderActivity() async {
    if (_loadingOlder || !_hasOlderEvents) {
      return;
    }

    final liveEvents =
        ref.read(boardActivityProvider(widget.boardId)).valueOrNull ??
        const <KanbanActivityEvent>[];
    final allEvents = _mergeActivity(liveEvents);
    if (allEvents.isEmpty) {
      return;
    }

    setState(() => _loadingOlder = true);
    try {
      final older = await ref
          .read(activityRepositoryProvider)
          .listBoardActivity(
            boardId: widget.boardId,
            before: allEvents.last.createdAt,
            limit: _activityPageSize,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _olderEvents.addAll(older);
        _hasOlderEvents = older.length >= _activityPageSize;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              error,
              fallback: 'Could not load older activity.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _loadingOlder = false);
      }
    }
  }

  List<KanbanActivityEvent> _mergeActivity(
    List<KanbanActivityEvent> liveEvents,
  ) {
    final byId = <String, KanbanActivityEvent>{
      for (final event in liveEvents) event.id: event,
      for (final event in _olderEvents) event.id: event,
    };
    return byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Widget build(BuildContext context) {
    final activityValue = ref.watch(boardActivityProvider(widget.boardId));
    final members = ref.watch(boardMembersProvider(widget.boardId)).value ?? [];
    final memberById = {for (final member in members) member.userId: member};

    return AlertDialog(
      title: const Text('Board activity'),
      content: SizedBox(
        width: 460,
        height: 420,
        child: activityValue.when(
          loading:
              () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
          error:
              (error, _) => Text(
                friendlyErrorMessage(
                  error,
                  fallback: 'Could not load activity.',
                ),
              ),
          data: (liveEvents) {
            final events = _mergeActivity(liveEvents);
            if (events.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No activity yet.'),
              );
            }

            return ListView.separated(
              controller: _scrollController,
              shrinkWrap: true,
              itemCount: events.length + 1,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                if (index == events.length) {
                  if (!_hasOlderEvents && !_loadingOlder) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Center(
                      child: TextButton.icon(
                        onPressed: _loadingOlder ? null : _loadOlderActivity,
                        icon:
                            _loadingOlder
                                ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                                : const Icon(Icons.history_rounded),
                        label: Text(
                          _loadingOlder
                              ? 'Loading older activity'
                              : 'Load older activity',
                        ),
                      ),
                    ),
                  );
                }
                final event = events[index];
                final actorName =
                    memberById[event.actorId]?.displayLabel ??
                    event.actorEmail ??
                    'Someone';
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_activityIcon(event.eventType)),
                  title: Text(_activityText(event, actorName)),
                  subtitle: Text(_formatActivityTime(event.createdAt)),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  IconData _activityIcon(String type) {
    return switch (type) {
      'task_created' => Icons.add_task_rounded,
      'task_moved' => Icons.drive_file_move_rounded,
      'task_assigned' => Icons.assignment_ind_rounded,
      'task_updated' => Icons.edit_rounded,
      'task_deleted' => Icons.delete_outline_rounded,
      'task_commented' => Icons.chat_bubble_outline_rounded,
      _ => Icons.bolt_rounded,
    };
  }

  String _activityText(KanbanActivityEvent event, String actorName) {
    final subject = event.subject == null ? 'task' : '"${event.subject}"';
    return switch (event.eventType) {
      'task_created' => '$actorName created $subject',
      'task_moved' => '$actorName moved $subject',
      'task_assigned' => '$actorName assigned $subject',
      'task_updated' => '$actorName updated $subject',
      'task_deleted' => '$actorName deleted $subject',
      'task_commented' => '$actorName commented on $subject',
      'comment_added' => '$actorName commented on $subject',
      _ => '$actorName ${event.subject ?? event.eventType}',
    };
  }

  String _formatActivityTime(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.month}/${local.day}/${local.year} $hour:$minute';
  }
}
