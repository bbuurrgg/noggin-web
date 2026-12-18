import 'package:flutter/material.dart';
import '../../../../core/theme/app_icons.dart';

class WorkspaceTopBar extends StatelessWidget {
  const WorkspaceTopBar({
    super.key,
    required this.title,
    required this.drawerOpen,
    required this.onToggleDrawer,
    required this.actions,
  });

  final String title;
  final bool drawerOpen;
  final VoidCallback onToggleDrawer;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
      ),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            const SizedBox(width: 8),
            IconButton(
              tooltip: drawerOpen ? 'Hide boards' : 'Show boards',
              icon: Icon(
                drawerOpen
                    ? Icons.keyboard_double_arrow_left_rounded
                    : Icons.menu_rounded,
              ),
              onPressed: onToggleDrawer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            ...actions,
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

class BoardTypeSelector extends StatelessWidget {
  const BoardTypeSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<String>(
      segments: const [
        ButtonSegment<String>(
          value: 'project',
          icon: Icon(AppIcons.project),
          label: Text('Project'),
        ),
        ButtonSegment<String>(
          value: 'list',
          icon: Icon(AppIcons.list),
          label: Text('List'),
        ),
      ],
      selected: {value == 'list' ? 'list' : 'project'},
      onSelectionChanged: (selection) => onChanged(selection.first),
    );
  }
}
