import 'package:flutter/material.dart';

import '../../../kanban/domain/kanban_task.dart';

class InviteNotificationTile extends StatelessWidget {
  const InviteNotificationTile({
    super.key,
    required this.invite,
    required this.busy,
    required this.onOpen,
    required this.onAccept,
    required this.onDecline,
  });

  final KanbanPendingBoardInvite invite;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final inviter = invite.inviterEmail?.trim();
    return ListTile(
      leading: const Icon(Icons.person_add_alt_1_rounded),
      title: Text(
        inviter == null || inviter.isEmpty
            ? 'Invitation to ${invite.boardName}'
            : '$inviter invited you to ${invite.boardName}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${roleName(invite.role)} access',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing:
          busy
              ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
              : SizedBox(
                width: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Decline invite',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: onDecline,
                    ),
                    IconButton.filled(
                      tooltip: 'Accept invite',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.check_rounded),
                      onPressed: onAccept,
                    ),
                  ],
                ),
              ),
      onTap: onOpen,
    );
  }
}

class TaskNotificationGroup {
  TaskNotificationGroup(List<KanbanNotification> notifications)
    : notifications = List.unmodifiable(notifications);

  final List<KanbanNotification> notifications;

  KanbanNotification get latest => notifications.first;
  int get count => notifications.length;

  String? get subject {
    for (final notification in notifications) {
      final value = notification.subject?.trim();
      if (value != null && value.isNotEmpty) {
        return value;
      }
    }
    return null;
  }

  List<String> get actorNames {
    final seen = <String>{};
    final names = <String>[];
    for (final notification in notifications) {
      final value = notification.actorDisplayName?.trim();
      if (value != null && value.isNotEmpty && seen.add(value)) {
        names.add(value);
      }
    }
    return names;
  }
}

String? inviteIdFromNotification(KanbanNotification notification) {
  if (notification.notificationType != 'invite') {
    return null;
  }
  const prefix = 'invite:';
  if (!notification.sourceKey.startsWith(prefix)) {
    return null;
  }
  return notification.sourceKey.substring(prefix.length);
}

String roleName(String role) {
  return switch (role) {
    'editor' => 'Editor',
    'viewer' => 'Viewer',
    _ => role,
  };
}
