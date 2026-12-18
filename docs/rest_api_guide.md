# Noggin REST API & External Integration Guide

The Noggin REST API allows external websites, customer portals, bug report forms, automated scripts, and AI agents to programmatically interact with your boards, stories, tasks, comments, and image attachments.

---

## 1. Getting Started & Starting the Server

The API server runs in Node.js / Express inside the `mcp-server/` directory.

### Build and Start
```bash
cd mcp-server
npm install
npm run build
npm run start:api
```

The API server will listen by default on `http://localhost:3000` (configurable via `PORT` environment variable).

### Health Check
```bash
curl http://localhost:3000/api/v1/health
```
**Response:**
```json
{
  "status": "ok",
  "version": "1.0.0",
  "timestamp": "2026-11-12T12:00:00.000Z"
}
```

---

## 2. Authentication

Requests to protected endpoints must include an API Key or Supabase JWT.

### Obtaining an API Key
1. In the Noggin app, open **Settings** (`/settings` or gear icon in the sidebar).
2. Scroll to the **API & Developers** section.
3. Click **Generate API Key**.
4. Enter a name (e.g. `Website Bug Reporter`), choose your workspace scope (**All Workspaces** or a specific **Board**), and select permissions (**Read & Write** or **Read Only**).
5. Copy the generated key (`ngn_live_...`). Save it immediately in a secure environment variable.

### Passing the API Key
You can pass the key in either of the following headers:
- `Authorization: Bearer ngn_live_abcdef123456...`
- `X-API-Key: ngn_live_abcdef123456...`

---

## 3. Image Upload Capabilities

The API supports both **Pre-save** (uploading an image before creating a story/task) and **Post-save** (uploading an image directly into an existing task).

### 3.1 Pre-save Image Upload (Recommended for Web Forms)
When building a contact form or issue submission widget, you can upload the image first to receive a permanent public hosted URL, and then include that URL in the story's `attachments` list.

**Endpoint:** `POST /api/v1/boards/:boardId/uploads`

#### Option A: Base64 JSON (Easiest in browser JavaScript)
```json
POST /api/v1/boards/11111111-2222-3333-4444-555555555555/uploads
Authorization: Bearer ngn_live_...
Content-Type: application/json

{
  "fileName": "screenshot.png",
  "mimeType": "image/png",
  "base64": "iVBORw0KGgoAAAANSUhEUgAA..."
}
```

#### Option B: Raw Binary Upload
```http
POST /api/v1/boards/11111111-2222-3333-4444-555555555555/uploads?fileName=screenshot.png
Authorization: Bearer ngn_live_...
Content-Type: image/png

<binary bytes>
```

**Response:**
```json
{
  "url": "https://hirwocyixlhjlsrlygiz.supabase.co/storage/v1/object/public/task-attachments/11111111-2222-3333-4444-555555555555/temp-upload/4a1f...screenshot.png",
  "fileName": "screenshot.png",
  "mimeType": "image/png",
  "size": 18452
}
```

---

### 3.2 Post-save Attachment Upload
Upload an image and automatically append it to an existing item's `attachments` list.

**Endpoint:** `POST /api/v1/items/:itemId/attachments`

```json
POST /api/v1/items/99999999-8888-7777-6666-555555555555/attachments
Authorization: Bearer ngn_live_...
Content-Type: application/json

{
  "fileName": "crash_log.jpg",
  "mimeType": "image/jpeg",
  "base64": "/9j/4AAQSkZJRgABAQ..."
}
```

**Response:**
```json
{
  "url": "https://hirwocyixlhjlsrlygiz.supabase.co/storage/v1/object/public/task-attachments/...",
  "attachments": [
    "https://hirwocyixlhjlsrlygiz.supabase.co/storage/v1/object/public/task-attachments/..."
  ]
}
```

---

## 4. Stories & Tasks Endpoints

### 4.1 Create a Story
**Endpoint:** `POST /api/v1/boards/:boardId/stories`

Creates a high-level Story item with story points, acceptance criteria, and optional attachments.

