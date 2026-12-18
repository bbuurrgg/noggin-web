import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../core/utils/friendly_error_message.dart';
import '../../../kanban/data/kanban_providers.dart';
import '../../../kanban/domain/kanban_task.dart';

class PendingInvitesDialog extends ConsumerStatefulWidget {
  const PendingInvitesDialog({super.key});

  @override
  ConsumerState<PendingInvitesDialog> createState() =>
      _PendingInvitesDialogState();
}

class _PendingInvitesDialogState extends ConsumerState<PendingInvitesDialog> {
  final _busyInviteIds = <String>{};

  Future<void> _accept(KanbanPendingBoardInvite invite) async {
    if (_busyInviteIds.contains(invite.id)) {
      return;
    }

    setState(() => _busyInviteIds.add(invite.id));
    try {
      final boardId = await ref
          .read(boardMembershipRepositoryProvider)
          .acceptBoardInvite(invite.id);
      ref.read(selectedBoardIdProvider.notifier).state = boardId;
      invalidateKanban(ref, boardId: boardId);
      invalidateBoardCollaboration(ref, boardId);
      ref.invalidate(pendingBoardInvitesProvider);
      ref.invalidate(notificationsProvider);

      if (!mounted) {
        return;
      }
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Joined ${invite.boardName}.')));
    } catch (error, stackTrace) {
      _logInviteError('accept invite', error, stackTrace);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_pendingInviteErrorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _busyInviteIds.remove(invite.id));
      }
    }
  }

  Future<void> _decline(KanbanPendingBoardInvite invite) async {
    if (_busyInviteIds.contains(invite.id)) {
      return;
    }

    setState(() => _busyInviteIds.add(invite.id));
    try {
      await ref
          .read(boardMembershipRepositoryProvider)
          .declineBoardInvite(invite.id);
      ref.invalidate(pendingBoardInvitesProvider);
      ref.invalidate(notificationsProvider);

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Declined ${invite.boardName}.')));
    } catch (error, stackTrace) {
      _logInviteError('decline invite', error, stackTrace);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_pendingInviteErrorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _busyInviteIds.remove(invite.id));
      }
    }
  }

  void _logInviteError(String action, Object error, StackTrace stackTrace) {
    debugPrint('Pending invite $action failed: ${error.runtimeType}');
    if (error is PostgrestException) {
      debugPrint('PostgREST code: ${error.code}');
      debugPrint('PostgREST message: ${error.message}');
      debugPrint('PostgREST details: ${error.details}');
      debugPrint('PostgREST hint: ${error.hint}');
    } else {
      debugPrint(error.toString());
    }
    debugPrintStack(
      label: 'Pending invite $action stack',
      stackTrace: stackTrace,
    );
  }

  String _pendingInviteErrorMessage(Object error) {
    if (error is PostgrestException) {
      final parts =
          [
                if (error.code != null) error.code,
                error.message,
                if (error.details != null) error.details,
                if (error.hint != null) error.hint,
              ]
              .whereType<String>()
              .where((part) => part.trim().isNotEmpty)
              .toList();

      final rawMessage = parts.join(' ');
      final friendly = friendlyErrorMessage(
        error,
        fallback: 'Could not manage that invitation.',
      );

      if (friendly ==
          'The database rejected that change. Please refresh and try again.') {
        return rawMessage.isEmpty ? friendly : rawMessage;
      }
      return friendly;
    }

    return friendlyErrorMessage(
      error,
      fallback: 'Could not manage that invitation.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final invitesValue = ref.watch(pendingBoardInvitesProvider);

    return AlertDialog(
      title: const Text('Pending invites'),
      content: SizedBox(
        width: 460,
        child: invitesValue.when(
          loading:
              () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
          error:
              (error, _) => Text(
                friendlyErrorMessage(
                  error,
                  fallback: 'Could not load invitations.',
                ),
              ),
          data: (invites) {
            if (invites.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No pending invitations.'),
              );
            }

            return ListView.separated(
              shrinkWrap: true,
              itemCount: invites.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final invite = invites[index];
                final busy = _busyInviteIds.contains(invite.id);
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.folder_shared_rounded),
                  title: Text(invite.boardName),
                  subtitle: Text(
                    '${_roleName(invite.role)} invite'
                    '${invite.inviterEmail == null ? '' : ' from ${invite.inviterEmail}'}',
                  ),
                  trailing:
                      busy
                          ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : Wrap(
                            spacing: 4,
                            children: [
                              IconButton(
                                tooltip: 'Decline invite',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => _decline(invite),
                              ),
                              IconButton.filled(
                                tooltip: 'Accept invite',
                                icon: const Icon(Icons.check_rounded),
                                onPressed: () => _accept(invite),
                              ),
                            ],
                          ),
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

  String _roleName(String role) {
    return switch (role) {
      'editor' => 'Editor',
      'viewer' => 'Viewer',
      _ => role,
    };
  }
}
