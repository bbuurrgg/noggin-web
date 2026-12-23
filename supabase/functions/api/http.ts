// Responses, errors and request parsing shared by every route.

export const API_VERSION = '3.0.0';

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function isUuid(value: unknown): value is string {
  return typeof value === 'string' && UUID_PATTERN.test(value);
}

/** A failure the client caused or may see, with the response to send. */
export class ApiError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    message: string,
    readonly headers: Record<string, string> = {},
  ) {
    super(message);
  }
}

export const badRequest = (message: string) => new ApiError(400, 'BadRequest', message);
export const notFound = (message: string) => new ApiError(404, 'NotFound', message);
export const forbidden = (message: string) => new ApiError(403, 'Forbidden', message);

export const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, PATCH, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-API-Key',
  'Access-Control-Expose-Headers': 'Retry-After, X-RateLimit-Limit, X-RateLimit-Remaining',
};

export function json(status: number, body: unknown, headers: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      'Content-Type': 'application/json; charset=utf-8',
      'X-Content-Type-Options': 'nosniff',
      'Cache-Control': 'no-store',
      ...headers,
    },
  });
}

export function errorResponse(error: ApiError, headers: Record<string, string> = {}): Response {
  return json(error.status, { error: error.code, message: error.message }, { ...headers, ...error.headers });
}

/** A Postgres or PostgREST error as returned by supabase-js. */
export interface DatabaseError {
  code?: string;
  message: string;
}

/**
 * The error to answer with for a failed database call. Item, stage and
 * comment rules run in the database and explain themselves; anything else is
 * logged and reported without internals.
 */
export function databaseError(error: DatabaseError, context: string): ApiError {
  switch (error.code) {
    case '23514':
    case '22P02':
      return badRequest(error.message);
    case '23503':
      return badRequest('A referenced record does not exist.');
    case '23505':
      return new ApiError(409, 'Conflict', 'The item conflicts with an existing record.');
    case 'P0002':
      return notFound(error.message);
    case '42501':
      return forbidden(error.message);
  }
  console.error(`[noggin-api] ${context} failed:`, error.code, error.message);
  return new ApiError(502, 'UpstreamError', 'The data service is temporarily unavailable.');
}

/** The rows of a list query; throws the mapped error when it failed. */
export function rows<T>(result: { data: T[] | null; error: DatabaseError | null }, context: string): T[] {
  return check(result, context) ?? [];
}

/** Throws the mapped error when a supabase-js call failed. */
export function check<T>(result: { data: T; error: DatabaseError | null }, context: string): T {
  if (result.error) throw databaseError(result.error, context);
  return result.data;
}

/** The JSON object in the request body, or an empty object. */
export async function readJsonBody(request: Request): Promise<Record<string, unknown>> {
  const type = request.headers.get('content-type') ?? '';
  if (!type.toLowerCase().includes('application/json')) return {};
  try {
    const value = await request.json();
    return value && typeof value === 'object' && !Array.isArray(value) ? value as Record<string, unknown> : {};
  } catch {
    throw badRequest('The request body is not valid JSON.');
  }
}
