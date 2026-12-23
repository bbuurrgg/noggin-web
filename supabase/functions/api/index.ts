// Noggin REST API: lets websites, bug forms and plugins create and manage
// board items. The public contract is docs/rest_api_guide.md.
//
// Requests authenticate with a Noggin API key (ngn_...) or a Supabase user
// token. Data is read and written with the service role, so every route
// checks board access first (access.ts). Item, stage and comment rules run in
// the database, so this API and the app always agree.
//
// The function is served at /functions/v1/api; web/api.php forwards the
// public /api/v1 address here.

import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { authenticate, type Caller, finishRequest } from './auth.ts';
import * as boards from './boards.ts';
import { API_VERSION, ApiError, CORS_HEADERS, errorResponse, json } from './http.ts';
import * as items from './items.ts';

const ID = '([0-9a-fA-F-]{36})';

type Handler = (caller: Caller, match: string[], request: Request, query: URLSearchParams) => Promise<Response>;

const ITEM_TYPE_BY_COLLECTION: Record<string, string> = {
  items: 'task',
  stories: 'story',
  bugs: 'bug',
  epics: 'epic',
};

function routes(db: SupabaseClient): Array<[string, RegExp, Handler]> {
  return [
    ['GET', /^\/boards$/, (caller) => boards.listBoards(db, caller)],
    ['GET', new RegExp(`^/boards/${ID}$`), (caller, [, id]) => boards.getBoard(db, caller, id)],
    ['GET', new RegExp(`^/boards/${ID}/items$`), (caller, [, id], _, query) => boards.listItems(db, caller, id, query)],
    [
      'POST',
      new RegExp(`^/boards/${ID}/uploads$`),
      (caller, [, id], request, query) => boards.uploadImage(db, caller, id, request, query),
    ],
    [
      'POST',
      new RegExp(`^/boards/${ID}/(items|stories|bugs|epics)$`),
      (caller, [, id, collection], request) =>
        boards.createItem(db, caller, id, ITEM_TYPE_BY_COLLECTION[collection], request),
    ],
    ['GET', new RegExp(`^/items/${ID}$`), (caller, [, id]) => items.getItem(db, caller, id)],
    ['PATCH', new RegExp(`^/items/${ID}$`), (caller, [, id], request) => items.updateItem(db, caller, id, request)],
    ['DELETE', new RegExp(`^/items/${ID}$`), (caller, [, id]) => items.deleteItem(db, caller, id)],
    ['POST', new RegExp(`^/items/${ID}/resolve$`), (caller, [, id]) => items.resolveItem(db, caller, id)],
    ['GET', new RegExp(`^/items/${ID}/comments$`), (caller, [, id]) => items.listComments(db, caller, id)],
    [
      'POST',
      new RegExp(`^/items/${ID}/comments$`),
      (caller, [, id], request) => items.addComment(db, caller, id, request),
    ],
    ['GET', new RegExp(`^/items/${ID}/attachments$`), (caller, [, id]) => items.listAttachments(db, caller, id)],
  ];
}

/**
 * The route path. The function sees /api/... (or /functions/v1/api/...
 * locally), and callers may add the public /api/v1 prefix: all of
 * /functions/v1/api/v1/boards, /api/api/v1/boards and /api/boards are /boards.
 */
function routePath(url: URL): string {
  const path = url.pathname
    .replace(/^\/functions\/v1/, '')
    .replace(/^\/api(?=\/|$)/, '')
    .replace(/^\/api(?=\/|$)/, '')
    .replace(/^\/v1(?=\/|$)/, '')
    .replace(/\/+$/, '');
  return path === '' ? '/' : path;
}

const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const db: SupabaseClient = createClient(supabaseUrl, serviceKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});
const table = routes(db);

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS_HEADERS });

  const url = new URL(request.url);
  const path = routePath(url);
  if (path === '/' || path === '/health') {
    return json(200, {
      status: 'ok',
      service: 'noggin-api',
      version: API_VERSION,
      timestamp: new Date().toISOString(),
    });
  }
  if (!supabaseUrl || !serviceKey) {
    console.error('[noggin-api] SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be set.');
    return errorResponse(new ApiError(503, 'ServiceUnavailable', 'The API is not configured.'));
  }

  let caller: Caller | null = null;
  let response: Response;
  try {
    const route = table.find(([method, pattern]) => method === request.method && pattern.test(path));
    if (!route) throw new ApiError(404, 'NotFound', 'Endpoint not found.');
    caller = await authenticate(db, request, url.pathname);
    response = await route[2](caller, route[1].exec(path)!, request, url.searchParams);
    for (const [name, value] of Object.entries(caller.headers)) response.headers.set(name, value);
  } catch (error) {
    if (error instanceof ApiError) {
      response = errorResponse(error, caller?.headers);
    } else {
      console.error('[noggin-api] Unexpected error:', error);
      response = errorResponse(new ApiError(500, 'InternalError', 'Something went wrong.'), caller?.headers);
    }
  }
  await finishRequest(db, caller, response.status);
  return response;
});
