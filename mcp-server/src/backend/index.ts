import { getSupabase } from '../supabase.js';
import { RestBackend } from './rest.js';
import { SupabaseBackend } from './supabase.js';
import { BackendError, CraneTaskBackend } from './types.js';

export * from './types.js';

let backend: Promise<CraneTaskBackend> | null = null;

/**
 * Chooses how the MCP server reaches CraneTask, in order of preference:
 * 1. CRANETASK_API_KEY + CRANETASK_API_URL → REST API (key scopes enforced server-side);
 * 2. CRANETASK_USER_EMAIL + CRANETASK_USER_PASSWORD → Supabase as that user (RLS);
 * 3. SUPABASE_SERVICE_ROLE_KEY → Supabase admin access (trusted machines only).
 */
export function getBackend(): Promise<CraneTaskBackend> {
  backend ??= createBackend().catch((err) => {
    backend = null; // allow a retry after fixing configuration
    throw err;
  });
  return backend;
}

async function createBackend(): Promise<CraneTaskBackend> {
  const apiKey = (process.env.CRANETASK_API_KEY || process.env.NOGGIN_API_KEY || '').trim();
  if (apiKey) {
    const apiUrl = (process.env.CRANETASK_API_URL || '').trim();
    if (!apiUrl) {
      throw new BackendError(
        'CRANETASK_API_URL is required with CRANETASK_API_KEY (for example https://yourdomain.com/noggin/api/v1).'
      );
    }
    return new RestBackend(apiUrl, apiKey);
  }

  const session = await getSupabase();
  if (session.isServiceRole) {
    return new SupabaseBackend(session.client, session.userId, 'Supabase (service role, unrestricted)');
  }
  if (session.userId) {
    return new SupabaseBackend(session.client, session.userId, 'Supabase (signed-in user)');
  }
  throw new BackendError(
    'CraneTask MCP is not configured. Set CRANETASK_API_KEY and CRANETASK_API_URL, ' +
      'or CRANETASK_USER_EMAIL and CRANETASK_USER_PASSWORD.'
  );
}
