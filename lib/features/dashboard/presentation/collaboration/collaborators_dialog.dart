import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../core/utils/friendly_error_message.dart';
import '../../../auth/data/auth_providers.dart';
import '../../../kanban/data/kanban_providers.dart';
import '../../../kanban/domain/kanban_task.dart';
import '../../../user_management/data/user_management_providers.dart';

class CollaboratorsDialog extends ConsumerStatefulWidget {
  const CollaboratorsDialog({super.key, required this.board});

  final KanbanBoard board;

  @override
  ConsumerState<CollaboratorsDialog> createState() =>
      _CollaboratorsDialogState();
}

class _CollaboratorsDialogState extends ConsumerState<CollaboratorsDialog> {
  final _emailController = TextEditingController();
  String _role = 'editor';
  bool _submitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _invite() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || _submitting) {
      return;
    }

    setState(() => _submitting = true);
    try {
      await ref
          .read(boardMembershipRepositoryProvider)
          .inviteBoardMember(
            boardId: widget.board.id,
            email: email,
            role: _role,
          );
      _invalidateCollaboration();
      _emailController.clear();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Invitation saved.')));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_inviteErrorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  String _inviteErrorMessage(Object error) {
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
        fallback: 'Could not invite that collaborator.',
      );

      if (friendly ==
          'The database rejected that change. Please refresh and try again.') {
        return rawMessage.isEmpty ? friendly : rawMessage;
      }
      return friendly;
    }

    return friendlyErrorMessage(
      error,
      fallback: 'Could not invite that collaborator.',
    );
  }

  Future<void> _remove(KanbanBoardMember member) async {
    final confirmed = await _confirm(
      title: 'Remove collaborator',
      message: 'Remove ${member.email} from this board?',
      confirmLabel: 'Remove',
    );
    if (!confirmed) {
      return;
    }

    await ref
        .read(boardMembershipRepositoryProvider)
        .removeBoardMember(boardId: widget.board.id, userId: member.userId);
    _invalidateCollaboration();
  }

  Future<void> _leave() async {
    final confirmed = await _confirm(
      title: 'Leave board',
      message:
          'Leave "${widget.board.name}"? You will lose access until the owner invites you again.',
      confirmLabel: 'Leave',
    );
    if (!confirmed) {
      return;
    }

    final selectedId = ref.read(selectedBoardIdProvider);
    await ref
        .read(boardMembershipRepositoryProvider)
        .leaveBoard(widget.board.id);
    invalidateKanban(ref, boardId: widget.board.id);
    invalidateBoardCollaboration(ref, widget.board.id);

    if (selectedId == widget.board.id) {
      ref.read(selectedBoardIdProvider.notifier).state = demoBoardId;
    }

    if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _changeRole(KanbanBoardMember member, String role) async {
    if (member.role == role) {
      return;
    }

    await ref
        .read(boardMembershipRepositoryProvider)
        .updateBoardMemberRole(
          boardId: widget.board.id,
          userId: member.userId,
          role: role,
        );
    _invalidateCollaboration();
  }

  Future<void> _cancelInvite(KanbanBoardInvite invite) async {
    final confirmed = await _confirm(
      title: 'Cancel invitation',
      message: 'Cancel the invitation for ${invite.email}?',
      confirmLabel: 'Cancel invite',
    );
    if (!confirmed) {
      return;
    }

    await ref
        .read(boardMembershipRepositoryProvider)
        .cancelBoardInvite(boardId: widget.board.id, inviteId: invite.id);
    _invalidateCollaboration();
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(confirmLabel),
              ),
            ],
          ),
    );
    return confirmed ?? false;
  }

  void _invalidateCollaboration() {
    invalidateBoardCollaboration(ref, widget.board.id);
  }

  @override
  Widget build(BuildContext context) {
    final membersValue = ref.watch(boardMembersProvider(widget.board.id));
    final invitesValue = ref.watch(boardInvitesProvider(widget.board.id));
    final currentUser = ref.watch(currentUserProvider);

    return AlertDialog(
      title: Text('${widget.board.name} collaborators'),
      content: SizedBox(
        width: 440,
        child: membersValue.when(
          loading:
              () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
          error:
              (error, _) => Text(
                friendlyErrorMessage(
                  error,
                  fallback: 'Could not load collaborators.',
                ),
              ),
          data: (members) {
            final invites = invitesValue.value ?? const <KanbanBoardInvite>[];
            final currentMember = members.where(
              (member) => member.userId == currentUser?.id,
            );
            final isSuperAdmin = ref.watch(isSuperAdminProvider);
            final canManage =
                isSuperAdmin ||
                (currentMember.isNotEmpty &&
                    currentMember.first.canManageMembers);

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canManage) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(labelText: 'Email'),
                          onSubmitted: (_) => _invite(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      DropdownButton<String>(
                        value: _role,
                        items: const [
                          DropdownMenuItem(
                            value: 'editor',
                            child: Text('Editor'),
                          ),
                          DropdownMenuItem(
                            value: 'viewer',
                            child: Text('Viewer'),
                          ),
                        ],
                        onChanged:
                            _submitting
                                ? null
                                : (value) {
                                  if (value != null) {
                                    setState(() => _role = value);
                                  }
                                },
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'Invite collaborator',
                        onPressed: _submitting ? null : _invite,
                        icon:
                            _submitting
                                ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                                : const Icon(Icons.person_add_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      ...members.map(
                        (member) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            member.isOwner
                                ? Icons.admin_panel_settings_rounded
                                : Icons.person_outline_rounded,
                          ),
                          title: Text(member.displayLabel),
                          subtitle: Text(
                            '${member.handle} - ${_roleLabel(member)}',
                          ),
                          trailing:
                              canManage && !member.isOwner
                                  ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      DropdownButton<String>(
                                        value:
                                            member.role == 'viewer'
                                                ? 'viewer'
                                                : 'editor',
                                        items: const [
                                          DropdownMenuItem(
                                            value: 'editor',
                                            child: Text('Editor'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'viewer',
                                            child: Text('Viewer'),
                                          ),
                                        ],
                                        onChanged: (role) {
                                          if (role != null) {
                                            _changeRole(member, role);
                                          }
                                        },
                                      ),
                                      IconButton(
                                        tooltip: 'Remove collaborator',
                                        icon: const Icon(
                                          Icons.person_remove_rounded,
                                        ),
                                        onPressed: () => _remove(member),
                                      ),
                                    ],
                                  )
                                  : null,
                        ),
                      ),
                      if (members.length == 1 && invites.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            canManage
                                ? 'No collaborators yet.'
                                : 'Only the owner has access right now.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      if (invites.isNotEmpty) ...[
                        const Divider(),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Pending invitations',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...invites.map(
                          (invite) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.mail_outline_rounded),
                            title: Text(invite.email),
                            subtitle: Text('${_roleName(invite.role)} pending'),
                            trailing:
                                canManage
                                    ? IconButton(
                                      tooltip: 'Cancel invitation',
                                      icon: const Icon(Icons.close_rounded),
                                      onPressed: () => _cancelInvite(invite),
                                    )
                                    : null,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        if (membersValue.value?.any(
              (member) => member.userId == currentUser?.id && !member.isOwner,
            ) ??
            false)
          TextButton.icon(
            onPressed: _leave,
            icon: const Icon(Icons.exit_to_app_rounded),
            label: const Text('Leave board'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  String _roleLabel(KanbanBoardMember member) {
    if (member.isOwner) {
      return 'Owner';
    }
    return _roleName(member.role);
  }

  String _roleName(String role) {
    return switch (role) {
      'editor' => 'Editor',
      'viewer' => 'Viewer',
      _ => role,
    };
  }
}
