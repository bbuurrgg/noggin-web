# Noggin REST API & External Integration Guide

The Noggin REST API allows external websites, customer portals, bug report forms, automated scripts, and AI agents to programmatically interact with your boards, stories, tasks, comments, and image attachments.

---

## 1. Getting Started

The API is a Supabase Edge Function (`supabase/functions/api`). Call it at
your site's public address, which forwards to the function:

```
https://yourdomain.com/noggin/api/v1
```

The function's own address, `https://<project-ref>.supabase.co/functions/v1/api/v1`,
works the same way. The examples below use `$NOGGIN_API` for either.

### Health Check
```bash
curl "$NOGGIN_API/health"
```
**Response:**
```json
{
  "status": "ok",
  "service": "noggin-api",
  "version": "3.0.0",
  "timestamp": "2026-12-22T12:00:00.000Z"
}
```

---

## 2. Authentication

Requests to protected endpoints must include an API Key or Supabase JWT.

### Obtaining an API Key
1. In the Noggin app, open **Settings** (`/settings` or gear icon in the sidebar).
2. Scroll to the **API & Developers** section.
3. Click **Generate API Key**.
4. Enter a name (e.g. `Website Bug Reporter`), choose your workspace scope (**All Workspaces** or a specific **Board**), select permissions (**Read & Write** or **Read Only**), and choose when the key expires (30 days, 90 days, 1 year or never).
5. Copy the generated key (`ngn_live_...`). Save it immediately in a secure environment variable.

A key can later be renamed, revoked or given an earlier expiry, but not
extended or given other permissions: create a new key instead. **Activity** on
a key in Settings lists its last 50 requests (method, path, status, IP and
time); history is kept for 90 days.

### Passing the API Key
You can pass the key in either of the following headers:
- `Authorization: Bearer ngn_live_abcdef123456...`
- `X-API-Key: ngn_live_abcdef123456...`

### Limits and key errors
Each key may make **120 requests a minute**. Every response to a key request
carries `X-RateLimit-Limit` and `X-RateLimit-Remaining`. Over the limit, the
API answers:

```http
HTTP/1.1 429 Too Many Requests
Retry-After: 23

{ "error": "TooManyRequests", "message": "This API key is limited to 120 requests a minute. Retry in 23 seconds." }
```

Wait `Retry-After` seconds before retrying. Other key errors are `401`:
`Invalid or revoked API key.` and `This API key has expired.`

### Access errors
Reading needs any role on the board; creating, editing, commenting and
deleting need owner or editor.

| Status | `message` | When |
|--------|-----------|------|
| `404` | `Board not found.` / `Item not found.` | The board or item does not exist, **or you have no access to it**. The API does not say which, so ids of other people's boards reveal nothing. |
| `403` | `This API key is not authorised for this board.` | The key is limited to a different board |
| `403` | `This API key has read-only permission.` | A read-only key tried to change something |
| `403` | `You have view-only access to this board.` | You are a viewer on the board and tried to change something |

---

## 3. Image Upload Capabilities

The API supports both **Pre-save** (uploading an image before creating a story/task) and **Post-save** (uploading an image directly into an existing task).

**Attachments are private.** An attachment `url` identifies a file and is what
you store on an item, but it does not open the file. To view or download a
file, use a `download_url`: a signed link that works for one hour
(`download_url_expires_in`, in seconds). Uploads return one, and
`GET /api/v1/items/:itemId/attachments` (section 3.3) returns fresh ones for
every attachment on an item. Accepted types: PNG, JPEG, GIF and WebP, up to
10 MB.

