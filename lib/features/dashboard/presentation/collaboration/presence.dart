import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../kanban/data/kanban_providers.dart';
import '../../../kanban/domain/kanban_task.dart';
import '../chat/chat_widgets.dart';
import '../notifications/notification_tiles.dart';

class PresenceAction extends ConsumerWidget {
  const PresenceAction({super.key, required this.boardId});

  final String boardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presence = ref.watch(boardPresenceProvider(boardId)).value ?? [];
    final members = ref.watch(boardMembersProvider(boardId)).value ?? [];
    if (presence.isEmpty) {
      return const SizedBox.shrink();
    }

    final membersById = {for (final member in members) member.userId: member};
    final labels =
        presence.map((user) {
          final member = membersById[user.userId];
          return member?.displayLabel ?? user.email;
        }).toList();

    return Tooltip(
      message: labels.join(', '),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ActionChip(
          avatar: const Icon(Icons.circle_rounded, size: 12),
          label: Text('${presence.length}'),
          visualDensity: VisualDensity.compact,
          onPressed:
              () => showDialog<void>(
                context: context,
                builder:
                    (_) => _BoardPresenceDialog(
                      presence: presence,
                      membersById: membersById,
                    ),
              ),
        ),
      ),
    );
  }
}

class _BoardPresenceDialog extends StatelessWidget {
  const _BoardPresenceDialog({
    required this.presence,
    required this.membersById,
  });

  final List<KanbanPresenceUser> presence;
  final Map<String, KanbanBoardMember> membersById;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Viewing this board'),
      content: SizedBox(
        width: 360,
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: presence.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final user = presence[index];
            final member = membersById[user.userId];
            final name = member?.displayLabel ?? user.email;
            final subtitle =
                member == null
                    ? user.email
                    : '${member.email} - ${roleName(member.role)}';

            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ChatAvatar(author: name, avatarUrl: member?.avatarUrl),
              title: Text(name),
              subtitle: Text(subtitle),
              trailing: const Icon(Icons.visibility_rounded, size: 20),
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
}
