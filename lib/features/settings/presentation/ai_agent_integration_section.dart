import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/api_config.dart';
import '../../../core/utils/friendly_error_message.dart';
import '../../auth/data/auth_providers.dart';
import '../../kanban/data/kanban_providers.dart';
import '../data/api_key_repository.dart';
import 'api_keys_section.dart';

class AiAgentIntegrationSection extends ConsumerStatefulWidget {
  const AiAgentIntegrationSection({super.key});

  @override
  ConsumerState<AiAgentIntegrationSection> createState() =>
      _AiAgentIntegrationSectionState();
}

enum _AgentPlatform {
  vsCode,
  cursor,
  claudeDesktop,
  claudeCli,
  antigravity,
  restApi,
}

class _AiAgentIntegrationSectionState
    extends ConsumerState<AiAgentIntegrationSection> {
  _AgentPlatform _selectedPlatform = _AgentPlatform.vsCode;
  String? _selectedBoardId;
  bool _isGeneratingKey = false;
  final TextEditingController _customKeyController = TextEditingController();

  @override
  void dispose() {
    _customKeyController.dispose();
    super.dispose();
  }

  Future<void> _generateAiKey() async {
    final user = ref.read(currentUserProvider);
    if (user == null || _isGeneratingKey) return;

    setState(() => _isGeneratingKey = true);

    try {
      final created = await ApiKeyRepository(
        ref.read(supabaseClientProvider),
      ).create(
        userId: user.id,
        boardId: _selectedBoardId,
        name: 'AI Agent (VS Code / Cursor / Claude)',
        scopes: const ['*'],
      );
      final fullToken = created.token;

      ref.invalidate(apiKeysProvider);

      setState(() {
        _customKeyController.text = fullToken;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Generated new AI Agent API Key with full read/write permissions.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, fallback: 'Failed to generate AI key.'),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isGeneratingKey = false);
    }
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copied to clipboard!'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _getSnippet(_AgentPlatform platform, String key, String boardId) {
    final effectiveKey = key.isNotEmpty ? key : 'CRANETASK_API_KEY_HERE';
    final effectiveBoardId =
        boardId.isNotEmpty ? boardId : 'YOUR_WORKSPACE_BOARD_ID';
    const serverPath = '/path/to/CraneTask/mcp-server/dist/index.js';
    const apiUrl = ApiConfig.restBaseUrl;

    switch (platform) {
      case _AgentPlatform.vsCode:
        return '''// .vscode/mcp.json (or Cline / Roo Code / Continue config)
{
  "mcpServers": {
    "cranetask": {
      "command": "node",
      "args": ["$serverPath"],
      "env": {
        "CRANETASK_API_KEY": "$effectiveKey",
        "CRANETASK_API_URL": "$apiUrl"
      }
    }
  }
}''';

      case _AgentPlatform.cursor:
        return '''// .cursor/mcp.json (Cursor AI Workspace Settings)
{
  "mcpServers": {
    "cranetask": {
      "command": "node",
      "args": ["$serverPath"],
      "env": {
        "CRANETASK_API_KEY": "$effectiveKey",
        "CRANETASK_API_URL": "$apiUrl"
      }
    }
  }
}''';

      case _AgentPlatform.claudeDesktop:
        return '''// %APPDATA%\\Claude\\claude_desktop_config.json (Windows)
// ~/Library/Application Support/Claude/claude_desktop_config.json (macOS)
{
  "mcpServers": {
    "cranetask": {
      "command": "node",
      "args": ["$serverPath"],
      "env": {
        "CRANETASK_API_KEY": "$effectiveKey",
        "CRANETASK_API_URL": "$apiUrl"
      }
    }
  }
}''';

      case _AgentPlatform.claudeCli:
        return '''# Run in terminal to link CraneTask to Claude Code CLI
claude mcp add cranetask -e CRANETASK_API_KEY="$effectiveKey" -e CRANETASK_API_URL="$apiUrl" node "$serverPath"''';

      case _AgentPlatform.antigravity:
        return '''// Antigravity MCP Server Configuration
{
  "cranetask": {
    "command": "node",
    "args": ["$serverPath"],
    "env": {
      "CRANETASK_API_KEY": "$effectiveKey",
      "CRANETASK_API_URL": "$apiUrl"
    }
  }
}''';

      case _AgentPlatform.restApi:
        return '''# 1. Read Work Items (Epics, Stories, Bugs, Tasks)
curl -X GET "$apiUrl/boards/$effectiveBoardId/items" \\
  -H "Authorization: Bearer $effectiveKey"

# 2. Create User Story with Acceptance Criteria
curl -X POST "$apiUrl/boards/$effectiveBoardId/stories" \\
  -H "Authorization: Bearer $effectiveKey" \\
  -H "Content-Type: application/json" \\
  -d '{
    "title": "OAuth2 Social Login",
    "description": "As a developer, I want Google sign-in so users authenticate safely.",
    "priority": "high",
    "story_points": 5,
    "acceptance_criteria": [
      {"text": "Redirect to Google consent screen", "is_completed": false},
      {"text": "Persist profile in user_profiles", "is_completed": false}
    ]
  }'

# 3. Report a Bug from AI Agent or CI Pipeline
curl -X POST "$apiUrl/boards/$effectiveBoardId/bugs" \\
  -H "Authorization: Bearer $effectiveKey" \\
  -H "Content-Type: application/json" \\
  -d '{
    "title": "Uncaught TypeError: Cannot read property id of null",
    "description": "### Reproduction Steps\\n1. Open task details sheet\\n2. Click edit button while offline",
    "priority": "urgent",
    "tags": ["bug", "frontend", "regression"]
  }'

# 4. Advance Item Status to "In Progress" or "Done"
curl -X PATCH "$apiUrl/items/<ITEM_UUID>" \\
  -H "Authorization: Bearer $effectiveKey" \\
  -H "Content-Type: application/json" \\
  -d '{"status": "Done"}' ''';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final boardsAsync = ref.watch(allBoardsProvider);
    final boards = boardsAsync.valueOrNull ?? [];

    final activeKey = _customKeyController.text.trim();
    final effectiveBoardId =
        _selectedBoardId ?? (boards.isNotEmpty ? boards.first.id : '');
    final snippet = _getSnippet(_selectedPlatform, activeKey, effectiveBoardId);

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.smart_toy_rounded,
                    color: Theme.of(context).colorScheme.onSurface,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AI Coding Agents & IDE Integration',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Empower VS Code, Cursor, Claude, Antigravity, and AI agents to read and manage Stories, Epics, Bugs, and Tasks.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Capabilities Highlights
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'AI AGENT READ/WRITE CAPABILITIES',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _CapabilityBadge(
                        label: 'Epics',
                        description: 'Plan & track major milestones',
                        icon: Icons.shield_rounded,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      _CapabilityBadge(
                        label: 'Stories',
                        description: 'User stories & acceptance criteria',
                        icon: Icons.bookmark_rounded,
                        color: Color(0xFF0F766E),
                      ),
                      _CapabilityBadge(
                        label: 'Bugs',
                        description: 'Triage defects with stack traces',
                        icon: Icons.bug_report_rounded,
                        color: Color(0xFFE11D48),
                      ),
                      _CapabilityBadge(
                        label: 'Tasks',
                        description: 'Sub-tasks & Kanban status moves',
                        icon: Icons.check_circle_outline_rounded,
                        color: Color(0xFF3867B7),
                      ),
                      _CapabilityBadge(
                        label: 'Comments & Logs',
                        description: 'Post PR links & agent progress',
                        icon: Icons.chat_bubble_outline_rounded,
                        color: Color(0xFF64748B),
                      ),
                      _CapabilityBadge(
                        label: 'Attachments',
                        description: 'Upload error screenshots & specs',
                        icon: Icons.attach_file_rounded,
                        color: Color(0xFFB26A00),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Workspace Board and API Key Configuration Row
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth > 650;
                final boardDropdown = DropdownButtonFormField<String>(
                  initialValue:
                      _selectedBoardId ??
                      (boards.isNotEmpty ? boards.first.id : null),
                  decoration: InputDecoration(
                    labelText: 'Target Board / Project',
                    prefixIcon: const Icon(Icons.dashboard_outlined),
                    filled: true,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  items: [
                    ...boards.map(
                      (b) => DropdownMenuItem(
                        value: b.id,
                        child: Text(b.name, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (val) => setState(() => _selectedBoardId = val),
                );

                final keyField = TextField(
                  controller: _customKeyController,
                  decoration: InputDecoration(
                    labelText: 'Active API Key (ngn_live_...)',
                    prefixIcon: const Icon(Icons.key_rounded),
                    hintText: 'Click "Generate AI Key" or paste here',
                    filled: true,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                    suffixIcon:
                        activeKey.isNotEmpty
                            ? IconButton(
                              icon: const Icon(Icons.copy_rounded, size: 18),
                              tooltip: 'Copy API Key',
                              onPressed:
                                  () => _copyToClipboard(activeKey, 'API Key'),
                            )
                            : null,
                  ),
                  onChanged: (_) => setState(() {}),
                );

                if (isWide) {
                  return Row(
                    children: [
                      Expanded(child: boardDropdown),
                      const SizedBox(width: 14),
                      Expanded(child: keyField),
                    ],
                  );
                } else {
                  return Column(
                    children: [
                      boardDropdown,
                      const SizedBox(height: 12),
                      keyField,
                    ],
                  );
                }
              },
            ),
            const SizedBox(height: 12),

            // Action row: 1-click generate key
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _isGeneratingKey ? null : _generateAiKey,
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.onSurface,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon:
                      _isGeneratingKey
                          ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                          : const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: Text(
                    _isGeneratingKey
                        ? 'Generating...'
                        : '1-Click Generate AI Key',
                  ),
                ),
                if (effectiveBoardId.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed:
                        () => _copyToClipboard(effectiveBoardId, 'Board UUID'),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy Board ID'),
                  ),
              ],
            ),
            const SizedBox(height: 24),

            // Platform Selection Tabs
            Text(
              'PLATFORM CONFIGURATION',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _PlatformTab(
                    title: 'VS Code',
                    icon: Icons.code_rounded,
                    isSelected: _selectedPlatform == _AgentPlatform.vsCode,
                    onTap:
                        () => setState(
                          () => _selectedPlatform = _AgentPlatform.vsCode,
                        ),
                  ),
                  const SizedBox(width: 8),
                  _PlatformTab(
                    title: 'Cursor',
                    icon: Icons.terminal_rounded,
                    isSelected: _selectedPlatform == _AgentPlatform.cursor,
                    onTap:
                        () => setState(
                          () => _selectedPlatform = _AgentPlatform.cursor,
                        ),
                  ),
                  const SizedBox(width: 8),
                  _PlatformTab(
                    title: 'Claude Desktop',
                    icon: Icons.desktop_windows_rounded,
                    isSelected:
                        _selectedPlatform == _AgentPlatform.claudeDesktop,
                    onTap:
                        () => setState(
                          () =>
                              _selectedPlatform = _AgentPlatform.claudeDesktop,
                        ),
                  ),
                  const SizedBox(width: 8),
                  _PlatformTab(
                    title: 'Claude Code CLI',
                    icon: Icons.data_array_rounded,
                    isSelected: _selectedPlatform == _AgentPlatform.claudeCli,
                    onTap:
                        () => setState(
                          () => _selectedPlatform = _AgentPlatform.claudeCli,
                        ),
                  ),
                  const SizedBox(width: 8),
                  _PlatformTab(
                    title: 'Antigravity',
                    icon: Icons.all_inclusive_rounded,
                    isSelected: _selectedPlatform == _AgentPlatform.antigravity,
                    onTap:
                        () => setState(
                          () => _selectedPlatform = _AgentPlatform.antigravity,
                        ),
                  ),
                  const SizedBox(width: 8),
                  _PlatformTab(
                    title: 'REST API / cURL',
                    icon: Icons.http_rounded,
                    isSelected: _selectedPlatform == _AgentPlatform.restApi,
                    onTap:
                        () => setState(
                          () => _selectedPlatform = _AgentPlatform.restApi,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Snippet Code Box
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: Color(0xFF334155)),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _getPlatformHeaderLabel(_selectedPlatform),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.copy_rounded,
                            color: Colors.white70,
                            size: 18,
                          ),
                          tooltip: 'Copy Configuration Block',
                          onPressed:
                              () => _copyToClipboard(
                                snippet,
                                '${_getPlatformHeaderLabel(_selectedPlatform)} snippet',
                              ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      snippet,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        color: Color(0xFFF1F5F9),
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getPlatformHeaderLabel(_AgentPlatform platform) {
    switch (platform) {
      case _AgentPlatform.vsCode:
        return '.vscode/mcp.json';
      case _AgentPlatform.cursor:
        return '.cursor/mcp.json';
      case _AgentPlatform.claudeDesktop:
        return 'claude_desktop_config.json';
      case _AgentPlatform.claudeCli:
        return 'Claude CLI Command';
      case _AgentPlatform.antigravity:
        return 'Antigravity MCP Settings';
      case _AgentPlatform.restApi:
        return 'cURL Stories, Epics & Bugs';
    }
  }
}

class _CapabilityBadge extends StatelessWidget {
  const _CapabilityBadge({
    required this.label,
    required this.description,
    required this.icon,
    required this.color,
  });

  final String label;
  final String description;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.4 : 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '• $description',
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatformTab extends StatelessWidget {
  const _PlatformTab({
    required this.title,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color:
              isSelected
                  ? colorScheme.primary
                  : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color:
                  isSelected
                      ? colorScheme.onPrimary
                      : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color:
                    isSelected ? colorScheme.onPrimary : colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
