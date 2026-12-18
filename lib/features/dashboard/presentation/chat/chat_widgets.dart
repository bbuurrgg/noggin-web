import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/avatar_image_cache.dart';
import '../../../drive_links/data/drive_link_providers.dart';
import '../../../drive_links/presentation/drive_link_preview_block.dart';
import '../../../kanban/domain/kanban_task.dart';

class ChatReplyComposerPreview extends StatelessWidget {
  const ChatReplyComposerPreview({
    super.key,
    required this.author,
    required this.body,
    required this.onCancel,
  });

  final String author;
  final String body;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        child: Row(
          children: [
            Icon(Icons.reply_rounded, size: 18, color: colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Replying to $author',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    _chatReplySnippet(body),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Cancel reply',
              icon: const Icon(Icons.close_rounded),
              onPressed: onCancel,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatReplyPreview extends StatelessWidget {
  const _ChatReplyPreview({
    required this.author,
    required this.body,
    required this.alignEnd,
  });

  final String author;
  final String body;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Align(
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface.withValues(alpha: 0.62),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Column(
            crossAxisAlignment:
                alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                _chatReplySnippet(body),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _chatReplySnippet(String body) {
  final normalized = body.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (normalized.length <= 120) {
    return normalized;
  }
  return '${normalized.substring(0, 117)}...';
}

class BoardChatBubble extends ConsumerStatefulWidget {
  const BoardChatBubble({
    super.key,
    required this.message,
    required this.author,
    required this.avatarUrl,
    required this.replyToMessage,
    required this.replyAuthor,
    required this.isMine,
    required this.canDelete,
    required this.reactions,
    required this.currentUserId,
    required this.sentAt,
    required this.showDetails,
    required this.onToggleDetails,
    required this.onDelete,
    required this.onReact,
    required this.onReply,
  });

  final KanbanBoardMessage message;
  final String author;
  final String? avatarUrl;
  final KanbanBoardMessage? replyToMessage;
  final String? replyAuthor;
  final bool isMine;
  final bool canDelete;
  final List<KanbanMessageReaction> reactions;
  final String? currentUserId;
  final String sentAt;
  final bool showDetails;
  final VoidCallback onToggleDetails;
  final VoidCallback onDelete;
  final ValueChanged<String> onReact;
  final VoidCallback onReply;

  @override
  ConsumerState<BoardChatBubble> createState() => _BoardChatBubbleState();
}

class _BoardChatBubbleState extends ConsumerState<BoardChatBubble> {
  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: widget.isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggleDetails,
        child: Row(
          mainAxisAlignment:
              widget.isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!widget.isMine) ...[
              ChatAvatar(author: widget.author, avatarUrl: widget.avatarUrl),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color:
                        widget.isMine
                            ? Theme.of(context).colorScheme.primaryContainer
                            : Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment:
                          widget.isMine
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                      children: [
                        if (widget.replyToMessage != null) ...[
                          _ChatReplyPreview(
                            author: widget.replyAuthor ?? 'Collaborator',
                            body: widget.replyToMessage!.body,
                            alignEnd: widget.isMine,
                          ),
                          const SizedBox(height: 8),
                        ],
                        DriveLinkPreviewBlock(
                          text: widget.message.body,
                          linksValue: ref.watch(
                            driveLinksForMessageProvider(widget.message.id),
                          ),
                          alignEnd: widget.isMine,
                        ),
                        _MessageReactionRow(
                          reactions: widget.reactions,
                          currentUserId: widget.currentUserId,
                          alignEnd: widget.isMine,
                          showControls: widget.showDetails,
                          canDelete: widget.canDelete,
                          onReact: widget.onReact,
                          onDelete: widget.onDelete,
                          onReply: widget.onReply,
                        ),
                        AnimatedCrossFade(
                          firstChild: const SizedBox.shrink(),
                          secondChild: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              widget.sentAt,
                              style: Theme.of(
                                context,
                              ).textTheme.labelSmall?.copyWith(
                                color:
                                    Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          crossFadeState:
                              widget.showDetails
                                  ? CrossFadeState.showSecond
                                  : CrossFadeState.showFirst,
                          duration: const Duration(milliseconds: 140),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (widget.isMine) ...[
              const SizedBox(width: 8),
              ChatAvatar(author: widget.author, avatarUrl: widget.avatarUrl),
            ],
          ],
        ),
      ),
    );
  }
}

class _MessageReactionRow extends StatelessWidget {
  const _MessageReactionRow({
    required this.reactions,
    required this.currentUserId,
    required this.alignEnd,
    required this.showControls,
    required this.canDelete,
    required this.onReact,
    required this.onDelete,
    required this.onReply,
  });

  static const _quickEmojis = ['👍', '❤️', '😂', '🎉', '👀'];

  final List<KanbanMessageReaction> reactions;
  final String? currentUserId;
  final bool alignEnd;
  final bool showControls;
  final bool canDelete;
  final ValueChanged<String> onReact;
  final VoidCallback onDelete;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<KanbanMessageReaction>>{};
    for (final reaction in reactions) {
      final emojiReactions = grouped.putIfAbsent(
        reaction.emoji,
        () => <KanbanMessageReaction>[],
      );
      if (!emojiReactions.any(
        (existing) => existing.userId == reaction.userId,
      )) {
        emojiReactions.add(reaction);
      }
    }

    if (grouped.isEmpty && !showControls) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
        children: [
          ...grouped.entries.map((entry) {
            final reacted =
                currentUserId != null &&
                entry.value.any((reaction) => reaction.userId == currentUserId);
            return _ReactionChip(
              emoji: entry.key,
              count: entry.value.length,
              selected: reacted,
              onPressed: () => onReact(entry.key),
            );
          }),
          if (showControls) ...[
            ActionChip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.reply_rounded, size: 16),
              label: const Text('Reply'),
              tooltip: 'Reply to message',
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              onPressed: onReply,
            ),
            PopupMenuButton<String>(
              tooltip: 'React',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 0),
              onSelected: onReact,
              itemBuilder:
                  (context) =>
                      _quickEmojis
                          .map(
                            (emoji) => PopupMenuItem(
                              value: emoji,
                              child: Text(
                                emoji,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          )
                          .toList(),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Icon(Icons.add_reaction_outlined, size: 16),
                ),
              ),
            ),
            if (canDelete)
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.delete_outline_rounded, size: 16),
                label: const Text('Delete'),
                tooltip: 'Delete for everyone',
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                onPressed: onDelete,
              ),
          ],
        ],
      ),
    );
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({
    required this.emoji,
    required this.count,
    required this.selected,
    required this.onPressed,
  });

  final String emoji;
  final int count;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ActionChip(
      visualDensity: VisualDensity.compact,
      label: Text('$emoji $count'),
      tooltip: selected ? 'Remove reaction' : 'React with $emoji',
      side: BorderSide(
        color: selected ? colorScheme.primary : colorScheme.outlineVariant,
      ),
      backgroundColor:
          selected
              ? colorScheme.primary.withValues(alpha: 0.12)
              : colorScheme.surface,
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: selected ? colorScheme.primary : colorScheme.onSurface,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w600,
      ),
      onPressed: onPressed,
    );
  }
}

class ChatAvatar extends StatelessWidget {
  const ChatAvatar({super.key, required this.author, this.avatarUrl});

  final String author;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    final url = avatarUrl?.trim();
    return CircleAvatar(
      radius: 16,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      backgroundImage: AvatarImageCache.provider(url),
      child:
          url == null || url.isEmpty
              ? Text(
                _initial(author),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              )
              : null,
    );
  }

  String _initial(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return '?';
    }
    return trimmed.substring(0, 1).toUpperCase();
  }
}
