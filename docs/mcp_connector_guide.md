# CraneTask MCP Connector Guide

The **CraneTask MCP (Model Context Protocol) Server** allows AI assistants like Claude Desktop, Claude Code, Gemini CLI, Cursor, and Antigravity to directly inspect, manage, and automate your CraneTask boards, lists, epics, user stories, and tasks.

Because CraneTask syncs via **Supabase Realtime**, any workspace, story, or task created or modified by an AI assistant immediately updates live in your Flutter app without requiring a page refresh.

---

## 1. Quick Setup & Configuration

### Prerequisites
- Node.js (v18+) installed (`node -v`)
- The MCP server built in `mcp-server/dist/index.js` (already built via `npm run build`)

### Connection Settings
The MCP server uses standard `stdio` transport. Point your AI client to Node and the compiled `index.js` script path:

- **Command**: `node`
- **Script Path**: `C:/Users/Burg-Home/Downloads/CraneTask/mcp-server/dist/index.js`

### Environment Variables
Configure these variables in your MCP client:

| Environment Variable | Description | Default (if omitted) |
| :--- | :--- | :--- |
| `CRANETASK_API_KEY` | **(Recommended)** API key from Settings → AI Coding Agents. | — |
| `CRANETASK_API_URL` | **(Required with an API key)** REST API base URL, e.g. `https://yourdomain.com/noggin/api/v1`. | — |
| `CRANETASK_USER_EMAIL` | Your CraneTask account email (alternative to an API key). | — |
| `CRANETASK_USER_PASSWORD` | Your CraneTask account password (alternative to an API key). | — |
| `SUPABASE_URL` | Supabase backend URL. | `https://hirwocyixlhjlsrlygiz.supabase.co` |
| `SUPABASE_ANON_KEY` | Public Supabase anon key. | Project default key |
| `SUPABASE_SERVICE_ROLE_KEY` | *(Optional)* Service role key for admin-level bypass. | — |

> [!TIP]
> Supplying `CRANETASK_USER_EMAIL` and `CRANETASK_USER_PASSWORD` ensures that all tasks, comments, and audit records created by the AI are properly attributed to your user profile and respect your project permissions.

---

## 2. Client Setup Guides

### A. Claude Desktop
1. Open `%APPDATA%\Claude\claude_desktop_config.json` in a text editor (or click **Settings → Developer → Edit Config** in Claude Desktop).
2. Add the `cranetask` entry under `mcpServers`:

```json
{
  "mcpServers": {
    "cranetask": {
      "command": "node",
      "args": [
        "C:/Users/Burg-Home/Downloads/CraneTask/mcp-server/dist/index.js"
      ],
      "env": {
        "CRANETASK_USER_EMAIL": "your-email@example.com",
        "CRANETASK_USER_PASSWORD": "your-password"
      }
    }
  }
}
```
3. Restart Claude Desktop. The hammer icon (`🛠️`) will display the CraneTask tools.

---

### B. Claude Code (CLI)
Add the server using the `claude mcp` CLI command:

```bash
claude mcp add cranetask node C:/Users/Burg-Home/Downloads/CraneTask/mcp-server/dist/index.js -e CRANETASK_USER_EMAIL=your-email@example.com -e CRANETASK_USER_PASSWORD=your-password
```

---

### C. Gemini CLI / Antigravity / Cursor
In your client's MCP configuration settings (`mcp_config.json` or `.cursor/mcp.json`):

```json
{
  "mcpServers": {
    "cranetask": {
      "command": "node",
      "args": [
        "C:/Users/Burg-Home/Downloads/CraneTask/mcp-server/dist/index.js"
      ],
      "env": {
        "CRANETASK_USER_EMAIL": "your-email@example.com",
        "CRANETASK_USER_PASSWORD": "your-password"
      }
    }
  }
}
```

---

## 3. Available Tools Reference

### Workspace Tools
| Tool Name | Operation | Description | Parameters |
| :--- | :--- | :--- | :--- |
| `list_workspaces` | Read | Lists all projects & lists. | `type` (`"all"`, `"project"`, `"list"`), `search` (keyword) |
| `get_workspace` | Read | Details on a project, including columns/stages and members. | `workspace_id` (UUID) |
| `create_workspace` | Write | Creates a new Project or List with custom or standard stages (`Todo`, `In Progress`, `Done`). | `name` (string), `board_type` (`"project"` or `"list"`), `stages` (optional string array) |
| `delete_workspace` | Write | Permanently deletes a workspace and cascades its tasks. | `workspace_id` (UUID) |

### Work Item Tools
| Tool Name | Operation | Description | Parameters |
| :--- | :--- | :--- | :--- |
| `list_items` | Read | Queries items across columns and types. | `workspace_id` (UUID), `item_type` (`"epic"`, `"story"`, `"task"`), `status` (stage name), `priority`, `parent_task_id`, `search` |
| `get_item` | Read | Fetches full item details: description, acceptance criteria, child tasks, and comments. | `item_id` (UUID) |
| `create_item` | Write | Creates an Epic, User Story, or Task with parent links, story points, and acceptance criteria. | `workspace_id`, `title`, `item_type`, `description` (Markdown), `status`, `priority`, `story_points`, `parent_task_id`, `acceptance_criteria`, `tags`, `due_at` |
| `update_item` | Write | Modifies an existing item's title, description, priority, story points, tags, or acceptance criteria. | `item_id`, `title`, `description`, `status`, `priority`, `story_points`, `parent_task_id`, `acceptance_criteria`, `tags`, `due_at` |
| `move_item` | Write | Moves an item to another column/stage. | `item_id` (UUID), `new_status` (target stage name) |
| `delete_item` | Write | Deletes an item from the board. | `item_id` (UUID) |
| `add_comment` | Write | Adds an activity or discussion note to an item. | `item_id` (UUID), `workspace_id` (UUID), `comment` (text) |

---

## 4. Example AI Prompts

### Reading & Triage
- *"List all my CraneTask projects and show me what's currently in the 'In Progress' column."*
- *"Find all high or urgent priority bugs in project '1Cebu Courts And Clubs'."*
- *"Show me the details, acceptance criteria, and child stories for Epic #3."*

### Planning & Decomposition
- *"I need to implement Google OAuth authentication. In project 'Mobile App Redesign', create an Epic called 'Google Sign-In Integration', then create 2 User Stories under it with acceptance criteria checklist items and story points."*
- *"Create a task called 'Write API Documentation' in the 'Todo' column with high priority and due this Friday."*

### Execution & Standups
- *"Move the 'Stripe Webhook' story to 'Done' and post a comment saying all automated tests passed."*
- *"Check the first two acceptance criteria on User Story 'User Profile Editing' as completed."*

---

## 5. Maintenance & Rebuilding

If you edit or extend the tools in `mcp-server/src/`:

```bash
cd mcp-server
npm run build
```

This compiles TypeScript files from `src/` into `dist/`. Restart your AI client (e.g. Claude Desktop) to load updated tools.