```bash
curl -X POST "http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/stories" \
  -H "Authorization: Bearer ngn_live_..." \
  -H "Content-Type: application/json" \
  -d '{
    "title": "Stripe Checkout Integration",
    "description": "Allow customers to pay via Apple Pay and credit card.",
    "story_points": 5,
    "acceptance_criteria": [
      "Apple Pay button renders on Safari",
      "Webhook logs success in database",
      "Receipt email is triggered"
    ],
    "attachments": [
      "https://hirwocyixlhjlsrlygiz.supabase.co/storage/v1/object/public/task-attachments/..."
    ]
  }'
```

**Response (`201 Created`):**
```json
{
  "item": {
    "id": "c1f7a28e-87a3-48b4-8e10-c4193b2a0fb2",
    "board_id": "YOUR_BOARD_ID",
    "title": "Stripe Checkout Integration",
    "description": "Allow customers to pay via Apple Pay and credit card.",
    "item_type": "story",
    "status": "todo",
    "priority": "medium",
    "story_points": 5,
    "acceptance_criteria": [
      {
        "id": "e93a8d11-...",
        "text": "Apple Pay button renders on Safari",
        "is_completed": false
      },
      {
        "id": "b182c129-...",
        "text": "Webhook logs success in database",
        "is_completed": false
      },
      {
        "id": "f5108a90-...",
        "text": "Receipt email is triggered",
        "is_completed": false
      }
    ],
    "attachments": [
      "https://hirwocyixlhjlsrlygiz.supabase.co/storage/v1/object/public/task-attachments/..."
    ],
    "created_at": "2026-11-12T12:30:00.000Z",
    "updated_at": "2026-11-12T12:30:00.000Z"
  }
}
```

---

### 4.2 Create Generic Item (Task, Story, or Epic)
**Endpoint:** `POST /api/v1/boards/:boardId/items`

```json
{
  "title": "Fix payment gateway timeout error",
  "description": "Occurs when customer cancels 3D Secure modal",
  "item_type": "task",
  "parent_task_id": "c1f7a28e-87a3-48b4-8e10-c4193b2a0fb2",
  "status": "in_progress",
  "priority": "high",
  "attachments": []
}
```

---

### 4.3 List Items in a Board
**Endpoint:** `GET /api/v1/boards/:boardId/items`

#### Query Parameters:
| Parameter | Type | Description |
|-----------|------|-------------|
| `item_type` | `string` | Filter by `story`, `task`, or `epic`. |
| `status` | `string` | Filter by status (`todo`, `in_progress`, `done`). |
| `priority` | `string` | Filter by `low`, `medium`, `high`, `urgent`. |
| `parent_task_id` | `string` | List subtasks belonging to a specific story. |
| `search` | `string` | Case-insensitive substring match on title/description. |
| `limit` | `number` | Default: 50. Max: 100. |
| `offset` | `number` | Pagination offset. |

**Example:**
```bash
curl "http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/items?item_type=story&status=todo" \
  -H "Authorization: Bearer ngn_live_..."
```

---

### 4.4 Get Single Item Details
**Endpoint:** `GET /api/v1/items/:itemId`

Returns full item details, along with its child tasks and recent comments.

**Response:**
```json
{
  "item": {
    "id": "c1f7a28e-87a3-48b4-8e10-c4193b2a0fb2",
    "title": "Stripe Checkout Integration",
    "item_type": "story",
    "attachments": [ "..." ],
    "child_tasks": [
      { "id": "...", "title": "Configure Stripe webhooks", "status": "todo" }
    ],
    "comments": [
      { "id": "...", "content": "Sandbox keys tested successfully." }
    ]
  }
}
```

---

### 4.5 Update an Item
**Endpoint:** `PATCH /api/v1/items/:itemId`

Supports partial updates to title, description, status, stage_id, story_points, acceptance_criteria, priority, attachments, and assignee.

