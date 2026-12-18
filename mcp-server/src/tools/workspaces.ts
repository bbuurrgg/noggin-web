import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { z } from 'zod';
import { runTool } from './result.js';

const DEFAULT_STAGES = ['Todo', 'In Progress', 'Done'];

export function registerWorkspaceTools(server: McpServer) {
  server.tool(
    'list_workspaces',
    'List the CraneTask projects and lists you can access.',
    {
      type: z.enum(['all', 'project', 'list']).optional().describe('Filter by board type: project, list, or all'),
      search: z.string().optional().describe('Search query for workspace name'),
    },
    ({ type = 'all', search }) => runTool((backend) => backend.listWorkspaces({ type, search }))
  );

  server.tool(
    'get_workspace',
    'Get detailed information about a specific project or list, including its stages/columns.',
    {
      workspace_id: z.string().uuid().describe('The UUID of the project or list'),
    },
    ({ workspace_id }) => runTool((backend) => backend.getWorkspace(workspace_id))
  );

  server.tool(
    'create_workspace',
    'Create a new Project (Kanban/Canvas) or List in CraneTask with standard stages. Not available with API keys.',
    {
      name: z.string().min(1).max(64).describe('Name of the project or list'),
      board_type: z.enum(['project', 'list']).default('project').describe('Type of workspace: "project" (default) or "list"'),
      stages: z.array(z.string().min(1).max(64)).optional().describe('Custom stages/columns (defaults to ["Todo", "In Progress", "Done"])'),
    },
    ({ name, board_type = 'project', stages }) =>
      runTool(async (backend) => {
        const resolvedStages = stages && stages.length > 0 ? stages : DEFAULT_STAGES;
        const board = await backend.createWorkspace({ name, board_type, stages: resolvedStages });
        return `Created ${board_type} "${name}" (ID: ${board.id}) with stages: ${resolvedStages.join(', ')}`;
      })
  );

  server.tool(
    'delete_workspace',
    'Permanently delete a project or list and its tasks (owner only). Not available with API keys.',
    {
      workspace_id: z.string().uuid().describe('The UUID of the project or list to delete'),
    },
    ({ workspace_id }) =>
      runTool(async (backend) => {
        await backend.deleteWorkspace(workspace_id);
        return `Workspace ${workspace_id} deleted.`;
      })
  );
}
