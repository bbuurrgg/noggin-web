import 'package:crane_task/features/dashboard/presentation/home/dashboard_metrics.dart';
import 'package:crane_task/features/dashboard/presentation/home/dashboard_switchers.dart';
import 'package:crane_task/features/dashboard/presentation/screen/dashboard_view.dart';
import 'package:crane_task/features/dashboard/presentation/workspace/workspace_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
}

void main() {
  group('WorkspaceTopBar', () {
    testWidgets('shows the title, actions and toggles the drawer', (
      tester,
    ) async {
      var toggles = 0;
      await _pump(
        tester,
        WorkspaceTopBar(
          title: 'Marketing site',
          drawerOpen: false,
          onToggleDrawer: () => toggles++,
          actions: const [Icon(Icons.notifications_rounded)],
        ),
      );

      expect(find.text('Marketing site'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_rounded), findsOneWidget);
      await tester.tap(find.byTooltip('Show boards'));
      expect(toggles, 1);
    });

    testWidgets('offers to hide the drawer when it is open', (tester) async {
      await _pump(
        tester,
        WorkspaceTopBar(
          title: 'Dashboard',
          drawerOpen: true,
          onToggleDrawer: () {},
          actions: const [],
        ),
      );

      expect(find.byTooltip('Hide boards'), findsOneWidget);
    });
  });

  testWidgets('DashboardMetricStrip renders every metric', (tester) async {
    await _pump(
      tester,
      const DashboardMetricStrip(
        metrics: [
          DashboardMetricData(
            icon: Icons.task_alt_rounded,
            label: 'Open tasks',
            value: '12',
            color: Colors.blue,
          ),
          DashboardMetricData(
            icon: Icons.warning_rounded,
            label: 'Overdue',
            value: '3',
            color: Colors.red,
          ),
        ],
      ),
    );

    // Each metric is one RichText: "<value>  <label>".
    expect(find.text('12  Open tasks', findRichText: true), findsOneWidget);
    expect(find.text('3  Overdue', findRichText: true), findsOneWidget);
  });

  testWidgets('DashboardViewSwitcher switches between home and board', (
    tester,
  ) async {
    DashboardView? selected;
    await _pump(
      tester,
      DashboardViewSwitcher(
        view: DashboardView.home,
        onChanged: (view) => selected = view,
      ),
    );

    expect(find.text('Home'), findsOneWidget);
    await tester.tap(find.text('Board'));
    expect(selected, DashboardView.board);
  });
}