```bash
curl -X PATCH "http://localhost:3000/api/v1/items/ITEM_ID" \
  -H "Authorization: Bearer ngn_live_..." \
  -H "Content-Type: application/json" \
  -d '{
    "status": "done",
    "story_points": 8
  }'
```

---

### 4.6 Delete an Item
**Endpoint:** `DELETE /api/v1/items/:itemId`

```bash
curl -X DELETE "http://localhost:3000/api/v1/items/ITEM_ID" \
  -H "Authorization: Bearer ngn_live_..."
```

---

## 5. Comments Endpoints

### 5.1 Add a Comment
**Endpoint:** `POST /api/v1/items/:itemId/comments`

```bash
curl -X POST "http://localhost:3000/api/v1/items/ITEM_ID/comments" \
  -H "Authorization: Bearer ngn_live_..." \
  -H "Content-Type: application/json" \
  -d '{
    "content": "Deployed to staging environment. Ready for QA testing."
  }'
```

### 5.2 List Comments
**Endpoint:** `GET /api/v1/items/:itemId/comments`

---

## 6. Full Website Integration Example (HTML + Vanilla JS)

Here is a ready-to-use snippet for a website customer feedback or bug report widget:

```html
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Report Issue to Noggin</title>
</head>
<body>
  <h2>Submit Feedback or Bug</h2>
  <form id="issueForm">
    <input type="text" id="title" placeholder="Summary" required><br><br>
    <textarea id="desc" placeholder="Details" rows="4"></textarea><br><br>
    <input type="file" id="screenshot" accept="image/*"><br><br>
    <button type="submit">Submit to Noggin</button>
  </form>

  <script>
    const NOGGIN_API = "http://localhost:3000/api/v1";
    const BOARD_ID = "YOUR_BOARD_ID";
    const API_KEY = "ngn_live_YOUR_KEY_HERE";

    document.getElementById("issueForm").addEventListener("submit", async (e) => {
      e.preventDefault();
      const title = document.getElementById("title").value;
      const desc = document.getElementById("desc").value;
      const file = document.getElementById("screenshot").files[0];

      let attachmentUrls = [];

      // 1. Upload image if provided (Pre-save)
      if (file) {
        const base64Data = await toBase64(file);
        const uploadRes = await fetch(`${NOGGIN_API}/boards/${BOARD_ID}/uploads`, {
          method: "POST",
          headers: {
            "Authorization": `Bearer ${API_KEY}`,
            "Content-Type": "application/json"
          },
          body: JSON.stringify({
            fileName: file.name,
            mimeType: file.type,
            base64: base64Data
          })
        });
        const uploadJson = await uploadRes.json();
        if (uploadJson.url) {
          attachmentUrls.push(uploadJson.url);
        }
      }

      // 2. Create the Story with the image attached
      const storyRes = await fetch(`${NOGGIN_API}/boards/${BOARD_ID}/stories`, {
        method: "POST",
        headers: {
          "Authorization": `Bearer ${API_KEY}`,
          "Content-Type": "application/json"
        },
        body: JSON.stringify({
          title: title,
          description: desc,
          story_points: 2,
          attachments: attachmentUrls
        })
      });

      const storyJson = await storyRes.json();
      alert(`Story created! ID: ${storyJson.item.id}`);
    });

    function toBase64(file) {
      return new Promise((resolve, reject) => {
        const reader = new FileReader();
        reader.readAsDataURL(file);
        reader.onload = () => resolve(reader.result.split(",")[1]);
        reader.onerror = error => reject(error);
      });
    }
  </script>
</body>
</html>
```

---

## 7. Model Context Protocol (MCP) Server

Noggin also provides an MCP server for AI coding assistants (Claude Desktop, Cursor, Gemini CLI):

```bash
cd mcp-server
npm run start:mcp
```

### Available MCP Tools:
- `list_boards`
- `list_items`
- `get_item`
- `create_item`
- `create_story`
- `update_item`
- `upload_attachment` (Direct Base64 file upload into Supabase Storage)
- `add_comment`
- `list_board_members`
- `list_stages`

