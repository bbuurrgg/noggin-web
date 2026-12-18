# CraneTask MCP Server

Model Context Protocol (MCP) connector for **CraneTask**, enabling AI assistants like Claude Desktop, Claude Code, Gemini CLI, Cursor, and Antigravity to read and write projects, lists, epics, user stories, bugs, and tasks directly in your CraneTask Supabase database.

For complete end-to-end integration instructions and ready-to-use presets, see the [AI & IDE Agent Integration Guide](../docs/AI_AGENT_INTEGRATION.md).

---

## Capabilities & Tools

### Workspace Tools
- `list_workspaces`: List all projects and lists with task and member counts.
- `get_workspace`: Retrieve columns/stages, members, and details for a project or list.
- `create_workspace`: Create a new project or list with custom or default stages (`Todo`, `In Progress`, `Done`).
- `delete_workspace`: Remove a project or list.

### Work Item Tools
- `list_items`: Query items with filters for `item_type` (`epic`, `story`, `bug`, `task`), `status`, `priority`, or `search`.
- `get_item`: Inspect full item details, Markdown narrative, acceptance criteria, child stories/tasks, and comments.
- `create_item`: Create Epics, User Stories, Bugs, or Tasks with estimates, parent links, and acceptance criteria checklists.
- `create_bug`: Dedicated bug reporting tool with reproduction steps, severity, and parent story links.
- `update_item`: Edit title, description, priority, story points, tags, or acceptance criteria.
- `move_item`: Move an item between stages (e.g. `Todo` → `In Progress` → `Done`).
- `delete_item`: Delete an item.
- `add_comment`: Post review notes, commit hashes, or activity comments to an item.
- `upload_attachment`: Upload error screenshots, build logs, or architecture diagrams to Supabase Storage.

---

## Configuration

### Authentication Methods

1. **API Key (Recommended)**:
   Generate a key in CraneTask (**Settings** → **AI Coding Agents & IDE Integration**). The MCP server sends it to
   the CraneTask REST API, which enforces the key's board restriction, read/write scope and your board role. No
   database credentials or passwords are stored in your MCP config.
   - `CRANETASK_API_KEY`: your `ngn_live_...` key.
   - `CRANETASK_API_URL`: the REST API base URL, e.g. `https://yourdomain.com/noggin/api/v1` (must be https,
     except `http://localhost`).
   - Creating and deleting workspaces is not available with API keys.

2. **User Account Authentication**:
   The server signs in as you, so Supabase row-level security limits it to the boards you can access.
   - `CRANETASK_USER_EMAIL`: Email of the user account.
   - `CRANETASK_USER_PASSWORD`: Password for the account.

3. **Service Role Key (Admin Bypass)**:
   - `SUPABASE_SERVICE_ROLE_KEY`: Supabase service role secret key. Grants unrestricted database access; use it
     only on a trusted server, never in a shared client config.

---

## Setup in AI Clients

### 1. Claude Desktop
Add to `%APPDATA%\Claude\claude_desktop_config.json`:

```json
{
  "mcpServers": {
    "cranetask": {
      "command": "node",
      "args": [
        "C:/Users/Burg-Home/Downloads/CraneTask/mcp-server/dist/index.js"
      ],
      "env": {
        "CRANETASK_USER_EMAIL": "your-account@email.com",
        "CRANETASK_USER_PASSWORD": "your-password"
      }
    }
  }
}
```

### 2. Gemini CLI / Antigravity / Claude Code
Run or configure:

```bash
node C:/Users/Burg-Home/Downloads/CraneTask/mcp-server/dist/index.js
```

---

## Building & Developing

```bash
cd mcp-server
npm install
npm run build
```

