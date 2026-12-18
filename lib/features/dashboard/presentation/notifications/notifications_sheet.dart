import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/friendly_error_message.dart';
import '../../../kanban/data/kanban_providers.dart';
import '../../../kanban/domain/kanban_task.dart';
import 'notification_tiles.dart';

class NotificationsAction extends ConsumerWidget {
  const NotificationsAction({
    super.key,
    required this.onOpenChat,
    required this.onOpenTask,
    required this.onOpenInvites,
  });

  final ValueChanged<String> onOpenChat;
  final void Function(String boardId, KanbanTask task) onOpenTask;
  final VoidCallback onOpenInvites;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider).value ?? const [];
    final pendingInvites =
        ref.watch(pendingBoardInvitesProvider).value ??
        const <KanbanPendingBoardInvite>[];
    final notifiedInviteIds =
        notifications
            .where((notification) => notification.notificationType == 'invite')
            .map(inviteIdFromNotification)
            .whereType<String>()
            .toSet();
    final count =
        notifications.length +
        pendingInvites
            .where((invite) => !notifiedInviteIds.contains(invite.id))
            .length;

    return IconButton(
      tooltip: 'Notifications',
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_none_rounded),
          if (count > 0)
            Positioned(
              right: -8,
              top: -8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.error,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(
                  dimension: 18,
                  child: Center(
                    child: Text(
                      count > 9 ? '9+' : '$count',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onError,
                        fontWeight: FontWeight.w600,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      onPressed:
          () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            backgroundColor: Theme.of(context).colorScheme.surface,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
            ),
            builder:
                (_) => _NotificationsSheet(
                  onOpenChat: onOpenChat,
                  onOpenTask: onOpenTask,
                  onOpenInvites: onOpenInvites,
                ),
          ),
    );
  }
}

class _NotificationsSheet extends ConsumerStatefulWidget {
  const _NotificationsSheet({
    required this.onOpenChat,
    required this.onOpenTask,
    required this.onOpenInvites,
  });

  final ValueChanged<String> onOpenChat;
  final void Function(String boardId, KanbanTask task) onOpenTask;
  final VoidCallback onOpenInvites;

  @override
  ConsumerState<_NotificationsSheet> createState() =>
      _NotificationsSheetState();
}

class _NotificationsSheetState extends ConsumerState<_NotificationsSheet> {
  final _busyInviteIds = <String>{};

