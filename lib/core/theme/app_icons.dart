import 'package:flutter/material.dart';

/// Icons for the app's own concepts, so every screen shows the same symbol
/// for the same thing. Change an icon here, not at the call sites.
abstract final class AppIcons {
  /// A project: a container of work with stages, epics and stories.
  static const IconData project = Icons.folder_outlined;

  /// A simple checklist-style list.
  static const IconData list = Icons.checklist_rounded;

  /// The built-in cross-board dashboard.
  static const IconData dashboard = Icons.apps_rounded;

  static IconData forBoard({required bool isList}) => isList ? list : project;
}
