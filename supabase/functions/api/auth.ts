// Who is calling: a Noggin API key (ngn_...) or a Supabase user token.

import type { SupabaseClient } from '@supabase/supabase-js';
import { ApiError, isUuid } from './http.ts';

export interface Caller {
  userId: string;
  /** The one board an API key is limited to, or null. */
  boardId: string | null;
  scopes: string[];
  /** Id of this request in the API key activity log, for API keys. */
  requestId: number | null;
  /** Rate-limit headers to send with every response to this caller. */
  headers: Record<string, string>;
}

const unauthorized = (message: string) => new ApiError(401, 'Unauthorized', message);

/** Credentials are accepted only in headers: query strings end up in logs. */
function credential(request: Request): string | null {
  const apiKey = request.headers.get('x-api-key')?.trim();
  if (apiKey) return apiKey;
  const match = /^Bearer\s+(\S+)$/i.exec(request.headers.get('authorization')?.trim() ?? '');
  return match ? match[1] : null;
}

/**
 * The caller's IP address. Requests forwarded by the PHP front end
 * (web/api.php) carry the original address, trusted only with the shared
 * NOGGIN_PROXY_SECRET.
 */
export function clientIp(request: Request): string | null {
  const secret = Deno.env.get('NOGGIN_PROXY_SECRET') ?? '';
  const forwarded = request.headers.get('x-noggin-client-ip');
  if (secret && forwarded && timingSafeEqual(request.headers.get('x-noggin-proxy-secret') ?? '', secret)) {
    return forwarded.trim().slice(0, 64);
  }
  return request.headers.get('x-forwarded-for')?.split(',')[0]?.trim() || null;
}

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, '0')).join('');
}

export async function authenticate(
  db: SupabaseClient,
  request: Request,
  path: string,
): Promise<Caller> {
  const token = credential(request);
  if (!token) throw unauthorized('Missing Authorization header or X-API-Key.');

  if (token.startsWith('ngn_')) {
    // One database call checks the key (revoked, expired, over its limit),
    // records the request and returns what the key may access.
    const { data: check, error } = await db.rpc('api_key_begin_request', {
      target_key_hash: await sha256Hex(token),
      request_method: request.method,
      request_path: path.slice(0, 300),
      client_ip: clientIp(request),
    });
    if (error || !check || typeof check !== 'object') {
      console.error('[noggin-api] API key check failed:', error?.message);
      throw new ApiError(503, 'ServiceUnavailable', 'Could not check the API key.');
    }
    const limit = String(check.limit);
    switch (check.status) {
      case 'ok':
        break;
      case 'expired':
        throw unauthorized('This API key has expired.');
      case 'rate_limited':
        throw new ApiError(
          429,
          'TooManyRequests',
          `This API key is limited to ${check.limit} requests a minute. Retry in ${check.retry_after} seconds.`,
          { 'Retry-After': String(check.retry_after), 'X-RateLimit-Limit': limit, 'X-RateLimit-Remaining': '0' },
        );
      default:
        throw unauthorized('Invalid or revoked API key.');
    }
    return {
      userId: check.user_id,
      boardId: check.board_id ?? null,
      scopes: Array.isArray(check.scopes) ? check.scopes : ['read'],
      requestId: Number(check.request_id),
      headers: { 'X-RateLimit-Limit': limit, 'X-RateLimit-Remaining': String(check.remaining) },
    };
  }

  const { data, error } = await db.auth.getUser(token);
  if (error || !isUuid(data.user?.id)) throw unauthorized('Invalid authorization token.');
  return { userId: data.user.id, boardId: null, scopes: ['read', 'write'], requestId: null, headers: {} };
}

/** Records the response status in the API key activity log. */
export async function finishRequest(db: SupabaseClient, caller: Caller | null, status: number): Promise<void> {
  if (!caller?.requestId) return;
  const { error } = await db.rpc('api_key_finish_request', {
    target_request_id: caller.requestId,
    response_status: status,
  });
  if (error) console.error('[noggin-api] Could not record the response status:', error.message);
}
