import crypto from 'crypto';
import { SupabaseClient } from '@supabase/supabase-js';
import { ALLOWED_IMAGE_TYPES, validateImage } from '../images.js';
import {
  BackendError,
  CraneTaskBackend,
  ItemFilters,
  ItemPatch,
  ItemResult,
  ItemSummary,
  NewItem,
  Row,
  WorkspaceType,
} from './types.js';

/**
 * Direct Supabase access. With a signed-in user, row-level security limits
 * every query to that user's boards. With the service-role key it is an
 * unrestricted admin connection and must only run on trusted machines.
 */
export class SupabaseBackend implements CraneTaskBackend {
  constructor(
    private readonly client: SupabaseClient,
    private readonly userId: string | null,
    readonly description: string
  ) {}

  async listWorkspaces(filter: { type: 'all' | WorkspaceType; search?: string }): Promise<Row[]> {
    let query = this.client.from('boards').select('id, name, board_type, owner_id, created_at, updated_at');
    if (filter.type !== 'all') query = query.eq('board_type', filter.type);
    if (filter.search) query = query.ilike('name', `%${escapeLike(filter.search)}%`);
    const { data, error } = await query.order('created_at', { ascending: false });
    if (error) throw new BackendError(`Failed to list workspaces: ${error.message}`);
    return data ?? [];
  }

  async getWorkspace(workspaceId: string): Promise<Row> {
    const [board, stages, members] = await Promise.all([
      this.client.from('boards').select('*').eq('id', workspaceId).maybeSingle(),
      this.client.from('stages').select('*').eq('board_id', workspaceId).order('sort_order', { ascending: true }),
      this.client.from('board_members').select('user_id, role, created_at').eq('board_id', workspaceId),
    ]);
    if (board.error || !board.data) throw new BackendError('Workspace not found or inaccessible.');
    return { ...board.data, stages: stages.data ?? [], members: members.data ?? [] };
  }

  async createWorkspace(input: { name: string; board_type: WorkspaceType; stages: string[] }): Promise<ItemSummary> {
    this.requireUser();
    // One transaction: board, owner membership and stages.
    const { data: boardId, error } = await this.client.rpc('create_board', {
      board_name: input.name,
      board_kind: input.board_type,
      stage_names: input.stages,
    });
    if (error || !boardId) throw new BackendError(`Failed to create workspace: ${error?.message}`);
    return { id: boardId as string, title: input.name.trim() };
  }

  async deleteWorkspace(workspaceId: string): Promise<void> {
    const { error } = await this.client.rpc('delete_owned_board', { target_board_id: workspaceId });
    if (error) throw new BackendError(`Failed to delete workspace: ${error.message}`);
  }

  async listItems(workspaceId: string, filters: ItemFilters): Promise<Row[]> {
    let query = this.client.from('tasks').select('*, is_done, ready_to_resolve').eq('board_id', workspaceId);
    if (filters.item_type) query = query.eq('item_type', filters.item_type);
    if (filters.status) query = query.eq('stage_id', await this.stageId(workspaceId, filters.status));
    if (filters.priority) query = query.eq('priority', filters.priority);
    if (filters.parent_task_id) query = query.eq('parent_task_id', filters.parent_task_id);
    if (filters.search) {
      const term = sanitiseSearch(filters.search);
      if (term) query = query.or(`title.ilike.%${term}%,description.ilike.%${term}%`);
    }
    const { data, error } = await query.order('created_at', { ascending: false }).limit(500);
    if (error) throw new BackendError(`Failed to list items: ${error.message}`);
    return data ?? [];
  }

  async getItem(itemId: string): Promise<Row> {
    const [item, comments, children] = await Promise.all([
      this.client.from('tasks').select('*, is_done, ready_to_resolve').eq('id', itemId).maybeSingle(),
      this.client.from('task_comments').select('*').eq('task_id', itemId).order('created_at', { ascending: true }),
      this.client
        .from('tasks')
        .select('id, title, item_type, status, stage_id, priority, story_points, is_done')
        .eq('parent_task_id', itemId),
    ]);
    if (item.error || !item.data) throw new BackendError('Item not found or inaccessible.');
    return { ...item.data, comments: comments.data ?? [], child_items: children.data ?? [] };
  }

