import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/avatar_image_cache.dart';
import '../../../../core/utils/friendly_error_message.dart';
import '../../../auth/data/auth_providers.dart';
import '../../../kanban/data/kanban_providers.dart';
import '../../../user_management/data/user_management_providers.dart';
import '../../../user_management/domain/system_user.dart';
import '../workspace/workspace_top_bar.dart';

class _PendingCollaborator {
  _PendingCollaborator({
    required this.email,
    this.displayName,
    this.avatarUrl,
    this.role = 'editor',
  });

  final String email;
  final String? displayName;
  final String? avatarUrl;
  String role;
}

class NewBoardDialog extends ConsumerStatefulWidget {
  const NewBoardDialog({super.key, required this.onCreated});

  final ValueChanged<String> onCreated;

  @override
  ConsumerState<NewBoardDialog> createState() => _NewBoardDialogState();
}

class _NewBoardDialogState extends ConsumerState<NewBoardDialog> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _collaboratorEmailController = TextEditingController();
  final _collaboratorFocusNode = FocusNode();

  String _boardType = 'project';
  String _selectedRole = 'editor';
  final List<_PendingCollaborator> _collaborators = [];
  bool _submitting = false;
  String? _nameError;
  String? _collaboratorError;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _collaboratorEmailController.dispose();
    _collaboratorFocusNode.dispose();
    super.dispose();
  }

  void _addCollaborator([SystemUser? selectedUser]) {
    final rawEmail =
        (selectedUser?.email ?? _collaboratorEmailController.text).trim();
    if (rawEmail.isEmpty) return;

    if (!rawEmail.contains('@') || !rawEmail.contains('.')) {
      setState(() => _collaboratorError = 'Enter a valid email address');
      return;
    }

    final currentUser = ref.read(currentUserProvider);
    if (currentUser?.email != null &&
        currentUser!.email!.trim().toLowerCase() == rawEmail.toLowerCase()) {
      setState(
        () => _collaboratorError = 'You are already the owner of this board',
      );
      return;
    }

    if (_collaborators.any(
      (c) => c.email.toLowerCase() == rawEmail.toLowerCase(),
    )) {
      setState(() => _collaboratorError = 'Collaborator already added');
      return;
    }

    setState(() {
      _collaboratorError = null;
      _collaborators.add(
        _PendingCollaborator(
          email: rawEmail,
          displayName: selectedUser?.displayName,
          avatarUrl: selectedUser?.avatarUrl,
          role: _selectedRole,
        ),
      );
      _collaboratorEmailController.clear();
    });
  }

  Future<void> _createBoard() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Board name is required');
      return;
    }

    final description = _descriptionController.text.trim();

    setState(() => _submitting = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final boardId = await ref
          .read(boardRepositoryProvider)
          .createBoard(
            name: name,
            description: description.isEmpty ? null : description,
            boardType: _boardType,
          );

      int invitedCount = 0;
      final failedEmails = <String>[];
      for (final collab in _collaborators) {
        try {
          await ref
              .read(boardMembershipRepositoryProvider)
              .inviteBoardMember(
                boardId: boardId,
                email: collab.email,
                role: collab.role,
              );
          invitedCount++;
        } catch (_) {
          failedEmails.add(collab.email);
        }
      }

      invalidateKanban(ref, boardId: boardId);
      invalidateBoardCollaboration(ref, boardId);
      ref.invalidate(boardMembersProvider(boardId));
      ref.invalidate(boardInvitesProvider(boardId));

      if (!mounted) return;
      Navigator.pop(context);
      widget.onCreated(boardId);

      final msg =
          invitedCount > 0
              ? 'Created "$name" and invited $invitedCount collaborator(s).'
              : 'Created "$name".';
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            failedEmails.isEmpty
                ? msg
                : '$msg (Failed to invite: ${failedEmails.join(", ")})',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _submitting = false);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              detailedErrorMessage(error, fallback: 'Could not create board.'),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 14, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.dashboard_customize_rounded,
                      color: colorScheme.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'New Board',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Create a workspace for your project or list',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _nameController,
                      autofocus: true,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Board name *',
                        hintText: 'e.g. Website Redesign, Marketing Q4',
                        errorText: _nameError,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (val) {
                        if (_nameError != null && val.trim().isNotEmpty) {
                          setState(() => _nameError = null);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Board Type',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: BoardTypeSelector(
                        value: _boardType,
                        onChanged: (val) => setState(() => _boardType = val),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _descriptionController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                        hintText:
                            'Add context, goals, or guidelines for this board...',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Icon(
                          Icons.group_add_rounded,
                          size: 18,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Collaborators (optional)',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        if (_collaborators.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${_collaborators.length}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Invite team members with editor or viewer access.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _buildCollaboratorInputRow(context),
                    if (_collaboratorError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 4),
                        child: Text(
                          _collaboratorError!,
                          style: TextStyle(
                            color: colorScheme.error,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    if (_collaborators.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _buildCollaboratorList(context),
                    ],
                    _buildSuggestedTeamMembers(context),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed:
                        _submitting ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _submitting ? null : _createBoard,
                    icon:
                        _submitting
                            ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                            : const Icon(Icons.check_rounded, size: 18),
                    label: Text(_submitting ? 'Creating...' : 'Create Board'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCollaboratorInputRow(BuildContext context) {
    final systemUsers = ref.watch(systemUsersProvider).valueOrNull ?? const [];
    final currentUser = ref.watch(currentUserProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 420;

        final emailField = RawAutocomplete<SystemUser>(
          textEditingController: _collaboratorEmailController,
          focusNode: _collaboratorFocusNode,
          optionsBuilder: (TextEditingValue textEditingValue) {
            final query = textEditingValue.text.trim().toLowerCase();
            if (query.isEmpty) return const Iterable<SystemUser>.empty();
            return systemUsers.where((u) {
              if (currentUser?.email != null &&
                  u.email.toLowerCase() ==
                      currentUser!.email!.trim().toLowerCase()) {
                return false;
              }
              if (_collaborators.any(
                (c) => c.email.toLowerCase() == u.email.toLowerCase(),
              )) {
                return false;
              }
              return u.email.toLowerCase().contains(query) ||
                  u.displayName.toLowerCase().contains(query) ||
                  u.username.toLowerCase().contains(query);
            });
          },
          displayStringForOption: (SystemUser option) => option.email,
          onSelected: (SystemUser selection) {
            _addCollaborator(selection);
          },
          fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
            return TextField(
              controller: controller,
              focusNode: focusNode,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _addCollaborator(),
              decoration: const InputDecoration(
                labelText: 'Collaborator email',
                hintText: 'name@example.com or pick user',
                prefixIcon: Icon(Icons.alternate_email_rounded, size: 18),
                isDense: true,
                border: OutlineInputBorder(),
              ),
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(8),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: 180,
                    maxWidth: constraints.maxWidth,
                  ),
                  child: ListView.builder(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    itemCount: options.length,
                    itemBuilder: (context, index) {
                      final user = options.elementAt(index);
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 13,
                          backgroundImage: AvatarImageCache.provider(
                            user.avatarUrl,
                          ),
                          child:
                              user.avatarUrl == null || user.avatarUrl!.isEmpty
                                  ? Text(
                                    (user.displayName.isNotEmpty
                                            ? user.displayName[0]
                                            : user.email[0])
                                        .toUpperCase(),
                                    style: const TextStyle(fontSize: 10),
                                  )
                                  : null,
                        ),
                        title: Text(
                          user.displayName.isNotEmpty
                              ? user.displayName
                              : user.username,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          user.email,
                          style: const TextStyle(fontSize: 11),
                        ),
                        onTap: () => onSelected(user),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );

        final roleSelector = DropdownButtonFormField<String>(
          initialValue: _selectedRole,
          isDense: true,
          decoration: const InputDecoration(
            labelText: 'Role',
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          ),
          items: const [
            DropdownMenuItem(value: 'editor', child: Text('Editor')),
            DropdownMenuItem(value: 'viewer', child: Text('Viewer')),
          ],
          onChanged: (val) {
            if (val != null) setState(() => _selectedRole = val);
          },
        );

        final addButton = IconButton.filledTonal(
          onPressed: () => _addCollaborator(),
          icon: const Icon(Icons.add_rounded),
          tooltip: 'Add collaborator',
        );

        if (isNarrow) {
          return Column(
            children: [
              emailField,
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: roleSelector),
                  const SizedBox(width: 8),
                  addButton,
                ],
              ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: emailField),
            const SizedBox(width: 8),
            SizedBox(width: 105, child: roleSelector),
            const SizedBox(width: 8),
            addButton,
          ],
        );
      },
    );
  }

  Widget _buildCollaboratorList(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _collaborators.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final collab = _collaborators[index];
          final isEditor = collab.role == 'editor';
          return ListTile(
            dense: true,
            visualDensity: VisualDensity.compact,
            leading: CircleAvatar(
              radius: 13,
              backgroundImage: AvatarImageCache.provider(collab.avatarUrl),
              child:
                  collab.avatarUrl == null || collab.avatarUrl!.isEmpty
                      ? Text(
                        (collab.displayName?.isNotEmpty == true
                                ? collab.displayName![0]
                                : collab.email[0])
                            .toUpperCase(),
                        style: const TextStyle(fontSize: 10),
                      )
                      : null,
            ),
            title: Text(
              collab.displayName?.isNotEmpty == true
                  ? '${collab.displayName} (${collab.email})'
                  : collab.email,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<String>(
                  value: collab.role,
                  underline: const SizedBox(),
                  isDense: true,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color:
                        isEditor
                            ? Theme.of(context).colorScheme.onSurface
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'editor', child: Text('Editor')),
                    DropdownMenuItem(value: 'viewer', child: Text('Viewer')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => collab.role = val);
                    }
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16),
                  tooltip: 'Remove',
                  onPressed:
                      () => setState(() => _collaborators.removeAt(index)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSuggestedTeamMembers(BuildContext context) {
    final systemUsers = ref.watch(systemUsersProvider).valueOrNull ?? const [];
    final currentUser = ref.watch(currentUserProvider);

    final uninvitedUsers =
        systemUsers
            .where((u) {
              if (currentUser?.email != null &&
                  u.email.toLowerCase() ==
                      currentUser!.email!.trim().toLowerCase()) {
                return false;
              }
              return !_collaborators.any(
                (c) => c.email.toLowerCase() == u.email.toLowerCase(),
              );
            })
            .take(6)
            .toList();

    if (uninvitedUsers.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Suggested team members:',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final user in uninvitedUsers)
                ActionChip(
                  avatar: CircleAvatar(
                    radius: 10,
                    backgroundImage: AvatarImageCache.provider(user.avatarUrl),
                    child:
                        user.avatarUrl == null || user.avatarUrl!.isEmpty
                            ? Text(
                              (user.displayName.isNotEmpty
                                      ? user.displayName[0]
                                      : user.email[0])
                                  .toUpperCase(),
                              style: const TextStyle(fontSize: 8),
                            )
                            : null,
                  ),
                  label: Text(
                    user.displayName.isNotEmpty
                        ? user.displayName
                        : user.username,
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _addCollaborator(user),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
