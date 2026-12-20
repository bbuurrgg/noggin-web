import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Copyable cURL and JavaScript examples for the most common API calls.
class ApiSnippetsCard extends StatefulWidget {
  const ApiSnippetsCard({super.key});

  @override
  State<ApiSnippetsCard> createState() => _ApiSnippetsCardState();
}

class _ApiSnippetsCardState extends State<ApiSnippetsCard> {
  int _selectedSnippetIndex = 0;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final snippets = [
      _CodeSnippet(
        title: '1. Create Story',
        curl:
            '''curl -X POST "http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/stories" \\
  -H "Authorization: Bearer YOUR_API_KEY" \\
  -H "Content-Type: application/json" \\
  -d '{
    "title": "Customer feedback widget",
    "description": "User requested export to PDF",
    "story_points": 3,
    "acceptance_criteria": ["PDF matches export design", "Handles UTF-8"]
  }\'''',
        js: '''const response = await fetch("http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/stories", {
  method: "POST",
  headers: {
    "Authorization": "Bearer YOUR_API_KEY",
    "Content-Type": "application/json"
  },
  body: JSON.stringify({
    title: "Customer feedback widget",
    description: "User requested export to PDF",
    story_points: 3,
    acceptance_criteria: ["PDF matches export design", "Handles UTF-8"]
  })
});
const data = await response.json();
console.log("Story created:", data.item.id);''',
      ),
      _CodeSnippet(
        title: '2. Upload Image (Pre-save)',
        curl: '''# Upload an image before creating the task to get a hosted URL
curl -X POST "http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/uploads" \\
  -H "Authorization: Bearer YOUR_API_KEY" \\
  -H "Content-Type: application/json" \\
  -d '{
    "fileName": "screenshot.png",
    "base64": "iVBORw0KGgoAAAANSUhEUgAA...",
    "mimeType": "image/png"
  }\'''',
        js: '''// Read file from an HTML <input type="file"> and upload
const reader = new FileReader();
reader.onload = async () => {
  const base64Data = reader.result.split(",")[1];
  const uploadRes = await fetch("http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/uploads", {
    method: "POST",
    headers: {
      "Authorization": "Bearer YOUR_API_KEY",
      "Content-Type": "application/json"
    },
    body: JSON.stringify({
      fileName: file.name,
      base64: base64Data,
      mimeType: file.type
    })
  });
  const { url } = await uploadRes.json();
  console.log("Uploaded image URL:", url);
};
reader.readAsDataURL(file);''',
      ),
      _CodeSnippet(
        title: '3. List Backlog Items',
        curl:
            '''curl -X GET "http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/items?item_type=story" \\
  -H "Authorization: Bearer YOUR_API_KEY"''',
        js: '''const res = await fetch("http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/items?item_type=story", {
  headers: {
    "Authorization": "Bearer YOUR_API_KEY"
  }
});
const { items } = await res.json();
console.log("Backlog stories:", items);''',
      ),
    ];

    final current = snippets[_selectedSnippetIndex];

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title and example picker share a line when there is room and
          // wrap onto two lines when there is not.
          Wrap(
            spacing: 16,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.terminal_rounded,
                    size: 20,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'API Integration Quick Reference',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: List.generate(
                  snippets.length,
                  (index) => ButtonSegment(
                    value: index,
                    label: Text(
                      snippets[index].title,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                selected: {_selectedSnippetIndex},
                onSelectionChanged: (set) {
                  setState(() => _selectedSnippetIndex = set.single);
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          _SnippetCodeBlock(language: 'cURL', code: current.curl),
          const SizedBox(height: 10),
          _SnippetCodeBlock(language: 'JavaScript fetch()', code: current.js),
        ],
      ),
    );
  }
}

class _CodeSnippet {
  const _CodeSnippet({
    required this.title,
    required this.curl,
    required this.js,
  });

  final String title;
  final String curl;
  final String js;
}

class _SnippetCodeBlock extends StatelessWidget {
  const _SnippetCodeBlock({required this.language, required this.code});

  final String language;
  final String code;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                language,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.primary,
                ),
              ),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: code));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('$language snippet copied!'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Copy',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            code,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
