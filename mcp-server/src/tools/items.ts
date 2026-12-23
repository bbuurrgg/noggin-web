import crypto from 'crypto';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { z } from 'zod';
import { AcceptanceCriterion } from '../backend/index.js';
import { runTool } from './result.js';

const itemTypes = ['task', 'story', 'epic', 'bug'] as const;
const priorities = ['low', 'medium', 'high', 'urgent'] as const;

const acceptanceCriterionSchema = z.object({
  id: z.string().optional(),
  text: z.string().min(1).describe('Acceptance criteria requirement text'),
  is_completed: z.boolean().default(false),
});

function normaliseCriteria(criteria: z.infer<typeof acceptanceCriterionSchema>[]): AcceptanceCriterion[] {
  return criteria.map((c) => ({
    id: c.id || `crit-${crypto.randomUUID()}`,
    text: c.text,
    is_completed: c.is_completed ?? false,
  }));
}

export function registerItemTools(server: McpServer) {
  server.tool(
    'list_items',
    'List work items in a workspace with optional filters for type (epic, story, bug, task), status/column, or priority.',
    {
      workspace_id: z.string().uuid().describe('The UUID of the project or list'),
      item_type: z.enum(itemTypes).optional().describe('Filter by item type'),
      status: z.string().optional().describe('Filter by stage name (e.g. "To Do", "In Progress", "Done")'),
      priority: z.enum(priorities).optional().describe('Filter by priority'),
      parent_task_id: z.string().uuid().optional().describe('Filter child items belonging to a specific Story or Epic UUID'),
      search: z.string().optional().describe('Keyword search in title or description'),
    },
    ({ workspace_id, ...filters }) => runTool((backend) => backend.listItems(workspace_id, filters))
  );

  server.tool(
    'get_item',
    'Fetch full details of an item (Epic, User Story, Bug or Task) including description, acceptance criteria, comments, and child items.',
    {
      item_id: z.string().uuid().describe('The UUID of the item'),
    },
    ({ item_id }) => runTool((backend) => backend.getItem(item_id))
  );

  server.tool(
    'create_item',
    'Create a new Epic, User Story, Bug, or Task in CraneTask with Markdown description, priority, and acceptance criteria.',
    {
      workspace_id: z.string().uuid().describe('UUID of the project or list'),
      title: z.string().min(1).max(160).describe('Title of the item'),
      item_type: z.enum(itemTypes).default('task').describe('Type of item: "epic", "story", "bug", or "task"'),
      description: z.string().optional().describe('Markdown narrative or details for the item'),
      status: z.string().optional().describe('Stage name (e.g. "To Do", "In Progress", "Done"). Omit to use the board\'s first stage.'),
      priority: z.enum(priorities).default('medium').describe('Priority level'),
      story_points: z.number().int().optional().describe('Estimate (e.g. 1, 2, 3, 5, 8, 13)'),
      parent_task_id: z.string().uuid().optional().describe('Parent Story or Epic UUID'),
      acceptance_criteria: z.array(acceptanceCriterionSchema).optional().describe('Checklist of acceptance criteria'),
      tags: z.array(z.string()).optional().describe('Tags/labels for filtering'),
      due_at: z.string().datetime({ offset: true }).optional().describe('Due date in ISO-8601 format (e.g. "2026-11-20T18:00:00Z")'),
    },
    ({ workspace_id, acceptance_criteria, item_type = 'task', priority = 'medium', ...rest }) =>
      runTool(async (backend) => {
        const item = await backend.createItem(workspace_id, {
          ...rest,
          item_type,
          priority,
          acceptance_criteria: acceptance_criteria ? normaliseCriteria(acceptance_criteria) : undefined,
        });
        return `Created ${item_type} "${item.title}" (ID: ${item.id}) in stage "${item.status}"`;
      })
  );

  server.tool(
    'create_bug',
    'Report a new bug or defect in CraneTask with reproduction steps, severity/priority, optional logs or stack trace, and optional parent story/epic.',
    {
      workspace_id: z.string().uuid().describe('UUID of the project or list'),
      title: z.string().min(1).max(160).describe('Bug summary or error message'),
      description: z.string().optional().describe('Reproduction steps, expected vs actual behavior, error logs (Markdown supported)'),
      priority: z.enum(priorities).default('high').describe('Bug severity / priority level'),
      status: z.string().optional().describe('Initial stage name (e.g. "To Do", "In Progress"). Omit to use the board\'s first stage.'),
      parent_story_id: z.string().uuid().optional().describe('Parent Story or Epic UUID associated with this bug'),
      tags: z.array(z.string()).optional().describe('Tags for categorizing the bug (e.g. ["frontend", "regression"])'),
      due_at: z.string().datetime({ offset: true }).optional().describe('Target resolution date in ISO-8601 format'),
    },
    ({ workspace_id, parent_story_id, tags = [], priority = 'high', ...rest }) =>
      runTool(async (backend) => {
        const item = await backend.createItem(workspace_id, {
          ...rest,
          item_type: 'bug',
          priority,
          parent_task_id: parent_story_id,
          tags: Array.from(new Set([...tags, 'bug'])),
        });
        return `Bug report created: "${item.title}" (ID: ${item.id}) in stage "${item.status}" with priority "${priority}"`;
      })
  );

  server.tool(
    'update_item',
    'Update an existing Epic, Story, Bug or Task (title, description, status, priority, story points, acceptance criteria).',
    {
      item_id: z.string().uuid().describe('The UUID of the item to update'),
      title: z.string().min(1).max(160).optional(),
      description: z.string().optional(),
      status: z.string().optional(),
      priority: z.enum(priorities).optional(),
      story_points: z.number().int().nullable().optional(),
      parent_task_id: z.string().uuid().nullable().optional(),
      acceptance_criteria: z.array(acceptanceCriterionSchema).optional(),
      tags: z.array(z.string()).optional(),
      due_at: z.string().datetime({ offset: true }).nullable().optional(),
    },
    ({ item_id, acceptance_criteria, ...patch }) =>
      runTool(async (backend) => {
        const item = await backend.updateItem(item_id, {
          ...patch,
          ...(acceptance_criteria ? { acceptance_criteria: normaliseCriteria(acceptance_criteria) } : {}),
        });
        return `Updated item "${item.title}".`;
      })
  );

  server.tool(
    'move_item',
    'Move an item to a different Kanban stage/column (e.g. "In Progress" or "Done").',
    {
      item_id: z.string().uuid().describe('The UUID of the item to move'),
      new_status: z.string().min(1).describe('Target column name (e.g. "In Progress", "Done")'),
    },
    ({ item_id, new_status }) =>
      runTool(async (backend) => {
        const item = await backend.updateItem(item_id, { status: new_status });
        return `Moved "${item.title}" to "${item.status}".`;
      })
  );

  server.tool(
    'resolve_item',
    "Mark an item as done: move it to its board's done stage. Item details show ready_to_resolve once a story's criteria and children, or an epic's stories, are all done.",
    {
      item_id: z.string().uuid().describe('The UUID of the item to resolve'),
    },
    ({ item_id }) =>
      runTool(async (backend) => {
        const item = await backend.resolveItem(item_id);
        return `Resolved "${item.title}": it is now in "${item.status}".`;
      })
  );

  server.tool(
    'delete_item',
    'Permanently delete a task, story, bug or epic.',
    {
      item_id: z.string().uuid().describe('The UUID of the item to delete'),
    },
    ({ item_id }) =>
      runTool(async (backend) => {
        await backend.deleteItem(item_id);
        return `Item ${item_id} deleted.`;
      })
  );

  server.tool(
    'add_comment',
    'Add an activity comment or status update to an item.',
    {
      item_id: z.string().uuid().describe('The UUID of the task or story'),
      workspace_id: z.string().uuid().optional().describe('Deprecated: the workspace is derived from the item'),
      comment: z.string().min(1).max(2000).describe('Comment body text'),
    },
    ({ item_id, comment }) =>
      runTool(async (backend) => {
        await backend.addComment(item_id, comment);
        return `Comment added to item ${item_id}.`;
      })
  );

  server.tool(
    'upload_attachment',
    'Upload an image (PNG, JPEG, GIF or WebP, up to 10 MB) and optionally attach it to an item.',
    {
      workspace_id: z.string().uuid().describe('The UUID of the workspace/board'),
      item_id: z.string().uuid().optional().describe('Optional UUID of the item to attach the image to'),
      file_name: z.string().min(1).describe('File name with extension (e.g. "ui_spec.png")'),
      base64_data: z.string().min(1).describe('Base64-encoded image data (a data: URL prefix is accepted)'),
    },
    ({ workspace_id, item_id, file_name, base64_data }) =>
      runTool(async (backend) => {
        const bytes = Buffer.from(base64_data.replace(/^data:[^;]+;base64,/, ''), 'base64');
        const url = await backend.uploadImage(workspace_id, bytes, file_name);
        if (item_id) {
          const item = await backend.getItem(item_id);
          const existing = Array.isArray(item.attachment_urls) ? (item.attachment_urls as string[]) : [];
          await backend.updateItem(item_id, { attachment_urls: [...existing, url] });
        }
        return { success: true, url, item_id: item_id ?? null, file_name };
      })
  );
}
