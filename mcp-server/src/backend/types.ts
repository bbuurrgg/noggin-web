/**
 * Data operations the MCP tools need. Two implementations exist:
 * - RestBackend: calls the CraneTask REST API with an API key (recommended);
 * - SupabaseBackend: talks to Supabase directly as a signed-in user (RLS
 *   applies) or with the service-role key (admin, trusted machines only).
 */

export type WorkspaceType = 'project' | 'list';
export type ItemType = 'task' | 'story' | 'epic' | 'bug';
export type Priority = 'low' | 'medium' | 'high' | 'urgent';

export interface AcceptanceCriterion {
  id: string;
  text: string;
  is_completed: boolean;
}

export interface ItemFilters {
  item_type?: ItemType;
  /** Stage name. */
  status?: string;
  priority?: Priority;
  parent_task_id?: string;
  search?: string;
}

export interface NewItem {
  title: string;
  item_type: ItemType;
  description?: string;
  /** Stage name. Omit to use the board's first stage. */
  status?: string;
  priority: Priority;
  story_points?: number;
  parent_task_id?: string;
  acceptance_criteria?: AcceptanceCriterion[];
  tags?: string[];
  due_at?: string;
}

export interface ItemPatch {
  title?: string;
  description?: string;
  /** Stage name to move the item to. */
  status?: string;
  priority?: Priority;
  story_points?: number | null;
  parent_task_id?: string | null;
  acceptance_criteria?: AcceptanceCriterion[];
  tags?: string[];
  due_at?: string | null;
  attachment_urls?: string[];
}

export interface ItemSummary {
  id: string;
  title: string;
}

/** A created or updated item, with the stage the database placed it in. */
export interface ItemResult extends ItemSummary {
  status: string;
}

export type Row = Record<string, unknown>;

/** An error whose message is safe to show to the MCP client. */
export class BackendError extends Error {}

export interface CraneTaskBackend {
  readonly description: string;
  listWorkspaces(filter: { type: 'all' | WorkspaceType; search?: string }): Promise<Row[]>;
  getWorkspace(workspaceId: string): Promise<Row>;
  createWorkspace(input: { name: string; board_type: WorkspaceType; stages: string[] }): Promise<ItemSummary>;
  deleteWorkspace(workspaceId: string): Promise<void>;
  listItems(workspaceId: string, filters: ItemFilters): Promise<Row[]>;
  getItem(itemId: string): Promise<Row>;
  createItem(workspaceId: string, item: NewItem): Promise<ItemResult>;
  updateItem(itemId: string, patch: ItemPatch): Promise<ItemResult>;
  /** Moves the item to its board's done stage. */
  resolveItem(itemId: string): Promise<ItemResult>;
  deleteItem(itemId: string): Promise<void>;
  addComment(itemId: string, body: string): Promise<void>;
  /** Stores an image and returns its URL. */
  uploadImage(workspaceId: string, bytes: Buffer, fileName: string): Promise<string>;
}
