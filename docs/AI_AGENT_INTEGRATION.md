# AI & IDE Agent Integration Guide

Connect external AI coding agents, IDEs (**VS Code**, **Cursor**, **Claude Desktop**, **Claude Code CLI**, and **Antigravity**), and automated CI/CD pipelines to CraneTask to read and write **Stories**, **Epics**, **Bugs**, and **Tasks**.

---

## 1. Overview & Architecture

CraneTask provides two integration layers for AI assistants:
1. **Model Context Protocol (MCP) Server (`mcp-server/dist/index.js`)**: Runs locally via `stdio` transport. It enables AI coding assistants in VS Code, Cursor, and Claude to call native tools for querying backlogs, writing user stories, filing bug reports with stack traces, updating progress, and uploading screenshots.
2. **REST API (`/api/v1/` via Node or PHP `api.php`)**: HTTP endpoints for webhooks, custom agents, scripts, and CI/CD pipelines.

```
┌────────────────────────────────────────────────────────┐
│     AI Assistants & IDEs (VS Code, Cursor, Claude)     │
└───────────┬────────────────────────────────┬───────────┘
            │ stdio (JSON-RPC)               │ HTTP (Bearer ngn_...)
            ▼                                ▼
┌───────────────────────┐        ┌───────────────────────┐
│  CraneTask MCP Server │        │  CraneTask REST API   │
│ (mcp-server/dist)     │        │  (Node / api.php)     │
└───────────┬───────────┘        └───────────┬───────────┘
            │                                │
            │      CRANETASK_API_KEY         │
            │   (SHA-256 token verification) │
            ▼                                ▼
┌────────────────────────────────────────────────────────┐
│          Supabase (Tasks, Epics, Stories, Bugs)        │
└────────────────────────────────────────────────────────┘
```

---

## 2. Generating an AI Agent API Key

1. Log into CraneTask and open **Settings** (gear icon in the navigation bar).
2. Locate the **"AI Coding Agents & IDE Integration"** section.
3. Select your target project board from the dropdown (or leave unassigned for all boards).
4. Click **"1-Click Generate AI Key"**.
5. Copy the generated secret key (starts with `ngn_live_...`).

> [!NOTE]
> CraneTask hashes API keys with SHA-256 before saving to the database. The MCP server sends `CRANETASK_API_KEY` to the REST API at `CRANETASK_API_URL`, which checks the key and your board role on every request. No passwords or database keys are needed.

---

## 3. IDE Setup Instructions

### A. VS Code (Cline, Roo Code, Continue, or native MCP)
Create or open `.vscode/mcp.json` in your repository:

```json
{
  "mcpServers": {
    "cranetask": {
      "command": "node",
      "args": ["<PATH_TO_CRANETASK>/mcp-server/dist/index.js"],
      "env": {
        "CRANETASK_API_KEY": "ngn_live_YOUR_KEY_HERE",
        "CRANETASK_API_URL": "https://yourdomain.com/noggin/api/v1"
      }
    }
  }
}
```

### B. Cursor
Create or open `.cursor/mcp.json` in your project root with the same JSON configuration block. Cursor will automatically detect the CraneTask tools in Composer and Chat.

### C. Claude Desktop
Add the following to your Claude Desktop configuration file:
- **Windows**: `%APPDATA%\Claude\claude_desktop_config.json`
- **macOS**: `~/Library/Application Support/Claude/claude_desktop_config.json`

```json
{
  "mcpServers": {
    "cranetask": {
      "command": "node",
      "args": ["C:/Users/Burg-Home/Downloads/CraneTask/mcp-server/dist/index.js"],
      "env": {
        "CRANETASK_API_KEY": "ngn_live_YOUR_KEY_HERE",
        "CRANETASK_API_URL": "https://yourdomain.com/noggin/api/v1"
      }
    }
  }
}
```

### D. Claude Code (CLI)
Run a single command in your terminal:

```bash
claude mcp add cranetask -e CRANETASK_API_KEY="ngn_live_YOUR_KEY_HERE" -e CRANETASK_API_URL="https://yourdomain.com/noggin/api/v1" node "<PATH_TO_CRANETASK>/mcp-server/dist/index.js"
```

