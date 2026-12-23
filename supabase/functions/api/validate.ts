// Checks the shape of request fields. Rules about stored data (stages,
// parents, comment text) run in the database; these only make sure the
// request is well formed and explain what is wrong.

import type { SupabaseClient } from '@supabase/supabase-js';
import { badRequest, check, isUuid } from './http.ts';

export const MAX_TITLE_LENGTH = 160;
export const MAX_COMMENT_LENGTH = 2000;
export const ITEM_TYPES = ['task', 'story', 'epic', 'bug'];
export const PRIORITIES = ['low', 'medium', 'high', 'urgent'];

export function cleanTitle(value: unknown): string {
  const title = typeof value === 'string' ? value.trim() : '';
  if (!title) throw badRequest('Item title is required.');
  if ([...title].length > MAX_TITLE_LENGTH) {
    throw badRequest(`Item title must be ${MAX_TITLE_LENGTH} characters or fewer.`);
  }
  return title;
}

export function cleanEnum(value: unknown, allowed: string[], field: string): string {
  const normalised = typeof value === 'string' ? value.trim().toLowerCase() : '';
  if (!allowed.includes(normalised)) {
    throw badRequest(`Invalid ${field}. Allowed: ${allowed.join(', ')}.`);
  }
  return normalised;
}

export function cleanStringList(value: unknown, field: string): string[] {
  if (!Array.isArray(value)) throw badRequest(`${field} must be an array of strings.`);
  return value.filter((entry): entry is string => typeof entry === 'string' && entry.trim() !== '')
    .map((entry) => entry.trim());
}

/** Acceptance criteria in the app's {id, text, is_completed} shape. */
export function cleanAcceptanceCriteria(value: unknown): Array<{ id: string; text: string; is_completed: boolean }> {
  if (!Array.isArray(value)) throw badRequest('acceptance_criteria must be an array.');
  const out: Array<{ id: string; text: string; is_completed: boolean }> = [];
  value.forEach((entry, index) => {
    const object = entry && typeof entry === 'object' ? entry as Record<string, unknown> : null;
    const rawText = typeof entry === 'string' ? entry : typeof object?.text === 'string' ? object.text : '';
    const text = rawText.trim();
    if (!text) return;
    const rawId = typeof object?.id === 'string' ? object.id.trim() : '';
    out.push({
      id: rawId || `crit-${crypto.randomUUID().slice(0, 12)}-${index}`,
      text,
      is_completed: (object?.is_completed ?? object?.isCompleted) === true,
    });
  });
  return out;
}

export function cleanDueAt(value: unknown): string | null {
  if (value === null || value === '') return null;
  const time = typeof value === 'string' ? Date.parse(value) : NaN;
  if (Number.isNaN(time)) throw badRequest('due_at must be an ISO-8601 date.');
  return new Date(time).toISOString();
}

export function cleanId(value: unknown, field: string): string {
  if (!isUuid(value)) throw badRequest(`${field} must be a valid id.`);
  return value;
}

export function cleanStoryPoints(value: unknown): number | null {
  if (value === null || value === '') return null;
  const points = typeof value === 'number' ? value : typeof value === 'string' ? Number(value) : NaN;
  if (!Number.isFinite(points)) throw badRequest('story_points must be a number.');
  return Math.trunc(points);
}

/** The stage with this name on the board, as the database matches names. */
export async function stageIdByName(db: SupabaseClient, boardId: string, name: string): Promise<string> {
  const id = check(
    await db.rpc('stage_id_by_name', { target_board_id: boardId, stage_name: name }),
    'find stage',
  );
  if (typeof id !== 'string') throw badRequest(`There is no stage named "${name.trim()}" on this board.`);
  return id;
}

/**
 * The stage the request asks for: stage_id, else the stage named by `stage`
 * or `status`. Undefined when the request names none.
 */
export async function requestedStage(
  db: SupabaseClient,
  boardId: string,
  input: Record<string, unknown>,
): Promise<string | undefined> {
  if (input.stage_id !== undefined && input.stage_id !== null) return cleanId(input.stage_id, 'stage_id');
  const name = input.stage ?? input.status;
  if (typeof name === 'string' && name.trim()) return await stageIdByName(db, boardId, name);
  return undefined;
}