  async createItem(workspaceId: string, item: NewItem): Promise<ItemResult> {
    const { data, error } = await this.client
      .from('tasks')
      .insert({
        board_id: workspaceId,
        title: item.title,
        description: item.description ?? null,
        item_type: item.item_type,
        // Without a stage, the database uses the board's first one.
        ...(item.status ? { stage_id: await this.stageId(workspaceId, item.status) } : {}),
        priority: item.priority,
        story_points: item.story_points ?? null,
        parent_task_id: item.parent_task_id ?? null,
        acceptance_criteria: item.acceptance_criteria ?? [],
        task_tags: item.tags ?? [],
        due_at: item.due_at ?? null,
        created_by: this.userId,
        updated_by: this.userId,
      })
      .select('id, title, status')
      .single();
    if (error || !data) throw new BackendError(`Failed to create item: ${error?.message}`);
    return data;
  }

  async updateItem(itemId: string, patch: ItemPatch): Promise<ItemResult> {
    const { tags, status, ...rest } = patch;
    const payload: Row = {
      ...rest,
      ...(status ? { stage_id: await this.stageId(await this.boardOf(itemId), status) } : {}),
      ...(tags !== undefined ? { task_tags: tags } : {}),
      updated_at: new Date().toISOString(),
      ...(this.userId ? { updated_by: this.userId } : {}),
    };
    const { data, error } = await this.client
      .from('tasks')
      .update(payload)
      .eq('id', itemId)
      .select('id, title, status')
      .single();
    if (error || !data) throw new BackendError(`Failed to update item: ${error?.message ?? 'not found'}`);
    return data;
  }

  async resolveItem(itemId: string): Promise<ItemResult> {
    const { error } = await this.client.rpc('resolve_item', {
      target_item_id: itemId,
      acting_user: this.userId ?? null,
    });
    if (error) throw new BackendError(`Failed to resolve item: ${error.message}`);
    const { data, error: readError } = await this.client
      .from('tasks')
      .select('id, title, status')
      .eq('id', itemId)
      .single();
    if (readError || !data) throw new BackendError('Item not found or inaccessible.');
    return data;
  }

  /** The id of the board's stage with this name (the database matches names). */
  private async stageId(boardId: string, name: string): Promise<string> {
    const { data, error } = await this.client.rpc('stage_id_by_name', {
      target_board_id: boardId,
      stage_name: name,
    });
    if (error) throw new BackendError(`Failed to find stage: ${error.message}`);
    if (typeof data !== 'string') throw new BackendError(`There is no stage named "${name.trim()}" on this board.`);
    return data;
  }

  private async boardOf(itemId: string): Promise<string> {
    const { data, error } = await this.client.from('tasks').select('board_id').eq('id', itemId).maybeSingle();
    if (error || !data) throw new BackendError('Item not found or inaccessible.');
    return data.board_id as string;
  }

  async deleteItem(itemId: string): Promise<void> {
    const { data, error } = await this.client.from('tasks').delete().eq('id', itemId).select('id');
    if (error) throw new BackendError(`Failed to delete item: ${error.message}`);
    if (!data || data.length === 0) throw new BackendError('Item not found or you cannot delete it.');
  }

  async addComment(itemId: string, body: string): Promise<void> {
    const { data: task } = await this.client.from('tasks').select('board_id').eq('id', itemId).maybeSingle();
    if (!task) throw new BackendError('Item not found or inaccessible.');
    const { error } = await this.client.from('task_comments').insert({
      task_id: itemId,
      board_id: task.board_id,
      author_id: this.requireUser(),
      body,
    });
    if (error) throw new BackendError(`Failed to add comment: ${error.message}`);
  }

  async uploadImage(workspaceId: string, bytes: Buffer): Promise<string> {
    const type = validateImage(bytes);
    const path = `${workspaceId}/pre_uploads/${crypto.randomUUID()}.${ALLOWED_IMAGE_TYPES[type]}`;
    const { error } = await this.client.storage
      .from('task-attachments')
      .upload(path, bytes, { contentType: type, upsert: false });
    if (error) throw new BackendError(`Upload failed: ${error.message}`);
    return this.client.storage.from('task-attachments').getPublicUrl(path).data.publicUrl;
  }

  private requireUser(): string {
    if (!this.userId) {
      throw new BackendError('This action needs a user. Set CRANETASK_USER_ID when using the service-role key.');
    }
    return this.userId;
  }
}

/** Escapes LIKE wildcards so a search term matches literally. */
function escapeLike(value: string): string {
  return value.replace(/[%_\\]/g, (char) => `\\${char}`);
}

/** Removes PostgREST filter syntax so a term cannot change an `or` filter. */
function sanitiseSearch(value: string): string {
  return value.replace(/[^\p{L}\p{N}\s_-]/gu, '').trim();
}
