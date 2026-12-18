import { createClient, SupabaseClient } from '@supabase/supabase-js';
import dotenv from 'dotenv';

dotenv.config();

const DEFAULT_SUPABASE_URL = 'https://hirwocyixlhjlsrlygiz.supabase.co';
// Publishable (anon) key: safe to ship, grants nothing without a signed-in user.
const DEFAULT_ANON_KEY = 'sb_publishable_5Q_LbvqQxmHELc8KlRm-xA_plM8HXrD';

export interface SupabaseSession {
  client: SupabaseClient;
  /** The acting user, or null when unauthenticated / service role without CRANETASK_USER_ID. */
  userId: string | null;
  /** True when the client uses the service-role key and bypasses RLS. */
  isServiceRole: boolean;
}

let session: Promise<SupabaseSession> | null = null;

/**
 * Returns a shared Supabase client. Uses the service-role key when
 * SUPABASE_SERVICE_ROLE_KEY is set (REST API server, admin MCP use);
 * otherwise signs in with CRANETASK_USER_EMAIL / CRANETASK_USER_PASSWORD so
 * row-level security applies.
 */
export function getSupabase(): Promise<SupabaseSession> {
  session ??= connect();
  return session;
}

async function connect(): Promise<SupabaseSession> {
  const url = process.env.SUPABASE_URL || DEFAULT_SUPABASE_URL;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

  if (serviceRoleKey) {
    return {
      client: createClient(url, serviceRoleKey, {
        auth: { persistSession: false, autoRefreshToken: false },
      }),
      userId: process.env.CRANETASK_USER_ID || null,
      isServiceRole: true,
    };
  }

  const client = createClient(url, process.env.SUPABASE_ANON_KEY || DEFAULT_ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: true },
  });

  const email = process.env.CRANETASK_USER_EMAIL;
  const password = process.env.CRANETASK_USER_PASSWORD;
  let userId: string | null = null;
  if (email && password) {
    const { data, error } = await client.auth.signInWithPassword({ email, password });
    if (error) {
      console.error(`[CraneTask MCP] Sign-in failed: ${error.message}`);
    } else {
      userId = data.user?.id ?? null;
    }
  }

  return { client, userId, isServiceRole: false };
}
