// Board routes: listing boards, one board with its stages, a board's items,
// creating items and uploading images before an item exists.

import type { SupabaseClient } from '@supabase/supabase-js';
import { ITEM_COLUMNS, requireBoardAccess } from './access.ts';
import type { Caller } from './auth.ts';
import { badRequest, check, isUuid, json, notFound, readJsonBody, rows } from './http.ts';
import { decodeBase64Image, resolveAttachments, storeImage } from './images.ts';
import {
  cleanAcceptanceCriteria,
  cleanDueAt,
  cleanEnum,
  cleanId,
  cleanStoryPoints,
  cleanStringList,
  cleanTitle,
  ITEM_TYPES,
  PRIORITIES,
  requestedStage,
  stageIdByName,
} from './validate.ts';

// GET /boards
export async function listBoards(db: SupabaseClient, caller: Caller): Promise<Response> {
  let boardIds: string[];
  if (caller.boardId !== null) {
    boardIds = [caller.boardId];
  } else {
    const [owned, member] = await Promise.all([
      db.from('boards').select('id').eq('owner_id', caller.userId),
      db.from('board_members').select('board_id').eq('user_id', caller.userId),
    ]);
    boardIds = [
      ...new Set([
        ...rows(owned, 'list boards').map((row) => row.id as string),
        ...rows(member, 'list boards').map((row) => row.board_id as string),
      ]),
    ];
  }
  if (boardIds.length === 0) return json(200, { boards: [], count: 0 });
  const boards = rows(
    await db.from('boards').select('*, done_stage_id').in('id', boardIds).order('name'),
    'list boards',
  );
  return json(200, { boards, count: boards.length });
}

// GET /boards/{id}
export async function getBoard(db: SupabaseClient, caller: Caller, boardId: string): Promise<Response> {
  await requireBoardAccess(db, caller, boardId, 'read');
  const [board, stages] = await Promise.all([
    db.from('boards').select('*, done_stage_id').eq('id', boardId).maybeSingle(),
    db.from('stages').select('*').eq('board_id', boardId).order('sort_order'),
  ]);
  const row = check(board, 'load board');
  if (!row) throw notFound('Board not found.');
  return json(200, { board: { ...row, stages: check(stages, 'load stages') } });
}

// GET /boards/{id}/items
export async function listItems(
  db: SupabaseClient,
  caller: Caller,
  boardId: string,
  query: URLSearchParams,
): Promise<Response> {
  await requireBoardAccess(db, caller, boardId, 'read');
  let request = db.from('tasks').select(ITEM_COLUMNS).eq('board_id', boardId);

  const itemType = query.get('item_type');
  if (itemType) request = request.eq('item_type', cleanEnum(itemType, ITEM_TYPES, 'item_type'));
  const priority = query.get('priority');
  if (priority) request = request.eq('priority', cleanEnum(priority, PRIORITIES, 'priority'));
  const stageId = query.get('stage_id');
  const stageName = query.get('stage') ?? query.get('status');
  if (stageId) request = request.eq('stage_id', cleanId(stageId, 'stage_id'));
  else if (stageName) request = request.eq('stage_id', await stageIdByName(db, boardId, stageName));
  const parentId = query.get('parent_task_id');
  if (parentId) {
    if (!isUuid(parentId)) throw badRequest('parent_task_id must be a valid item id.');
    request = request.eq('parent_task_id', parentId);
  }
  const search = query.get('search');
  if (search) {
    // Keep letters, digits, spaces, _ and -: anything else could change the
    // meaning of the filter expression.
    const term = search.replace(/[^\p{L}\p{N}\s_-]/gu, '').trim();
    if (term) request = request.or(`title.ilike.%${term}%,description.ilike.%${term}%`);
  }

  const limit = Math.min(Math.max(Number.parseInt(query.get('limit') ?? '', 10) || 100, 1), 500);
  const offset = Math.max(Number.parseInt(query.get('offset') ?? '', 10) || 0, 0);
  const items = rows(
    await request
      .order('sort_order', { ascending: true })
      .order('created_at', { ascending: false })
      .range(offset, offset + limit - 1),
    'list items',
  );
  return json(200, { items, count: items.length, limit, offset });
}

// POST /boards/{id}/(items|stories|bugs|epics)
export async function createItem(
  db: SupabaseClient,
  caller: Caller,
  boardId: string,
  defaultType: string,
  request: Request,
): Promise<Response> {
  await requireBoardAccess(db, caller, boardId, 'write');
  const input = await readJsonBody(request);

  const payload: Record<string, unknown> = {
    id: isUuid(input.id) ? input.id : crypto.randomUUID(),
    board_id: boardId,
    title: cleanTitle(input.title),
    description: typeof input.description === 'string' ? input.description.trim() || null : null,
    priority: cleanEnum(input.priority ?? 'medium', PRIORITIES, 'priority'),
    item_type: cleanEnum(input.item_type ?? defaultType, ITEM_TYPES, 'item_type'),
    sort_order: 0,
    created_by: caller.userId,
    updated_by: caller.userId,
  };
  // Without a stage, the database puts the item in the board's first one.
  const stageId = await requestedStage(db, boardId, input);
  if (stageId) payload.stage_id = stageId;
  if (input.story_points !== undefined) payload.story_points = cleanStoryPoints(input.story_points);
  if (input.parent_task_id) payload.parent_task_id = cleanId(input.parent_task_id, 'parent_task_id');
  if (input.acceptance_criteria !== undefined) {
    payload.acceptance_criteria = cleanAcceptanceCriteria(input.acceptance_criteria);
  }
  if (input.tags !== undefined) payload.task_tags = cleanStringList(input.tags, 'tags');
  if (input.due_at !== undefined) payload.due_at = cleanDueAt(input.due_at);
  const attachments = await resolveAttachments(db, input.attachment_urls ?? input.attachments, boardId);
  if (attachments.length > 0) payload.attachment_urls = attachments;

  const item = check(await db.from('tasks').insert(payload).select(ITEM_COLUMNS).single(), 'create item');
  return json(201, { success: true, item });
}

// POST /boards/{id}/uploads
export async function uploadImage(
  db: SupabaseClient,
  caller: Caller,
  boardId: string,
  request: Request,
  query: URLSearchParams,
): Promise<Response> {
  await requireBoardAccess(db, caller, boardId, 'write');
  const type = (request.headers.get('content-type') ?? '').toLowerCase();
  let bytes: Uint8Array | null = null;
  let fileName = 'upload';

  if (type.includes('multipart/form-data')) {
    const form = await request.formData();
    for (const value of form.values()) {
      if (value instanceof File) {
        bytes = new Uint8Array(await value.arrayBuffer());
        fileName = value.name || fileName;
        break;
      }
    }
  } else if (type.includes('application/json')) {
    const input = await readJsonBody(request);
    const base64 = input.base64 ?? input.image ?? input.data ?? input.file;
    if (typeof base64 === 'string' && base64 !== '') {
      bytes = decodeBase64Image(base64);
      fileName = String(input.fileName ?? input.file_name ?? fileName);
    }
  } else {
    const raw = new Uint8Array(await request.arrayBuffer());
    if (raw.length > 0) {
      bytes = raw;
      fileName = query.get('fileName') ?? query.get('filename') ?? fileName;
    }
  }
  if (!bytes) throw badRequest('Provide a multipart file, JSON {"base64": "..."}, or raw image bytes.');

  return json(201, { success: true, ...(await storeImage(db, boardId, bytes, fileName)) });
}
