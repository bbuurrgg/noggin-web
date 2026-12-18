// Checks the layering and size rules in docs/BUILD_RULES.md, so they hold
// without relying on review. If a rule here blocks a change, change the code,
// not the rule; see "Breaking a rule" in that guide.
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Files over [_maxLines] that existed before the rule. Each may shrink but
/// not grow past its ceiling; remove an entry once its file is split.
const _oversizedFiles = <String, int>{
  'lib/features/ai_control/data/on_device_llm_task_command_service.dart': 1507,
  'lib/features/settings/presentation/api_keys_section.dart': 1120,
  'lib/features/user_management/presentation/user_management_screen.dart': 995,
  'lib/features/ai_control/presentation/ai_command_sheet.dart': 955,
  'lib/features/user_management/presentation/super_admin_workspaces_screen.dart':
      885,
};

const _maxLines = 800;

/// Supabase names a screen may use: the signed-in user and enum values it
/// carries, and exception types for showing errors. Everything else goes
/// through a repository.
const _supabaseNamesAllowedInPresentation = {
  'AuthException',
  'FunctionException',
  'OAuthProvider',
  'PostgrestException',
  'StorageException',
  'User',
  'UserIdentity',
};

const _packagesBannedInDomain = [
  'package:flutter/',
  'package:flutter_riverpod/',
  'package:hooks_riverpod/',
  'package:riverpod/',
  'package:supabase/',
  'package:supabase_flutter/',
];

void main() {
  final files = _dartFiles();

  test('the lib folder was found', () {
    expect(files, isNotEmpty);
  });

  test('domain code depends on nothing but Dart and other domain code', () {
    final problems = <String>[
      for (final file in files.where((f) => f.layer == 'domain'))
        for (final directive in file.directives)
          if (_packagesBannedInDomain.any(directive.uri.startsWith))
            '${file.path} imports ${directive.uri}'
          else if (directive.target case final target?
              when _layerOf(target) == 'data' ||
                  _layerOf(target) == 'presentation')
            '${file.path} imports $target',
    ];
    expect(problems, isEmpty);
  });

  test('data code never imports presentation code', () {
    final problems = <String>[
      for (final file in files.where((f) => f.layer == 'data'))
        for (final directive in file.directives)
          if (directive.target case final target?
              when _layerOf(target) == 'presentation')
            '${file.path} imports $target',
    ];
    expect(problems, isEmpty);
  });

  test('presentation code reaches Supabase only through repositories', () {
    final problems = <String>[];
    for (final file in files.where((f) => f.layer == 'presentation')) {
      for (final directive in file.directives) {
        final target = directive.target;
        if (target != null && target.contains('/data/supabase/')) {
          problems.add('${file.path} imports the implementation $target');
        }
        if (directive.uri.startsWith('package:supabase')) {
          final shown = directive.shownNames;
          if (shown == null) {
            problems.add(
              '${file.path} imports all of ${directive.uri}; '
              'use "show" with only the names it needs',
            );
          } else {
            for (final name in shown.difference(
              _supabaseNamesAllowedInPresentation,
            )) {
              problems.add('${file.path} uses Supabase\'s $name');
            }
          }
        }
      }
      if (file.source.contains('Supabase.instance')) {
        problems.add('${file.path} uses Supabase.instance');
      }
    }
    expect(problems, isEmpty);
  });

  test('core code does not depend on features', () {
    final problems = <String>[
      for (final file in files.where((f) => f.path.startsWith('lib/core/')))
        for (final directive in file.directives)
          if (directive.target case final target?
              when target.startsWith('lib/features/'))
            '${file.path} imports $target',
    ];
    expect(problems, isEmpty);
  });

  test('files stay under $_maxLines lines', () {
    final problems = <String>[];
    for (final file in files) {
      final ceiling = _oversizedFiles[file.path] ?? _maxLines;
      if (file.lineCount > ceiling) {
        problems.add(
          '${file.path} has ${file.lineCount} lines (limit $ceiling); split it',
        );
      }
    }
    expect(problems, isEmpty);
  });

  test('the oversized list only names files that still exist', () {
    final paths = files.map((f) => f.path).toSet();
    expect(
      _oversizedFiles.keys.where((path) => !paths.contains(path)),
      isEmpty,
    );
  });
}

class _DartFile {
  _DartFile(this.path, this.source)
    : lineCount = _countLines(source),
      directives = _parseDirectives(path, source);

  /// Path relative to the project, with forward slashes.
  final String path;
  final String source;
  final int lineCount;
  final List<_Directive> directives;

  String? get layer => _layerOf(path);
}

/// Counts lines the way editors and `wc -l` do.
int _countLines(String source) {
  final breaks = '\n'.allMatches(source).length;
  return source.isEmpty || source.endsWith('\n') ? breaks : breaks + 1;
}

class _Directive {
  _Directive(this.uri, this.target, this.shownNames);

  /// The URI as written.
  final String uri;

  /// The project file it points at (`lib/...`), or null for other packages
  /// and `dart:` libraries.
  final String? target;

  /// Names in a `show` clause, or null when there is none.
  final Set<String>? shownNames;
}

final _directivePattern = RegExp(
  r"^\s*(?:import|export)\s+'([^']+)'([^;]*);",
  multiLine: true,
);

List<_Directive> _parseDirectives(String path, String source) {
  return [
    for (final match in _directivePattern.allMatches(source))
      _Directive(
        match.group(1)!,
        _resolve(path, match.group(1)!),
        _shownNames(match.group(2)!),
      ),
  ];
}

Set<String>? _shownNames(String clause) {
  final show = RegExp(r'\bshow\b([^;]*?)(?:\bhide\b|$)').firstMatch(clause);
  if (show == null) return null;
  return show
      .group(1)!
      .split(',')
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .toSet();
}

String? _resolve(String fromPath, String uri) {
  if (uri.startsWith('package:crane_task/')) {
    return 'lib/${uri.substring('package:crane_task/'.length)}';
  }
  if (uri.contains(':')) return null;
  final resolved = Uri.parse(fromPath).resolve(uri).path;
  return resolved.startsWith('lib/') ? resolved : null;
}

/// `data`, `domain` or `presentation` for files under
/// `lib/features/<feature>/<layer>/`, otherwise null.
String? _layerOf(String path) {
  final segments = path.split('/');
  if (segments.length < 4 ||
      segments[0] != 'lib' ||
      segments[1] != 'features') {
    return null;
  }
  const layers = {'data', 'domain', 'presentation'};
  return layers.contains(segments[3]) ? segments[3] : null;
}

List<_DartFile> _dartFiles() {
  final root = Directory('lib');
  if (!root.existsSync()) return const [];
  return [
    for (final entity in root.listSync(recursive: true))
      if (entity is File &&
          entity.path.endsWith('.dart') &&
          !entity.path.endsWith('.g.dart'))
        _DartFile(entity.path.replaceAll(r'\', '/'), entity.readAsStringSync()),
  ];
}
