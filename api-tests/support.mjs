// Shared helpers for the REST API tests. The same tests run against both
// APIs (web/api.php and mcp-server/src/api.ts); see api-tests/README.md.
//
// Settings (environment variables):
//   API_BASE                   the API under test, e.g. http://localhost:3999
//   SUPABASE_URL               the local Supabase, e.g. http://127.0.0.1:54321
//   SUPABASE_ANON_KEY          its anon (publishable) key
//   SUPABASE_SERVICE_ROLE_KEY  its service-role key, used only to set up data
import crypto from 'node:crypto';

function required(name) {
  const value = process.env[name];
  if (!value) throw new Error(`Set ${name} to run the API tests (see api-tests/README.md).`);
  return value.replace(/\/$/, '');
}

export const apiBase = required('API_BASE');
const supabaseUrl = required('SUPABASE_URL');
const anonKey = required('SUPABASE_ANON_KEY');
const serviceKey = required('SUPABASE_SERVICE_ROLE_KEY');

const serviceHeaders = {
  apikey: serviceKey,
  Authorization: `Bearer ${serviceKey}`,
  'Content-Type': 'application/json',
};

async function json(response) {
  const text = await response.text();
  try {
    return text ? JSON.parse(text) : null;
  } catch {
    return text;
  }
}

/** A run-unique suffix, so repeated runs against one database never clash. */
export const runId = crypto.randomBytes(4).toString('hex');

/** Reads or writes a table with the service role (setup only). */
export async function admin(path, { method = 'GET', body } = {}) {
  const response = await fetch(`${supabaseUrl}/rest/v1${path}`, {
    method,
    headers: { ...serviceHeaders, Prefer: 'return=representation' },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const data = await json(response);
  if (!response.ok) throw new Error(`admin ${method} ${path}: ${response.status} ${JSON.stringify(data)}`);
  return data;
}

/** Creates a confirmed user and signs them in. */
export async function createUser(label) {
  const email = `${label}-${runId}-${crypto.randomBytes(3).toString('hex')}@example.test`;
  const password = `Pw-${crypto.randomBytes(12).toString('hex')}`;
  const created = await fetch(`${supabaseUrl}/auth/v1/admin/users`, {
    method: 'POST',
    headers: serviceHeaders,
    body: JSON.stringify({ email, password, email_confirm: true }),
  }).then(json);
  const session = await fetch(`${supabaseUrl}/auth/v1/token?grant_type=password`, {
    method: 'POST',
    headers: { apikey: anonKey, 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password }),
  }).then(json);
  if (!created?.id || !session?.access_token) throw new Error(`could not create user ${label}`);
  return { id: created.id, token: session.access_token };
}

/** Creates a board as [user] through the database function the app uses. */
export async function createBoard(user, name) {
  // A token used the moment it is issued can look "issued in the future" to
  // PostgREST when the Docker clock is a second off: wait and try again.
  for (let attempt = 1; ; attempt++) {
    const response = await fetch(`${supabaseUrl}/rest/v1/rpc/create_board`, {
      method: 'POST',
      headers: { apikey: anonKey, Authorization: `Bearer ${user.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ board_name: `${name} ${runId}` }),
    });
    const id = await json(response);
    if (response.ok && typeof id === 'string') return id;
    if (id?.code === 'PGRST303' && attempt < 5) {
      await sleep(1000);
      continue;
    }
    throw new Error(`could not create board ${name}: ${response.status} ${JSON.stringify(id)}`);
  }
}

export async function addMember(boardId, user, role) {
  await admin('/board_members', { method: 'POST', body: { board_id: boardId, user_id: user.id, role } });
}

/** Creates an API key for [user] and returns its token and id. */
export async function createKey(user, { boardId = null, scopes = ['*', 'read', 'write'] } = {}) {
  const token = `ngn_live_${crypto.randomBytes(32).toString('hex')}`;
  const [row] = await admin('/api_keys', {
    method: 'POST',
    body: {
      user_id: user.id,
      board_id: boardId,
      name: `test ${runId}`,
      key_prefix: token.slice(0, 16),
      key_hash: crypto.createHash('sha256').update(token).digest('hex'),
      scopes,
    },
  });
  return { token, id: row.id };
}

/**
 * Calls the API under test. [as] is a user (signed in with their session)
 * or a key from createKey. Returns the status, headers and parsed body.
 */
export async function api(method, path, { as, body } = {}) {
  const response = await fetch(`${apiBase}/api/v1${path}`, {
    method,
    headers: {
      ...(as ? { Authorization: `Bearer ${as.token}` } : {}),
      ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: response.status, headers: response.headers, body: await json(response) };
}

export const sleep = (ms) => new Promise((done) => setTimeout(done, ms));
