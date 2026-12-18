#!/usr/bin/env node

import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import { registerWorkspaceTools } from './tools/workspaces.js';
import { registerItemTools } from './tools/items.js';

const server = new McpServer({
  name: 'cranetask',
  version: '1.0.0',
});

// Register workspace and item management tools
registerWorkspaceTools(server);
registerItemTools(server);

async function main() {
  const transport = new StdioServerTransport();
  await server.connect(transport);
  console.error('[CraneTask MCP Server] Running on stdio transport');
}

main().catch((error) => {
  console.error('[CraneTask MCP Server] Fatal error:', error);
  process.exit(1);
});

