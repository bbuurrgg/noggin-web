import 'package:flutter/material.dart';

import '../screen/dashboard_view.dart';

class DashboardViewSwitcher extends StatelessWidget {
  const DashboardViewSwitcher({
    super.key,
    required this.view,
    required this.onChanged,
  });

  final DashboardView view;
  final ValueChanged<DashboardView> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: SegmentedButton<DashboardView>(
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
        ),
        segments: const [
          ButtonSegment(
            value: DashboardView.home,
            icon: Icon(Icons.dashboard_outlined, size: 15),
            label: Text('Home'),
          ),
          ButtonSegment(
            value: DashboardView.board,
            icon: Icon(Icons.view_kanban_outlined, size: 15),
            label: Text('Board'),
          ),
        ],
        selected: {
          view == DashboardView.board
              ? DashboardView.board
              : DashboardView.home,
        },
        onSelectionChanged: (selection) => onChanged(selection.first),
      ),
    );
  }
}

class ProjectViewSwitcher extends StatelessWidget {
  const ProjectViewSwitcher({
    super.key,
    required this.view,
    required this.onChanged,
  });

  final ProjectWorkspaceView view;
  final ValueChanged<ProjectWorkspaceView> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isVeryNarrow = MediaQuery.sizeOf(context).width < 380;

    return SizedBox(
      height: 36,
      child: SegmentedButton<ProjectWorkspaceView>(
        showSelectedIcon: false,
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 8, vertical: 0),
          ),
          textStyle: WidgetStatePropertyAll(
            theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 11.5,
            ),
          ),
        ),
        segments: [
          ButtonSegment(
            value: ProjectWorkspaceView.tasks,
            icon: const Icon(Icons.view_kanban_rounded, size: 15),
            label: isVeryNarrow ? null : const Text('Tasks'),
            tooltip: 'Tasks',
          ),
          ButtonSegment(
            value: ProjectWorkspaceView.canvas,
            icon: const Icon(Icons.draw_rounded, size: 15),
            label: isVeryNarrow ? null : const Text('Canvas'),
            tooltip: 'Canvas',
          ),
        ],
        selected: {view},
        onSelectionChanged: (selection) => onChanged(selection.first),
      ),
    );
  }
}
