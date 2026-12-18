// Signs a user in with a username and password without revealing the email
// address behind the username.
//
// POST { "username": "...", "password": "..." }
//   200 { "access_token", "refresh_token", "expires_in", "expires_at", "token_type" }
//   400 { "error": "invalid_credentials" }   unknown username or wrong password
//   429 { "error": "too_many_attempts" }     5 failures per username or 20 per
//                                            IP address in 15 minutes
//
// The response is the same for an unknown username and a wrong password, so
// the endpoint cannot be used to find out which usernames exist.

import { createClient } from 'npm:@supabase/supabase-js@2';

const usernamePattern = /^[a-z0-9_]{3,24}$/i;

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

const invalidCredentials = () => json(400, { error: 'invalid_credentials' });

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (request.method !== 'POST') return json(405, { error: 'method_not_allowed' });

  let username = '';
  let password = '';
  try {
    const body = await request.json();
    username = typeof body.username === 'string' ? body.username.trim() : '';
    password = typeof body.password === 'string' ? body.password : '';
  } catch {
    return json(400, { error: 'invalid_request' });
  }
  if (!usernamePattern.test(username) || password.length === 0 || password.length > 256) {
    return invalidCredentials();
  }

  const url = Deno.env.get('SUPABASE_URL')!;
  const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const clientIp = request.headers.get('x-forwarded-for')?.split(',')[0]?.trim() || null;

  const { data: allowed, error: throttleError } = await admin.rpc('check_username_sign_in', {
    target_username: username,
    client_ip: clientIp,
  });
  if (throttleError) {
    console.error('check_username_sign_in failed', throttleError);
    return json(500, { error: 'server_error' });
  }
  if (!allowed) return json(429, { error: 'too_many_attempts' });

  const record = (succeeded: boolean) =>
    admin.rpc('record_username_sign_in', {
      target_username: username,
      client_ip: clientIp,
      was_successful: succeeded,
    });

  const { data: email, error: lookupError } = await admin.rpc('login_email_for_username', {
    target_username: username,
  });
  if (lookupError) {
    console.error('login_email_for_username failed', lookupError);
    return json(500, { error: 'server_error' });
  }
  if (typeof email !== 'string' || email.length === 0) {
    await record(false);
    return invalidCredentials();
  }

  // Sign in as the user with the public key, exactly as the app would.
  const publicClient = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await publicClient.auth.signInWithPassword({ email, password });
  if (error || !data.session) {
    await record(false);
    // Unconfirmed accounts get their own answer: the user already proved the
    // password, so this reveals nothing to a stranger.
    if (error?.code === 'email_not_confirmed') return json(400, { error: 'email_not_confirmed' });
    return invalidCredentials();
  }

  await record(true);
  const session = data.session;
  return json(200, {
    access_token: session.access_token,
    refresh_token: session.refresh_token,
    expires_in: session.expires_in,
    expires_at: session.expires_at,
    token_type: session.token_type,
  });
});