### E. Antigravity
Add the server entry to your Antigravity MCP settings:

```json
{
  "cranetask": {
    "command": "node",
    "args": ["<PATH_TO_CRANETASK>/mcp-server/dist/index.js"],
    "env": {
      "CRANETASK_API_KEY": "ngn_live_YOUR_KEY_HERE",
      "CRANETASK_API_URL": "https://yourdomain.com/noggin/api/v1"
    }
  }
}
```

---

## 4. MCP Tools Reference

| Tool Name | Parameters | Purpose |
| :--- | :--- | :--- |
| `list_items` | `workspace_id`, `item_type` (`epic`, `story`, `bug`, `task`), `status`, `priority`, `search` | Query items with optional filters. |
| `get_item` | `item_id` | Retrieve full details, acceptance criteria, child items, and comments. |
| `create_item` | `workspace_id`, `title`, `item_type`, `description`, `status`, `priority`, `story_points`, `acceptance_criteria`, `tags` | Create an Epic, User Story, Bug, or Task with Markdown narrative. |
| `create_bug` | `workspace_id`, `title`, `description`, `priority`, `status`, `parent_story_id`, `tags` | Dedicated tool for filing bugs with reproduction steps and stack traces. |
| `update_item` | `item_id`, `title`, `description`, `status`, `priority`, `story_points`, `acceptance_criteria`, `tags` | Update existing work items. |
| `move_item` | `item_id`, `new_status` | Move an item across Kanban stages (e.g., `Todo` → `In Progress` → `Done`). |
| `delete_item` | `item_id` | Delete an item permanently. |
| `add_comment` | `item_id`, `workspace_id`, `comment` | Post progress updates, commit hashes, or pull request links. |
| `upload_attachment` | `workspace_id`, `item_id`, `file_name`, `base64_data`, `content_type` | Upload error screenshots, build logs, or architecture diagrams to Supabase Storage. |

---

## 5. REST API / cURL Examples

All endpoints accept authentication via:
- Header: `Authorization: Bearer ngn_live_...` or `X-API-Key: ngn_live_...`
- Query-string keys are not accepted (they leak into server and proxy logs).

### 1. Read Backlog Items
```bash
curl -X GET "https://yourdomain.com/noggin/api/v1/boards/<BOARD_ID>/items?item_type=story" \
  -H "Authorization: Bearer ngn_live_..."
```

### 2. Create a User Story
```bash
curl -X POST "https://yourdomain.com/noggin/api/v1/boards/<BOARD_ID>/stories" \
  -H "Authorization: Bearer ngn_live_..." \
  -H "Content-Type: application/json" \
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
```

### 3. File a Bug Report
```bash
curl -X POST "https://yourdomain.com/noggin/api/v1/boards/<BOARD_ID>/bugs" \
  -H "Authorization: Bearer ngn_live_..." \
  -H "Content-Type: application/json" \
  -d '{
    "title": "Uncaught TypeError: Cannot read property id of null",
    "description": "### Reproduction Steps\n1. Open task details sheet\n2. Click edit button while offline",
    "priority": "urgent",
    "tags": ["bug", "frontend", "regression"]
  }'
```

### 4. Advance Status
```bash
curl -X PATCH "https://yourdomain.com/noggin/api/v1/items/<ITEM_UUID>" \
  -H "Authorization: Bearer ngn_live_..." \
  -H "Content-Type: application/json" \
  -d '{"status": "Done"}'
```

---

## 6. Example AI Prompts

Once configured, instruct your agent in chat:

- *"Inspect the open stories on my CraneTask board and summarize what's planned for this sprint."*
- *"Decompose Epic #12 into 3 technical user stories with acceptance criteria checklists."*
- *"The build failed with a NullPointerException in `task_editor_sheet.dart:185`. File a high-priority bug report in CraneTask with reproduction steps."*
- *"I have implemented the bug fix. Move bug `<uuid>` to 'Done' and add a comment with the commit message."*
