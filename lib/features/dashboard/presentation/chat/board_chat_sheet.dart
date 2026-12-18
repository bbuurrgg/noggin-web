import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/utils/friendly_error_message.dart';
import '../../../auth/data/auth_providers.dart';
import '../../../drive_links/data/drive_link_providers.dart';
import '../../../drive_links/data/google_drive_url_parser.dart';
import '../../../kanban/data/kanban_providers.dart';
import '../../../kanban/domain/kanban_task.dart';
import '../../../kanban/presentation/mention_autocomplete_text_field.dart';
import 'chat_widgets.dart';

class BoardChatSheet extends ConsumerStatefulWidget {
  const BoardChatSheet({
    super.key,
    required this.boardId,
    this.fillAvailable = false,
    this.onClose,
  });

  final String boardId;
  final bool fillAvailable;
  final VoidCallback? onClose;

  @override
  ConsumerState<BoardChatSheet> createState() => _BoardChatSheetState();
}

class _BoardChatSheetState extends ConsumerState<BoardChatSheet> {
  static const _messagePageSize = 50;

  final _controller = TextEditingController();
  final _messageFocusNode = FocusNode();
  final _scrollController = ScrollController();
  final List<KanbanBoardMessage> _olderMessages = [];
  bool _sending = false;
  bool _loadingOlder = false;
  bool _hasOlderMessages = true;
  bool _scrolledToInitialLatest = false;
  String? _pendingMessageId;
  KanbanBoardMessage? _replyingTo;
  String? _openMessageOptionsId;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_maybeLoadOlderMessages);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _markChatNotificationsRead();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _messageFocusNode.dispose();
    _scrollController.removeListener(_maybeLoadOlderMessages);
    _scrollController.dispose();
    super.dispose();
  }

  void _maybeLoadOlderMessages() {
    if (!_scrollController.hasClients ||
        _scrollController.position.pixels > 80) {
      return;
    }
    _loadOlderMessages();
  }

  Future<void> _markChatNotificationsRead() async {
    if (!mounted) {
      return;
    }

    await ref
        .read(activityRepositoryProvider)
        .markNotificationsRead(
          boardId: widget.boardId,
          notificationType: 'chat',
        );

    if (mounted) {
      ref.invalidate(notificationsProvider);
    }
  }

  Future<void> _send() async {
    final body = _controller.text.trim();
    if (body.isEmpty || _sending) {
      return;
    }

    setState(() => _sending = true);
    final messageId = _pendingMessageId ?? const Uuid().v4();
    final replyToMessageId = _replyingTo?.id;
    _pendingMessageId = messageId;
    try {
      await ref
          .read(boardChatRepositoryProvider)
          .addBoardMessage(
            boardId: widget.boardId,
            body: body,
            messageId: messageId,
            replyToMessageId: replyToMessageId,
          );
      try {
        await ref
            .read(driveLinkRepositoryProvider)
            .replaceMessageLinks(
              boardId: widget.boardId,
              messageId: messageId,
              links: GoogleDriveUrlParser.extractLinks(body),
            );
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                friendlyErrorMessage(
                  error,
                  fallback: 'Message sent, but Drive previews could not save.',
                ),
              ),
            ),
          );
        }
      }
      _controller.clear();
      if (mounted) {
        setState(() => _replyingTo = null);
        _scrollToLatest();
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(error, fallback: 'Could not send message.'),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _pendingMessageId = null;
        });
      }
    }
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) {
        return;
      }

      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _loadOlderMessages() async {
    if (_loadingOlder || !_hasOlderMessages) {
      return;
    }

    final liveMessages =
        ref.read(boardMessagesProvider(widget.boardId)).valueOrNull ??
        const <KanbanBoardMessage>[];
    final allMessages = _mergeMessages(liveMessages);
    if (allMessages.isEmpty) {
      return;
    }

    setState(() => _loadingOlder = true);
    final oldMaxExtent =
        _scrollController.hasClients
            ? _scrollController.position.maxScrollExtent
            : 0.0;
    try {
      final older = await ref
          .read(boardChatRepositoryProvider)
          .listBoardMessages(
            boardId: widget.boardId,
            before: allMessages.first.createdAt,
            limit: _messagePageSize,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _olderMessages.addAll(older);
        _hasOlderMessages = older.length >= _messagePageSize;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) {
          return;
        }
        final newMaxExtent = _scrollController.position.maxScrollExtent;
        final delta = newMaxExtent - oldMaxExtent;
        if (delta > 0) {
          _scrollController.jumpTo(_scrollController.position.pixels + delta);
        }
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
              fallback: 'Could not load older messages.',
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

  List<KanbanBoardMessage> _mergeMessages(
    List<KanbanBoardMessage> liveMessages,
  ) {
    final byId = <String, KanbanBoardMessage>{
      for (final message in _olderMessages) message.id: message,
      for (final message in liveMessages) message.id: message,
    };
    return byId.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  @override
  Widget build(BuildContext context) {
    final messagesValue = ref.watch(boardMessagesProvider(widget.boardId));
    final reactions =
        ref.watch(boardMessageReactionsProvider(widget.boardId)).value ??
        const <KanbanMessageReaction>[];
    final reactionsByMessage = <String, List<KanbanMessageReaction>>{};
    for (final reaction in reactions) {
      reactionsByMessage
          .putIfAbsent(reaction.messageId, () => <KanbanMessageReaction>[])
          .add(reaction);
    }
    final members =
        ref.watch(boardMembersProvider(widget.boardId)).value ??
        const <KanbanBoardMember>[];
    final memberById = {for (final member in members) member.userId: member};
    final currentUser = ref.watch(currentUserProvider);

    final chatContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.forum_rounded),
            const SizedBox(width: 10),
            Text(
              'Board Chat',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            if (widget.onClose != null)
              IconButton(
                tooltip: 'Close chat',
                icon: const Icon(Icons.close_rounded),
                onPressed: widget.onClose,
              ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: messagesValue.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error:
                (error, _) => Center(
                  child: Text(
                    friendlyErrorMessage(
                      error,
                      fallback: 'Could not load messages.',
                    ),
                  ),
                ),
            data: (liveMessages) {
              final sortedMessages = _mergeMessages(liveMessages);
              final messageById = {
                for (final message in sortedMessages) message.id: message,
              };
              if (sortedMessages.isEmpty) {
                return const Center(child: Text('No messages yet.'));
              }

              if (!_scrolledToInitialLatest) {
                _scrolledToInitialLatest = true;
                _scrollToLatest();
              }
              return LayoutBuilder(
                builder:
                    (context, constraints) => SingleChildScrollView(
                      controller: _scrollController,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (_hasOlderMessages || _loadingOlder) ...[
                              TextButton.icon(
                                onPressed:
                                    _loadingOlder ? null : _loadOlderMessages,
                                icon:
                                    _loadingOlder
                                        ? const SizedBox.square(
                                          dimension: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                        : const Icon(
                                          Icons.keyboard_arrow_up_rounded,
                                        ),
                                label: Text(
                                  _loadingOlder
                                      ? 'Loading older messages'
                                      : 'Load older messages',
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            for (final message in sortedMessages) ...[
                              Builder(
                                builder: (context) {
                                  final member = memberById[message.authorId];
                                  final author =
                                      member?.displayLabel ??
                                      (message.authorId == currentUser?.id
                                          ? 'You'
                                          : 'Collaborator');
                                  final replyToMessage =
                                      message.replyToMessageId == null
                                          ? null
                                          : messageById[message
                                              .replyToMessageId];
                                  final replyMember =
                                      replyToMessage == null
                                          ? null
                                          : memberById[replyToMessage.authorId];
                                  final replyAuthor =
                                      replyToMessage == null
                                          ? null
                                          : replyToMessage.authorId ==
                                              currentUser?.id
                                          ? 'You'
                                          : replyMember?.displayLabel ??
                                              'Collaborator';
                                  return BoardChatBubble(
                                    message: message,
                                    author: author,
                                    avatarUrl: member?.avatarUrl,
                                    replyToMessage: replyToMessage,
                                    replyAuthor: replyAuthor,
                                    isMine: message.authorId == currentUser?.id,
                                    canDelete:
                                        message.authorId == currentUser?.id,
                                    reactions:
                                        reactionsByMessage[message.id] ??
                                        const <KanbanMessageReaction>[],
                                    currentUserId: currentUser?.id,
                                    sentAt: _formatChatTime(message.createdAt),
                                    showDetails:
                                        _openMessageOptionsId == message.id,
                                    onToggleDetails:
                                        () => _toggleMessageOptions(message.id),
                                    onDelete: () {
                                      setState(
                                        () => _openMessageOptionsId = null,
                                      );
                                      _deleteMessage(message);
                                    },
                                    onReact:
                                        (emoji) =>
                                            _toggleReaction(message, emoji),
                                    onReply: () => _startReply(message),
                                  );
                                },
                              ),
                              const SizedBox(height: 8),
                            ],
                          ],
                        ),
                      ),
                    ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        if (_replyingTo != null) ...[
          ChatReplyComposerPreview(
            author:
                _replyingTo!.authorId == currentUser?.id
                    ? 'You'
                    : memberById[_replyingTo!.authorId]?.displayLabel ??
                        'Collaborator',
            body: _replyingTo!.body,
            onCancel: _cancelReply,
          ),
          const SizedBox(height: 8),
        ],
        MentionAutocompleteTextField(
          controller: _controller,
          focusNode: _messageFocusNode,
          members: members,
          minLines: 1,
          maxLines: 4,
          textInputAction: TextInputAction.send,
          decoration: InputDecoration(
            labelText: 'Message collaborators',
            filled: true,
            suffixIcon: IconButton(
              tooltip: 'Send message',
              icon:
                  _sending
                      ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Icon(Icons.send_rounded),
              onPressed: _sending ? null : _send,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide.none,
            ),
          ),
          onSubmitted: (_) => _send(),
        ),
      ],
    );

    final chatBody =
        widget.fillAvailable
            ? DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                child: chatContent,
              ),
            )
            : SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.72,
              child: chatContent,
            );

    return SafeArea(
      child: Padding(
        padding:
            widget.fillAvailable
                ? const EdgeInsets.fromLTRB(12, 12, 14, 24)
                : EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  MediaQuery.viewInsetsOf(context).bottom + 20,
                ),
        child: chatBody,
      ),
    );
  }

  String _formatChatTime(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.month}/${local.day}/${local.year} $hour:$minute';
  }

  Future<void> _deleteMessage(KanbanBoardMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Delete message?'),
            content: const Text(
              'This deletes the chat message for everyone on the board.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await ref
          .read(boardChatRepositoryProvider)
          .deleteBoardMessage(message.id);
      if (mounted) {
        setState(() {
          _olderMessages.removeWhere(
            (oldMessage) => oldMessage.id == message.id,
          );
        });
        ref.invalidate(boardMessagesProvider(widget.boardId));
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(error, fallback: 'Could not delete message.'),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _toggleReaction(KanbanBoardMessage message, String emoji) async {
    try {
      await ref
          .read(boardChatRepositoryProvider)
          .toggleBoardMessageReaction(
            boardId: widget.boardId,
            messageId: message.id,
            emoji: emoji,
          );
      ref.invalidate(boardMessageReactionsProvider(widget.boardId));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(error, fallback: 'Could not update reaction.'),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  void _startReply(KanbanBoardMessage message) {
    setState(() {
      _replyingTo = message;
      _openMessageOptionsId = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _messageFocusNode.requestFocus();
      }
    });
  }

  void _cancelReply() {
    setState(() => _replyingTo = null);
  }

  void _toggleMessageOptions(String messageId) {
    setState(() {
      _openMessageOptionsId =
          _openMessageOptionsId == messageId ? null : messageId;
    });
  }
}
