import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/friendly_error_message.dart';
import '../../data/kanban_providers.dart';

class AddStageButton extends ConsumerWidget {
  const AddStageButton({required this.boardId, super.key});
  final String boardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: IconButton(
        onPressed: () => _showAddStageDialog(context, ref),
        icon: const Icon(Icons.add_rounded),
        tooltip: 'Add Stage',
      ),
    );
  }

  void _showAddStageDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('New Stage'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Stage Name'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  final name = controller.text.trim();
                  if (name.isNotEmpty) {
                    final stages =
                        ref.read(stagesProvider(boardId)).value ?? const [];
                    final duplicate = stages.any(
                      (stage) =>
                          stage.name.trim().toLowerCase() == name.toLowerCase(),
                    );
                    if (duplicate) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text(
                            'A stage with that name already exists in this board.',
                          ),
                          backgroundColor: Theme.of(context).colorScheme.error,
                        ),
                      );
                      return;
                    }

                    try {
                      await ref
                          .read(kanbanRepositoryProvider)
                          .createStage(boardId: boardId, name: name);
                      invalidateBoard(ref, boardId);
                      if (context.mounted) {
                        Navigator.pop(context);
                      }
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              detailedErrorMessage(
                                error,
                                fallback: 'Could not add that stage.',
                              ),
                            ),
                            backgroundColor:
                                Theme.of(context).colorScheme.error,
                          ),
                        );
                      }
                    }
                  }
                },
                child: const Text('Add'),
              ),
            ],
          ),
    );
  }
}
