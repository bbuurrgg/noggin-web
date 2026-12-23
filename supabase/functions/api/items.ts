// Item routes: reading, editing, resolving and deleting an item, its
// comments and its attachments.

import type { SupabaseClient } from '@supabase/supabase-js';
import { ITEM_COLUMNS, requireItemAccess } from './access.ts';
import type { Caller } from './auth.ts';
import { badRequest, check, json, readJsonBody, rows } from './http.ts';
import { ATTACHMENT_LINK_SECONDS, attachmentPath, resolveAttachments, signedAttachmentUrl } from './images.ts';
import {
  cleanAcceptanceCriteria,
  cleanDueAt,
  cleanEnum,
  cleanId,
  cleanStoryPoints,
  cleanStringList,
  cleanTitle,
  ITEM_TYPES,
  MAX_COMMENT_LENGTH,
  PRIORITIES,
  requestedStage,
} from './validate.ts';

const CHILD_COLUMNS = 'id, title, item_type, status, stage_id, priority, story_points, sort_order, is_done';

// GET /items/{id}: the item with its comments and child items.
export async function getItem(db: SupabaseClient, caller: Caller, itemId: string): Promise<Response> {
  const item = await requireItemAccess(db, caller, itemId, 'read');
  const [comments, children] = await Promise.all([
    db.from('task_comments').select('*').eq('task_id', itemId).order('created_at'),
    db.from('tasks').select(CHILD_COLUMNS).eq('parent_task_id', itemId).order('sort_order'),
  ]);
  return json(200, {
    item: { ...item, comments: rows(comments, 'load comments'), child_items: rows(children, 'load child items') },
  });
}

// PATCH /items/{id}
export async function updateItem(
  db: SupabaseClient,
  caller: Caller,
  itemId: string,
  request: Request,
): Promise<Response> {
  const item = await requireItemAccess(db, caller, itemId, 'write');
  const input = await readJsonBody(request);

  const updates: Record<string, unknown> = { updated_by: caller.userId };
  if ('title' in input) updates.title = cleanTitle(input.title);
  if ('description' in input) {
    updates.description = typeof input.description === 'string' ? input.description.trim() || null : null;
  }
  const stageId = await requestedStage(db, item.board_id, input);
  if (stageId) updates.stage_id = stageId;
  if (input.priority !== undefined) updates.priority = cleanEnum(input.priority, PRIORITIES, 'priority');
  if (input.item_type !== undefined) updates.item_type = cleanEnum(input.item_type, ITEM_TYPES, 'item_type');
  if ('story_points' in input) updates.story_points = cleanStoryPoints(input.story_points);
  if (input.sort_order !== undefined) {
    const sortOrder = Number(input.sort_order);
    if (!Number.isInteger(sortOrder)) throw badRequest('sort_order must be a whole number.');
    updates.sort_order = sortOrder;
  }
  if ('parent_task_id' in input) {
    updates.parent_task_id = input.parent_task_id === null ? null : cleanId(input.parent_task_id, 'parent_task_id');
  }
  if (input.acceptance_criteria !== undefined) {
    updates.acceptance_criteria = cleanAcceptanceCriteria(input.acceptance_criteria);
  }
  if (input.tags !== undefined) updates.task_tags = cleanStringList(input.tags, 'tags');
  if ('due_at' in input) updates.due_at = cleanDueAt(input.due_at);
  const rawAttachments = input.attachment_urls ?? input.attachments;
  if (rawAttachments !== undefined) {
    updates.attachment_urls = await resolveAttachments(db, rawAttachments, item.board_id);
  }

  const updated = check(
    await db.from('tasks').update(updates).eq('id', itemId).select(ITEM_COLUMNS).single(),
    'update item',
  );
  return json(200, { success: true, item: updated });
}

// POST /items/{id}/resolve: moves the item to its board's done stage.
export async function resolveItem(db: SupabaseClient, caller: Caller, itemId: string): Promise<Response> {
  await requireItemAccess(db, caller, itemId, 'write');
  check(await db.rpc('resolve_item', { target_item_id: itemId, acting_user: caller.userId }), 'resolve item');
  const item = check(await db.from('tasks').select(ITEM_COLUMNS).eq('id', itemId).single(), 'load item');
  return json(200, { success: true, item });
}

// DELETE /items/{id}
export async function deleteItem(db: SupabaseClient, caller: Caller, itemId: string): Promise<Response> {
  await requireItemAccess(db, caller, itemId, 'write');
  check(await db.from('tasks').delete().eq('id', itemId), 'delete item');
  return json(200, { success: true, deleted_id: itemId });
}

// GET /items/{id}/comments
export async function listComments(db: SupabaseClient, caller: Caller, itemId: string): Promise<Response> {
  await requireItemAccess(db, caller, itemId, 'read');
  const comments = rows(
    await db.from('task_comments').select('*').eq('task_id', itemId).order('created_at'),
    'list comments',
  );
  return json(200, { comments, count: comments.length });
}

// POST /items/{id}/comments
export async function addComment(
  db: SupabaseClient,
  caller: Caller,
  itemId: string,
  request: Request,
): Promise<Response> {
  await requireItemAccess(db, caller, itemId, 'write');
  const input = await readJsonBody(request);
  const body = typeof input.body === 'string' ? input.body.trim() : '';
  if (!body || [...body].length > MAX_COMMENT_LENGTH) {
    throw badRequest(`Comment "body" is required and must be ${MAX_COMMENT_LENGTH} characters or fewer.`);
  }
  // The database takes the board from the item.
  const comment = check(
    await db.from('task_comments')
      .insert({ task_id: itemId, author_id: caller.userId, body })
      .select()
      .single(),
    'add comment',
  );
  return json(201, { success: true, comment });
}

// GET /items/{id}/attachments: links that open the item's attachments.
export async function listAttachments(db: SupabaseClient, caller: Caller, itemId: string): Promise<Response> {
  const item = await requireItemAccess(db, caller, itemId, 'read');
  const urls = Array.isArray(item.attachment_urls) ? item.attachment_urls : [];
  const attachments = await Promise.all(
    urls.filter((url): url is string => typeof url === 'string').map(async (url) => {
      const path = attachmentPath(url);
      if (path === null) return { url, download_url: url };
      // Only sign files stored under this item's board, so a URL copied from
      // another board cannot be used to read that board's files.
      const ownFile = path.startsWith(`${item.board_id}/`);
      return { url, download_url: ownFile ? await signedAttachmentUrl(db, path) : null };
    }),
  );
  return json(200, { attachments, count: attachments.length, download_url_expires_in: ATTACHMENT_LINK_SECONDS });
}
