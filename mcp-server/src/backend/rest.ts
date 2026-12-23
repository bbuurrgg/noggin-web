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

const REQUEST_TIMEOUT_MS = 30_000;

/**
 * Talks to the CraneTask REST API (web/api.php or mcp-server/src/api.ts) with
 * an API key. The API enforces the key's board restriction, scopes and the
 * owner's board role, so this backend needs no database credentials.
 */
export class RestBackend implements CraneTaskBackend {
  readonly description: string;
  private readonly baseUrl: string;

  constructor(baseUrl: string, private readonly apiKey: string) {
    const url = new URL(baseUrl);
    if (url.protocol !== 'https:' && !['localhost', '127.0.0.1', '[::1]'].includes(url.hostname)) {
      throw new BackendError('CRANETASK_API_URL must use https (http is allowed only for localhost).');
    }
    this.baseUrl = url.toString().replace(/\/+$/, '');
    this.description = `REST API at ${url.host}`;
  }

  async listWorkspaces(filter: { type: 'all' | WorkspaceType; search?: string }): Promise<Row[]> {
    const { boards } = await this.request<{ boards: Row[] }>('GET', '/boards');
    const search = filter.search?.toLowerCase();
    return boards.filter(
      (board) =>
        (filter.type === 'all' || board.board_type === filter.type) &&
        (!search || String(board.name ?? '').toLowerCase().includes(search))
    );
  }

  async getWorkspace(workspaceId: string): Promise<Row> {
    const { board } = await this.request<{ board: Row }>('GET', `/boards/${encodeURIComponent(workspaceId)}`);
    return board;
  }

  async createWorkspace(): Promise<ItemSummary> {
    throw new BackendError('Creating workspaces is not available with an API key. Create it in the CraneTask app.');
  }

  async deleteWorkspace(): Promise<void> {
    throw new BackendError('Deleting workspaces is not available with an API key. Delete it in the CraneTask app.');
  }

  async listItems(workspaceId: string, filters: ItemFilters): Promise<Row[]> {
    const query = new URLSearchParams();
    for (const [key, value] of Object.entries(filters)) {
      if (value !== undefined && value !== '') query.set(key, String(value));
    }
    query.set('limit', '500');
    const { items } = await this.request<{ items: Row[] }>(
      'GET',
      `/boards/${encodeURIComponent(workspaceId)}/items?${query}`
    );
    return items;
  }

  async getItem(itemId: string): Promise<Row> {
    const { item } = await this.request<{ item: Row }>('GET', `/items/${encodeURIComponent(itemId)}`);
    return item;
  }

  async createItem(workspaceId: string, item: NewItem): Promise<ItemResult> {
    const { item: created } = await this.request<{ item: Row }>(
      'POST',
      `/boards/${encodeURIComponent(workspaceId)}/items`,
      item
    );
    return summarise(created);
  }

  async updateItem(itemId: string, patch: ItemPatch): Promise<ItemResult> {
    const { item } = await this.request<{ item: Row }>('PATCH', `/items/${encodeURIComponent(itemId)}`, patch);
    return summarise(item);
  }

  async resolveItem(itemId: string): Promise<ItemResult> {
    const { item } = await this.request<{ item: Row }>('POST', `/items/${encodeURIComponent(itemId)}/resolve`);
    return summarise(item);
  }

  async deleteItem(itemId: string): Promise<void> {
    await this.request('DELETE', `/items/${encodeURIComponent(itemId)}`);
  }

  async addComment(itemId: string, body: string): Promise<void> {
    await this.request('POST', `/items/${encodeURIComponent(itemId)}/comments`, { body });
  }

  async uploadImage(workspaceId: string, bytes: Buffer, fileName: string): Promise<string> {
    const { url } = await this.request<{ url: string }>(
      'POST',
      `/boards/${encodeURIComponent(workspaceId)}/uploads`,
      { base64: bytes.toString('base64'), fileName, file_name: fileName }
    );
    return url;
  }

  private async request<T = unknown>(method: string, path: string, body?: unknown): Promise<T> {
    let response: globalThis.Response;
    try {
      response = await fetch(`${this.baseUrl}${path}`, {
        method,
        headers: {
          Authorization: `Bearer ${this.apiKey}`,
          Accept: 'application/json',
          ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}),
        },
        body: body !== undefined ? JSON.stringify(body) : undefined,
        signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
      });
    } catch (err) {
      throw new BackendError(`Could not reach the CraneTask API: ${(err as Error).message}`);
    }

    const text = await response.text();
    let payload: unknown = null;
    try {
      payload = text ? JSON.parse(text) : null;
    } catch {
      // Non-JSON responses are reported by status below.
    }

    if (!response.ok) {
      const message =
        payload && typeof payload === 'object' && 'message' in payload
          ? String((payload as { message: unknown }).message)
          : `HTTP ${response.status}`;
      throw new BackendError(`CraneTask API error (${response.status}): ${message}`);
    }
    return payload as T;
  }
}

function summarise(row: Row | null | undefined): ItemResult {
  return {
    id: String(row?.id ?? ''),
    title: String(row?.title ?? ''),
    status: String(row?.status ?? ''),
  };
}
