import 'package:flutter/material.dart';

import '../../domain/kanban_task.dart';

const epicAccentColor = Color(0xFF7C3AED);
const storyAccentColor = Color(0xFF0F766E);
const bugAccentColor = Color(0xFFE11D48);

Color fallbackStatusColor(String label) {
  return switch (label.toLowerCase()) {
    'to do' => const Color(0xFF5E6AD2),
    'in progress' => const Color(0xFFB26A00),
    'done' => const Color(0xFF1B7F5A),
    _ => Colors.blueGrey,
  };
}

Color priorityColor(String priority) {
  return switch (TaskPriority.normalize(priority)) {
    TaskPriority.low => const Color(0xFF5D7A66),
    TaskPriority.medium => const Color(0xFF3867B7),
    TaskPriority.high => const Color(0xFFB26A00),
    TaskPriority.urgent => const Color(0xFFC62828),
    _ => const Color(0xFF3867B7),
  };
}

String formatTaskDateTime(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.month}/${local.day}/${local.year} $hour:$minute';
}

String formatTaskDate(DateTime value) {
  final local = value.toLocal();
  return '${local.month}/${local.day}/${local.year}';
}

class StatusDot extends StatelessWidget {
  const StatusDot({super.key, this.colorValue, required this.label});
  final int? colorValue;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorValue != null ? Color(colorValue!) : _fallbackColor(label),
        shape: BoxShape.circle,
      ),
      child: const SizedBox.square(dimension: 10),
    );
  }

  Color _fallbackColor(String label) {
    return switch (label.toLowerCase()) {
      'to do' => const Color(0xFF5E6AD2),
      'in progress' => const Color(0xFFB26A00),
      'done' => const Color(0xFF1B7F5A),
      _ => Colors.blueGrey,
    };
  }
}