Upload errors (the type is read from the file's content, not its name):

| Status | `error` | When |
|--------|---------|------|
| `400` | `BadRequest` | No image data, or data that is not valid base64 |
| `413` | `PayloadTooLarge` | The image is over 10 MB |
| `415` | `UnsupportedMediaType` | The file is not a PNG, JPEG, GIF or WebP image |

### 3.1 Pre-save Image Upload (Recommended for Web Forms)
When building a contact form or issue submission widget, you can upload the image first to receive its attachment URL, and then include that URL in the story's `attachments` list.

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
  "url": "https://hirwocyixlhjlsrlygiz.supabase.co/storage/v1/object/public/task-attachments/11111111-2222-3333-4444-555555555555/pre_uploads/4a1f....png",
  "download_url": "https://hirwocyixlhjlsrlygiz.supabase.co/storage/v1/object/sign/task-attachments/11111111-2222-3333-4444-555555555555/pre_uploads/4a1f....png?token=...",
  "download_url_expires_in": 3600,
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
  "download_url": "https://hirwocyixlhjlsrlygiz.supabase.co/storage/v1/object/sign/task-attachments/...?token=...",
  "download_url_expires_in": 3600,
  "item": { "...": "..." }
}
```

---

### 3.3 Get Links to an Item's Attachments

**Endpoint:** `GET /api/v1/items/:itemId/attachments`

Returns a signed `download_url` for each attachment. Links to outside sites
are returned unchanged; a stored file from another board gets
`"download_url": null`.

```json
{
  "attachments": [
    {
      "url": "https://hirwocyixlhjlsrlygiz.supabase.co/storage/v1/object/public/task-attachments/...",
      "download_url": "https://hirwocyixlhjlsrlygiz.supabase.co/storage/v1/object/sign/task-attachments/...?token=..."
    }
  ],
  "count": 1,
  "download_url_expires_in": 3600
}
```

---

## 4. Stories & Tasks Endpoints

**Stages.** Every item is in one of its board's stages (columns). When you
create or move an item, give either:

- `stage_id`: a stage id from `GET /api/v1/boards/:boardId` (`board.stages`), or
- `stage` (or the older name `status`): a stage name, such as
  `"In Progress"` (case and extra spaces are ignored).

With neither, a new item goes into the board's first stage. Responses carry
`stage_id` and `status` (the stage's current name, for reading only), plus:

- `is_done`: whether the item is in its board's done stage. Each board has
  one; `GET /api/v1/boards/:boardId` gives it as `done_stage_id` and marks
  it with `is_done` in `stages`.
- `ready_to_resolve`: whether a story's acceptance criteria and child items,
  or an epic's child stories, are all done, so it can be resolved
  (section 4.6).

**Rules checked for every item**, whichever client sends it. A request that
breaks one gets `400` with a message saying what was wrong:

- the stage must be on the item's board (`There is no stage named "Todo" on this board.`);
- `parent_task_id` must be an item on the same board, and not the item itself or one of its children;
- items cannot move to another board.

### 4.1 Create a Story
**Endpoint:** `POST /api/v1/boards/:boardId/stories`

Creates a high-level Story item with story points, acceptance criteria, and optional attachments.

```bash
curl -X POST "$NOGGIN_API/boards/YOUR_BOARD_ID/stories" \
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
    "stage_id": "5d0c2f9e-...",
    "status": "To Do",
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
  "status": "In Progress",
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
| `item_type` | `string` | Filter by `story`, `task`, `bug` or `epic`. |
| `stage_id` | `string` | Filter by stage id. |
| `stage` | `string` | Filter by stage name, ignoring case (e.g. `in progress`); `status` is accepted too. An unknown name is a `400`. |
| `priority` | `string` | Filter by `low`, `medium`, `high`, `urgent`. |
| `parent_task_id` | `string` | List subtasks belonging to a specific story. |
| `search` | `string` | Case-insensitive substring match on title/description. |
| `limit` | `number` | Default: 100. Max: 500. |
| `offset` | `number` | Pagination offset. |

**Example:**
```bash
curl "$NOGGIN_API/boards/YOUR_BOARD_ID/items?item_type=story&stage=To%20Do" \
  -H "Authorization: Bearer ngn_live_..."
```

---

### 4.4 Get Single Item Details
**Endpoint:** `GET /api/v1/items/:itemId`

Returns the item with its child items and comments.

**Response:**
```json
{
  "item": {
    "id": "c1f7a28e-87a3-48b4-8e10-c4193b2a0fb2",
    "title": "Stripe Checkout Integration",
    "item_type": "story",
    "is_done": false,
    "ready_to_resolve": false,
    "attachment_urls": [ "..." ],
    "child_items": [
      { "id": "...", "title": "Configure Stripe webhooks", "status": "To Do", "is_done": false }
    ],
    "comments": [
      { "id": "...", "body": "Sandbox keys tested successfully." }
    ]
  }
}
```

---

### 4.5 Update an Item
**Endpoint:** `PATCH /api/v1/items/:itemId`

Supports partial updates to title, description, `stage_id` or `stage` (moves the item; see "Stages" above), story_points, acceptance_criteria, priority, tags, due_at and attachments.

```bash
curl -X PATCH "$NOGGIN_API/items/ITEM_ID" \
  -H "Authorization: Bearer ngn_live_..." \
  -H "Content-Type: application/json" \
  -d '{
    "stage": "In Review",
    "story_points": 8
  }'
```

---

### 4.6 Resolve an Item
**Endpoint:** `POST /api/v1/items/:itemId/resolve`

Moves the item to its board's done stage and returns it. Use it when
`ready_to_resolve` is `true`, or to close any item. Needs write access.

```bash
curl -X POST "$NOGGIN_API/items/ITEM_ID/resolve" \
  -H "Authorization: Bearer ngn_live_..."
```

---

### 4.7 Delete an Item
**Endpoint:** `DELETE /api/v1/items/:itemId`

```bash
curl -X DELETE "$NOGGIN_API/items/ITEM_ID" \
  -H "Authorization: Bearer ngn_live_..."
```

---

## 5. Comments Endpoints

### 5.1 Add a Comment
**Endpoint:** `POST /api/v1/items/:itemId/comments`

```bash
curl -X POST "$NOGGIN_API/items/ITEM_ID/comments" \
  -H "Authorization: Bearer ngn_live_..." \
  -H "Content-Type: application/json" \
  -d '{
    "body": "Deployed to staging environment. Ready for QA testing."
  }'
```

The text is trimmed and must be 1 to 2,000 characters; the comment is
recorded on the item's board as the key's user.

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
    const NOGGIN_API = "$NOGGIN_API";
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
npm ci && npm run build
npm start
```

### Available MCP Tools:
- `list_boards`
- `list_items`
- `get_item`
- `create_item`
- `create_story`
- `update_item`
- `move_item`
- `resolve_item`
- `upload_attachment` (Direct Base64 file upload into Supabase Storage)
- `add_comment`
- `list_board_members`
- `list_stages`

