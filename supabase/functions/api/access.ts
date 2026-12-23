// Board access. The API reads and writes with the service role, which
// bypasses row-level security, so every route checks access here: the API
// key's board and scope limits combined with the caller's real role on the
// board (public.api_board_role).

import type { SupabaseClient } from '@supabase/supabase-js';
import type { Caller } from './auth.ts';
import { check, forbidden, isUuid, notFound } from './http.ts';

export type Access = 'read' | 'write';

export function hasWriteScope(caller: Caller): boolean {
  return caller.scopes.some((scope) => ['*', 'all', 'write', 'read_write'].includes(scope));
}

/**
 * Throws unless the caller may use the board. A board the caller cannot see
 * is 404, so its existence is not revealed; a key limited to another board,
 * a read-only key writing, or a viewer writing is 403.
 */
export async function requireBoardAccess(
  db: SupabaseClient,
  caller: Caller,
  boardId: string,
  access: Access,
): Promise<void> {
  if (!isUuid(boardId)) throw notFound('Board not found.');
  if (access === 'write' && !hasWriteScope(caller)) {
    throw forbidden('This API key has read-only permission.');
  }
  if (caller.boardId !== null && caller.boardId !== boardId) {
    throw forbidden('This API key is not authorised for this board.');
  }

  const role = check(
    await db.rpc('api_board_role', { target_user_id: caller.userId, target_board_id: boardId }),
    'check board access',
  );
  if (typeof role !== 'string') throw notFound('Board not found.');
  if (access === 'write' && role !== 'owner' && role !== 'editor') {
    throw forbidden('You have view-only access to this board.');
  }
}

/** Columns returned for an item, including the database's own verdicts. */
export const ITEM_COLUMNS = '*, is_done, ready_to_resolve';

export type Row = Record<string, unknown>;

/** Loads an item and checks access to its board. */
export async function requireItemAccess(
  db: SupabaseClient,
  caller: Caller,
  itemId: string,
  access: Access,
): Promise<Row & { id: string; board_id: string }> {
  if (!isUuid(itemId)) throw notFound('Item not found.');
  const item = check(
    await db.from('tasks').select(ITEM_COLUMNS).eq('id', itemId).maybeSingle(),
    'load item',
  ) as (Row & { id: string; board_id: string }) | null;
  if (!item) throw notFound('Item not found.');
  await requireBoardAccess(db, caller, item.board_id, access);
  return item;
}