  @override
  Widget build(BuildContext context) {
    final notificationsValue = ref.watch(notificationsProvider);
    final pendingInvitesValue = ref.watch(pendingBoardInvitesProvider);
    final boards = ref.watch(allBoardsProvider).value ?? const [];
    final boardById = {for (final board in boards) board.id: board};

    return SafeArea(
      child: SizedBox(
        height: 420,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Notifications',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: notificationsValue.when(
                  loading:
                      () => const Center(child: CircularProgressIndicator()),
                  error:
                      (error, _) => Center(
                        child: Text(
                          friendlyErrorMessage(
                            error,
                            fallback: 'Could not load notifications.',
                          ),
                        ),
                      ),
                  data: (notifications) {
                    final pendingInvites =
                        pendingInvitesValue.value ??
                        const <KanbanPendingBoardInvite>[];
                    final boardIds =
                        notifications
                            .map((notification) => notification.boardId)
                            .whereType<String>()
                            .toSet();
                    final membersByBoard = {
                      for (final boardId in boardIds)
                        boardId:
                            ref.watch(boardMembersProvider(boardId)).value ??
                            const <KanbanBoardMember>[],
                    };
                    final notifiedInviteIds =
                        notifications
                            .where(
                              (notification) =>
                                  notification.notificationType == 'invite',
                            )
                            .map(inviteIdFromNotification)
                            .whereType<String>()
                            .toSet();
                    final inviteNotifications =
                        pendingInvites
                            .where(
                              (invite) =>
                                  !notifiedInviteIds.contains(invite.id),
                            )
                            .toList();
                    final displayItems = _notificationDisplayItems(
                      notifications,
                    );
                    final itemCount =
                        displayItems.length + inviteNotifications.length;

                    if (itemCount == 0) {
                      return const Center(child: Text('No notifications.'));
                    }

                    return ListView.separated(
                      itemCount: itemCount,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        if (index >= displayItems.length) {
                          final invite =
                              inviteNotifications[index - displayItems.length];
                          return InviteNotificationTile(
                            invite: invite,
                            busy: _busyInviteIds.contains(invite.id),
                            onOpen: () => _openPendingInvite(context),
                            onAccept: () => _acceptInvite(invite),
                            onDecline: () => _declineInvite(invite),
                          );
                        }

                        final item = displayItems[index];
                        if (item is TaskNotificationGroup) {
                          final latest = item.latest;
                          final boardName =
                              boardById[latest.boardId]?.name ?? 'Board';
                          return ListTile(
                            leading: const Icon(Icons.dynamic_feed_rounded),
                            title: Text(
                              _taskGroupTitle(item),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              _taskGroupSubtitle(item, boardName),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => _openTaskNotificationGroup(item),
                          );
                        }

                        final notification = item as KanbanNotification;
                        final boardName =
                            boardById[notification.boardId]?.name ?? 'Board';
                        final actorName = _actorName(
                          notification,
                          membersByBoard[notification.boardId] ??
                              const <KanbanBoardMember>[],
                        );
                        final invite = _pendingInviteForNotification(
                          pendingInvites,
                          notification,
                        );

                        if (invite != null) {
                          return InviteNotificationTile(
                            invite: invite,
                            busy: _busyInviteIds.contains(invite.id),
                            onOpen: () => _openNotification(notification),
                            onAccept: () => _acceptInvite(invite),
                            onDecline: () => _declineInvite(invite),
                          );
                        }

                        return ListTile(
                          leading: Icon(_notificationIcon(notification)),
                          title: Text(
                            _notificationTitle(
                              notification,
                              boardName,
                              actorName,
                            ),
                          ),
                          subtitle: Text(
                            _notificationSubtitle(notification, boardName),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _openNotification(notification),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  KanbanPendingBoardInvite? _pendingInviteForNotification(
    List<KanbanPendingBoardInvite> pendingInvites,
    KanbanNotification notification,
  ) {
    final inviteId = inviteIdFromNotification(notification);
    if (inviteId == null) {
      return null;
    }
    for (final invite in pendingInvites) {
      if (invite.id == inviteId) {
        return invite;
      }
    }
    return null;
  }

  List<Object> _notificationDisplayItems(
    List<KanbanNotification> notifications,
  ) {
    final grouped = <String, List<KanbanNotification>>{};
    for (final notification in notifications) {
      final key = _taskNotificationGroupKey(notification);
      if (key != null) {
        grouped.putIfAbsent(key, () => []).add(notification);
      }
    }

    final emittedGroups = <String>{};
    final items = <Object>[];
    for (final notification in notifications) {
      final key = _taskNotificationGroupKey(notification);
      if (key == null) {
        items.add(notification);
        continue;
      }

      if (emittedGroups.add(key)) {
        final group = grouped[key]!;
        if (group.length == 1) {
          items.add(notification);
        } else {
          items.add(TaskNotificationGroup(group));
        }
      }
    }
    return items;
  }

  String? _taskNotificationGroupKey(KanbanNotification notification) {
    if (!_isTaskNotification(notification)) {
      return null;
    }
    final boardId = notification.boardId;
    final taskId = notification.taskId;
    if (boardId == null || taskId == null) {
      return null;
    }
    return '$boardId:$taskId';
  }

  bool _isTaskNotification(KanbanNotification notification) {
    return switch (notification.notificationType) {
      'task_created' ||
      'task_updated' ||
      'task_moved' ||
      'comment_added' ||
      'mention' => notification.taskId != null,
      _ => false,
    };
  }

  String _taskGroupTitle(TaskNotificationGroup group) {
    final subject = group.subject;
    final label = subject == null || subject.isEmpty ? 'this task' : subject;
    return '${group.count} updates on $label';
  }

  String _taskGroupSubtitle(TaskNotificationGroup group, String boardName) {
    final actors = group.actorNames.take(2).toList();
    final actorText =
        actors.isEmpty
            ? 'Recent activity'
            : actors.length == 1
            ? actors.first
            : '${actors.first}, ${actors.last}';
    final extraActors = group.actorNames.length - actors.length;
    final actorSummary =
        extraActors > 0 ? '$actorText + $extraActors more' : actorText;
    return '$boardName - $actorSummary';
  }

  String? _actorName(
    KanbanNotification notification,
    List<KanbanBoardMember> members,
  ) {
    final actorId = notification.actorId;
    if (actorId == null || actorId.isEmpty) {
      return null;
    }

    for (final member in members) {
      if (member.userId == actorId) {
        return member.displayLabel;
      }
    }

    final metadataName = notification.actorDisplayName?.trim();
    if (metadataName != null && metadataName.isNotEmpty) {
      return metadataName;
    }

    return null;
  }

  String _notificationTitle(
    KanbanNotification notification,
    String boardName,
    String? actorName,
  ) {
    final subject = notification.subject?.trim();
    final actor = actorName ?? 'Someone';
    return switch (notification.notificationType) {
      'chat' => '$actor sent a chat in $boardName',
      'invite' => actorName == null ? 'Board invitation' : '$actor invited you',
      'mention' => '$actor mentioned you',
      'task_created' =>
        subject == null || subject.isEmpty
            ? '$actor created a task'
            : '$actor created $subject',
      'task_updated' =>
        subject == null || subject.isEmpty
            ? '$actor updated a task'
            : '$actor updated $subject',
      'task_moved' =>
        subject == null || subject.isEmpty
            ? '$actor moved a task'
            : '$actor moved $subject',
      'comment_added' =>
        subject == null || subject.isEmpty
            ? '$actor commented'
            : '$actor commented',
      _ => notification.title,
    };
  }

  String _notificationSubtitle(
    KanbanNotification notification,
    String boardName,
  ) {
    final subject = notification.subject?.trim();
    return switch (notification.notificationType) {
      'chat' =>
        subject == null || subject.isEmpty ? 'Open board chat' : subject,
      'mention' =>
        subject == null || subject.isEmpty
            ? boardName
            : '$boardName - $subject',
      'comment_added' =>
        subject == null || subject.isEmpty
            ? boardName
            : '$boardName - $subject',
      'task_created' || 'task_updated' || 'task_moved' => boardName,
      _ =>
        subject == null || subject.isEmpty
            ? boardName
            : '$boardName - $subject',
    };
  }

  IconData _notificationIcon(KanbanNotification notification) {
    return switch (notification.notificationType) {
      'chat' => Icons.forum_rounded,
      'invite' => Icons.person_add_alt_1_rounded,
      'mention' => Icons.alternate_email_rounded,
      'task_created' => Icons.add_task_rounded,
      'task_updated' => Icons.edit_note_rounded,
      'task_moved' => Icons.low_priority_rounded,
      'comment_added' => Icons.comment_rounded,
      _ => Icons.notifications_none_rounded,
    };
  }

  Future<void> _openNotification(KanbanNotification notification) async {
    final navigator = Navigator.of(context);
    final onOpenInvites = widget.onOpenInvites;
    final onOpenChat = widget.onOpenChat;
    final onOpenTask = widget.onOpenTask;
    await ref
        .read(activityRepositoryProvider)
        .markNotificationsRead(
          boardId: notification.boardId,
          taskId: notification.taskId,
          notificationType: notification.notificationType,
        );
    ref.invalidate(notificationsProvider);

    if (!navigator.mounted) {
      return;
    }
    navigator.pop();

    final boardId = notification.boardId;
    if (notification.notificationType == 'invite') {
      _runAfterSheetPop(onOpenInvites);
      return;
    }
    if ((notification.notificationType == 'chat' ||
            (notification.notificationType == 'mention' &&
                notification.taskId == null)) &&
        boardId != null) {
      _runAfterSheetPop(() => onOpenChat(boardId));
      return;
    }
    if (boardId != null && notification.taskId != null) {
      final tasks = await ref.read(taskRepositoryProvider).listTasks(boardId);
      final matches = tasks.where((task) => task.id == notification.taskId);
      if (matches.isNotEmpty) {
        final task = matches.first;
        _runAfterSheetPop(() => onOpenTask(boardId, task));
      }
    }
  }

  Future<void> _openTaskNotificationGroup(TaskNotificationGroup group) async {
    final latest = group.latest;
    final navigator = Navigator.of(context);
    final onOpenTask = widget.onOpenTask;

    await ref
        .read(activityRepositoryProvider)
        .markNotificationsRead(boardId: latest.boardId, taskId: latest.taskId);
    ref.invalidate(notificationsProvider);

    if (!navigator.mounted) {
      return;
    }
    navigator.pop();

    final boardId = latest.boardId;
    final taskId = latest.taskId;
    if (boardId == null || taskId == null) {
      return;
    }

    final tasks = await ref.read(taskRepositoryProvider).listTasks(boardId);
    final matches = tasks.where((task) => task.id == taskId);
    if (matches.isNotEmpty) {
      final task = matches.first;
      _runAfterSheetPop(() => onOpenTask(boardId, task));
    }
  }

  Future<void> _openPendingInvite(BuildContext context) async {
    final navigator = Navigator.of(context);
    await ref
        .read(activityRepositoryProvider)
        .markNotificationsRead(notificationType: 'invite');
    ref.invalidate(notificationsProvider);

    if (!navigator.mounted) {
      return;
    }
    navigator.pop();
    final onOpenInvites = widget.onOpenInvites;
    _runAfterSheetPop(onOpenInvites);
  }

  void _runAfterSheetPop(VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      action();
    });
  }

  Future<void> _acceptInvite(KanbanPendingBoardInvite invite) async {
    if (_busyInviteIds.contains(invite.id)) {
      return;
    }

    setState(() => _busyInviteIds.add(invite.id));
    final messenger = ScaffoldMessenger.of(context);
    try {
      final boardId = await ref
          .read(boardMembershipRepositoryProvider)
          .acceptBoardInvite(invite.id);
      await ref
          .read(activityRepositoryProvider)
          .markNotificationsRead(notificationType: 'invite');
      ref.read(selectedBoardIdProvider.notifier).state = boardId;
      invalidateKanban(ref, boardId: boardId);
      invalidateBoardCollaboration(ref, boardId);
      ref.invalidate(pendingBoardInvitesProvider);
      ref.invalidate(notificationsProvider);

      if (!mounted) {
        return;
      }
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(content: Text('Joined ${invite.boardName}.')),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              error,
              fallback: 'Could not accept that invitation.',
            ),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _busyInviteIds.remove(invite.id));
      }
    }
  }

  Future<void> _declineInvite(KanbanPendingBoardInvite invite) async {
    if (_busyInviteIds.contains(invite.id)) {
      return;
    }

    setState(() => _busyInviteIds.add(invite.id));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(boardMembershipRepositoryProvider)
          .declineBoardInvite(invite.id);
      await ref
          .read(activityRepositoryProvider)
          .markNotificationsRead(notificationType: 'invite');
      ref.invalidate(pendingBoardInvitesProvider);
      ref.invalidate(notificationsProvider);

      if (!mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(content: Text('Declined ${invite.boardName}.')),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              error,
              fallback: 'Could not decline that invitation.',
            ),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _busyInviteIds.remove(invite.id));
      }
    }
  }
}
