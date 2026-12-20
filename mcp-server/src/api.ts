import express, { Request, Response, NextFunction } from 'express';
import cors from 'cors';
import crypto from 'crypto';
import dotenv from 'dotenv';
import {
  ALLOWED_IMAGE_TYPES,
  ATTACHMENT_BUCKET,
  ATTACHMENT_LINK_SECONDS,
  UploadValidationError,
  attachmentPath,
  validateImage,
} from './images.js';
import { getSupabase } from './supabase.js';

dotenv.config();

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Maps an unexpected handler error to a response without leaking internals. */
function sendUnexpectedError(res: Response, err: unknown): void {
  if (err instanceof UploadValidationError) {
    res.status(err.status).json({ error: err.code, message: err.message });
    return;
  }
  console.error('[CraneTask REST API] Unexpected error:', err);
  res.status(500).json({ error: 'InternalServerError', message: 'An unexpected error occurred.' });
}

/**
 * Maps a database error to a response. Item and stage rules run in the
 * database and raise check violations with messages written for API users;
 * anything else is logged and reported without internals.
 */
function sendDatabaseError(res: Response, error: { code?: string; message: string }, context: string): void {
  if (error.code === '23514' || error.code === '22P02') {
    res.status(400).json({ error: 'BadRequest', message: error.message });
    return;
  }
  if (error.code === '23503') {
    res.status(400).json({ error: 'BadRequest', message: 'A referenced record does not exist.' });
    return;
  }
  if (error.code === '23505') {
    res.status(409).json({ error: 'Conflict', message: 'The item conflicts with an existing record.' });
    return;
  }
  console.error(`[CraneTask REST API] ${context} failed:`, error);
  res.status(500).json({ error: 'InternalServerError', message: `Failed to ${context}.` });
}

export interface ApiKeyContext {
  id: string;
  userId: string;
  boardId: string | null;
  name: string;
  scopes: string[];
}

declare global {
  namespace Express {
    interface Request {
      apiKeyContext?: ApiKeyContext;
    }
  }
}

export function createApiApp() {
  const app = express();
  // Behind a reverse proxy, set TRUST_PROXY (e.g. "1" or "loopback") so the
  // activity log records the client's IP rather than the proxy's.
  if (process.env.TRUST_PROXY) {
    const hops = Number(process.env.TRUST_PROXY);
    app.set('trust proxy', Number.isInteger(hops) ? hops : process.env.TRUST_PROXY);
  }

  // Enable Cross-Origin Resource Sharing so web apps, portals & widgets can call the API
  app.use(
    cors({
      origin: '*',
      methods: ['GET', 'POST', 'PATCH', 'PUT', 'DELETE', 'OPTIONS'],
      allowedHeaders: ['Content-Type', 'Authorization', 'X-API-Key'],
      exposedHeaders: ['Retry-After', 'X-RateLimit-Limit', 'X-RateLimit-Remaining'],
    })
  );

  // Accept raw image bytes for binary uploads
  app.use(
    express.raw({
      type: ['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'application/octet-stream'],
      limit: '25mb',
    })
  );

  // Accept JSON bodies up to 25mb (supports base64 image uploads)
  app.use(express.json({ limit: '25mb' }));

  // --------------------------------------------------------------------------
  // Health Check
  // --------------------------------------------------------------------------
  app.get(['/health', '/api/v1/health'], (req: Request, res: Response) => {
    res.json({
      status: 'ok',
      service: 'cranetask-rest-api',
      version: '1.0.0',
      timestamp: new Date().toISOString(),
    });
  });

  // --------------------------------------------------------------------------
  // Authentication Middleware
  // --------------------------------------------------------------------------
  const authenticate = async (req: Request, res: Response, next: NextFunction) => {
    // The REST API reads data with the service-role client and authorises each
    // request itself; refuse to run with weaker credentials.
    if (!process.env.SUPABASE_SERVICE_ROLE_KEY) {
      console.error('[CraneTask REST API] SUPABASE_SERVICE_ROLE_KEY is not configured.');
      res.status(503).json({ error: 'ServiceUnavailable', message: 'The API is not configured.' });
      return;
    }

    // Credentials are accepted only in headers: query strings end up in logs.
    const authHeader = req.headers.authorization;
    const xApiKey = req.headers['x-api-key'];
    let token = '';
    if (typeof xApiKey === 'string' && xApiKey.trim()) {
      token = xApiKey.trim();
    } else if (authHeader && /^Bearer\s+/i.test(authHeader)) {
      token = authHeader.replace(/^Bearer\s+/i, '').trim();
    }

    if (!token) {
      res.status(401).json({
        error: 'Unauthorized',
        message: 'Missing API key. Provide it in the Authorization header (Bearer ngn_...) or X-API-Key header.',
      });
      return;
    }

    try {
      const { client } = await getSupabase();

      if (token.startsWith('ngn_')) {
        // One database call checks the key (revoked, expired, over its
        // limit), records the request and returns what the key may access.
        const hash = crypto.createHash('sha256').update(token).digest('hex');
        const { data: check, error: checkError } = await client.rpc('api_key_begin_request', {
          target_key_hash: hash,
          request_method: req.method,
          request_path: req.path,
          client_ip: req.ip ?? null,
        });
        if (checkError || !check) {
          console.error('[CraneTask REST API] API key check failed:', checkError?.message);
          res.status(503).json({ error: 'ServiceUnavailable', message: 'Could not check the API key.' });
          return;
        }

        switch (check.status) {
          case 'ok':
            break;
          case 'expired':
            res.status(401).json({ error: 'Unauthorized', message: 'This API key has expired.' });
            return;
          case 'rate_limited':
            res.setHeader('Retry-After', String(check.retry_after));
            res.setHeader('X-RateLimit-Limit', String(check.limit));
            res.setHeader('X-RateLimit-Remaining', '0');
            res.status(429).json({
              error: 'TooManyRequests',
              message: `This API key is limited to ${check.limit} requests a minute. Retry in ${check.retry_after} seconds.`,
            });
            return;
          default:
            res.status(401).json({ error: 'Unauthorized', message: 'Invalid or revoked API key.' });
            return;
        }

        res.setHeader('X-RateLimit-Limit', String(check.limit));
        res.setHeader('X-RateLimit-Remaining', String(check.remaining));
        // Store the response status once it is sent; failures only lose
        // the status in the activity log.
        res.on('finish', () => {
          client
            .rpc('api_key_finish_request', {
              target_request_id: check.request_id,
              response_status: res.statusCode,
            })
            .then(() => {}, () => {});
        });

        req.apiKeyContext = {
          id: check.key_id,
          userId: check.user_id,
          boardId: check.board_id,
          name: 'API key',
          scopes: Array.isArray(check.scopes) ? check.scopes : ['read'],
        };
        return next();
      }

      const userRes = await client.auth.getUser(token);
      if (userRes.data?.user) {
        req.apiKeyContext = {
          id: userRes.data.user.id,
          userId: userRes.data.user.id,
          boardId: null,
          name: userRes.data.user.email || 'Supabase User',
          scopes: ['read', 'write'],
        };
        return next();
      }

      res.status(401).json({ error: 'Unauthorized', message: 'Invalid authorization token or API key.' });
    } catch (err: any) {
      console.error('[CraneTask REST API] Authentication error:', err?.message);
      res.status(500).json({ error: 'InternalServerError', message: 'Authentication failed.' });
    }
  };

  // Helper: authorise board access. Combines the API key's board restriction
  // with the caller's real role on the board (public.api_board_role), because
  // the service-role client bypasses row-level security.
  type AccessDenial = { status: 403 | 404 | 500; body: { error: string; message: string } };
  const notFound = (message: string): AccessDenial => ({ status: 404, body: { error: 'NotFound', message } });
  const forbidden = (message: string): AccessDenial => ({ status: 403, body: { error: 'Forbidden', message } });

  /**
   * Why the caller may not use a board, or null when they may. Matches the
   * PHP API's require_board_access: a board the caller cannot see is 404 (its
   * existence is not revealed); a key limited to another board, a read-only
   * key writing, or a viewer writing is 403.
   */
  const boardAccessDenial = async (
    req: Request,
    boardId: string | string[] | undefined,
    access: 'read' | 'write' = 'read'
  ): Promise<AccessDenial | null> => {
    const context = req.apiKeyContext;
    const targetId = Array.isArray(boardId) ? boardId[0] : boardId;
    if (!context || !targetId || !UUID_PATTERN.test(targetId)) return notFound('Board not found.');
    if (access === 'write' && !checkWriteScope(req)) return forbidden('This API key has read-only permission.');
    if (context.boardId && context.boardId !== targetId) {
      return forbidden('This API key is not authorised for this board.');
    }

    const { client } = await getSupabase();
    const { data: role, error } = await client.rpc('api_board_role', {
      target_user_id: context.userId,
      target_board_id: targetId,
    });
    if (error) {
      console.error('[CraneTask REST API] api_board_role failed:', error.message);
      return { status: 500, body: { error: 'InternalServerError', message: 'Could not check board access.' } };
    }
    if (!role) return notFound('Board not found.');
    if (access === 'write' && role !== 'owner' && role !== 'editor') {
      return forbidden('You have view-only access to this board.');
    }
    return null;
  };
  const checkWriteScope = (req: Request): boolean => {
    const context = req.apiKeyContext;
    if (!context || !Array.isArray(context.scopes)) return false;
    // Check if permissions explicitly forbid write
    if (context.scopes.length === 1 && (context.scopes[0] === 'read' || context.scopes[0] === 'read_only')) {
      return false;
    }
    return (
      context.scopes.includes('*') ||
      context.scopes.includes('write') ||
      context.scopes.includes('read_write') ||
      context.scopes.includes('all')
    );
  };

  // --------------------------------------------------------------------------
  // 1. Boards / Workspaces
  // --------------------------------------------------------------------------

  // GET /api/v1/boards
  app.get('/api/v1/boards', authenticate, async (req: Request, res: Response) => {
    try {
      const { client } = await getSupabase();
      const context = req.apiKeyContext!;

      // Only boards the caller owns or belongs to (the service-role client
      // bypasses RLS, so this filter is the access control).
      let boardIds: string[];
      if (context.boardId) {
        boardIds = [context.boardId];
      } else {
        const [owned, member] = await Promise.all([
          client.from('boards').select('id').eq('owner_id', context.userId),
          client.from('board_members').select('board_id').eq('user_id', context.userId),
        ]);
        if (owned.error || member.error) {
          res.status(500).json({ error: 'InternalServerError', message: 'Failed to list boards.' });
          return;
        }
        boardIds = [
          ...new Set([
            ...(owned.data ?? []).map((row) => row.id as string),
            ...(member.data ?? []).map((row) => row.board_id as string),
          ]),
        ];
      }
      if (boardIds.length === 0) {
        res.json({ boards: [], count: 0 });
        return;
      }
      const query = client.from('boards').select('*').in('id', boardIds);

      const { data, error } = await query.order('name');
      if (error) {
        sendDatabaseError(res, error, 'list boards');
        return;
      }

      res.json({
        boards: data || [],
        count: data?.length || 0,
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  // GET /api/v1/boards/:boardId
  app.get('/api/v1/boards/:boardId', authenticate, async (req: Request, res: Response) => {
    const { boardId } = req.params;
    const denied = await boardAccessDenial(req, boardId, 'read');
    if (denied) {
      res.status(denied.status).json(denied.body);
      return;
    }

    try {
      const { client } = await getSupabase();
      const [boardRes, stagesRes] = await Promise.all([
        client.from('boards').select('*').eq('id', boardId).maybeSingle(),
        client.from('stages').select('*').eq('board_id', boardId).order('sort_order'),
      ]);

      if (boardRes.error || !boardRes.data) {
        res.status(404).json({ error: 'NotFound', message: 'Board not found.' });
        return;
      }

      res.json({
        board: {
          ...boardRes.data,
          stages: stagesRes.data || [],
        },
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  // --------------------------------------------------------------------------
  // 2. Stories, Tasks, and Epics
  // --------------------------------------------------------------------------

  // GET /api/v1/boards/:boardId/items
  app.get('/api/v1/boards/:boardId/items', authenticate, async (req: Request, res: Response) => {
    const { boardId } = req.params;
    const denied = await boardAccessDenial(req, boardId, 'read');
    if (denied) {
      res.status(denied.status).json(denied.body);
      return;
    }

    const { item_type, status, priority, parent_task_id, search, limit = '100', offset = '0' } = req.query;

    try {
      const { client } = await getSupabase();
      let query = client.from('tasks').select('*').eq('board_id', boardId);

      if (item_type && typeof item_type === 'string') {
        query = query.eq('item_type', item_type.toLowerCase());
      }
      if (status && typeof status === 'string') {
        query = query.eq('status', status);
      }
      if (priority && typeof priority === 'string') {
        query = query.eq('priority', priority.toLowerCase());
      }
      if (parent_task_id && typeof parent_task_id === 'string') {
        query = query.eq('parent_task_id', parent_task_id);
      }
      if (search && typeof search === 'string') {
        // Keep letters, digits, spaces, _ and -: anything else could change
        // the meaning of the filter expression.
        const term = search.replace(/[^\p{L}\p{N}\s_-]/gu, '').trim();
        if (term) {
          query = query.or(`title.ilike.%${term}%,description.ilike.%${term}%`);
        }
      }

      const parsedLimit = Math.min(Math.max(parseInt(limit as string, 10) || 100, 1), 500);
      const parsedOffset = Math.max(parseInt(offset as string, 10) || 0, 0);

      const { data, error } = await query
        .order('sort_order', { ascending: true })
        .order('created_at', { ascending: false })
        .range(parsedOffset, parsedOffset + parsedLimit - 1);

      if (error) {
        sendDatabaseError(res, error, 'list items');
        return;
      }

      res.json({
        items: data || [],
        count: data?.length || 0,
        limit: parsedLimit,
        offset: parsedOffset,
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  // GET /api/v1/items/:itemId
  app.get('/api/v1/items/:itemId', authenticate, async (req: Request, res: Response) => {
    const { itemId } = req.params;

    try {
      const { client } = await getSupabase();
      const [itemRes, commentsRes, childItemsRes] = await Promise.all([
        client.from('tasks').select('*').eq('id', itemId).maybeSingle(),
        client.from('task_comments').select('*').eq('task_id', itemId).order('created_at', { ascending: true }),
        client.from('tasks').select('id, title, item_type, status, priority, story_points, sort_order').eq('parent_task_id', itemId).order('sort_order'),
      ]);

      if (itemRes.error || !itemRes.data) {
        res.status(404).json({ error: 'NotFound', message: 'Item not found.' });
        return;
      }

      const denied = await boardAccessDenial(req, itemRes.data.board_id, 'read');
      if (denied) {
        res.status(denied.status).json(denied.body);
        return;
      }

      res.json({
        item: {
          ...itemRes.data,
          comments: commentsRes.data || [],
          child_items: childItemsRes.data || [],
        },
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  // Helper: handler for creating items / stories
  const handleCreateItem = async (req: Request, res: Response, defaultItemType: 'task' | 'story' | 'epic' | 'bug' = 'task') => {
    if (!checkWriteScope(req)) {
      res.status(403).json({ error: 'Forbidden', message: 'This API key has read-only permission.' });
      return;
    }

    const { boardId } = req.params;
    const denied = await boardAccessDenial(req, boardId, 'write');
    if (denied) {
      res.status(denied.status).json(denied.body);
      return;
    }

    const {
      title,
      description,
      stage_id,
      status,
      item_type,
      priority = 'medium',
      story_points,
      parent_task_id,
      acceptance_criteria = [],
      tags = [],
      attachment_urls = [],
      due_at,
    } = req.body;

    if (!title || typeof title !== 'string' || title.trim().length === 0) {
      res.status(400).json({ error: 'BadRequest', message: 'Item "title" is required' });
      return;
    }

    const context = req.apiKeyContext!;
    const now = new Date().toISOString();
    const taskId = req.body.id || crypto.randomUUID();
    const resolvedItemType = (item_type || defaultItemType).toLowerCase();

    try {
      const { client } = await getSupabase();

      const payload: Record<string, any> = {
        id: taskId,
        board_id: boardId,
        title: title.trim(),
        description: description?.trim() || null,
        priority: priority.toLowerCase(),
        sort_order: 0,
        created_by: context.userId,
        updated_by: context.userId,
        created_at: now,
        updated_at: now,
      };

      // The database places the item: stage_id, else the stage named
      // status, else the board's first stage.
      if (typeof stage_id === 'string' && stage_id) payload.stage_id = stage_id;
      else if (typeof status === 'string' && status.trim()) payload.status = status.trim();
      if (resolvedItemType) payload.item_type = resolvedItemType;
      if (typeof story_points === 'number') payload.story_points = story_points;
      if (parent_task_id) payload.parent_task_id = parent_task_id;
      if (Array.isArray(acceptance_criteria) && acceptance_criteria.length > 0) {
        payload.acceptance_criteria = acceptance_criteria;
      }
      if (Array.isArray(tags) && tags.length > 0) payload.task_tags = tags;
      
      // Auto-upload embedded base64 attachments if sent directly
      const rawAttachments = Array.isArray(attachment_urls) && attachment_urls.length > 0
        ? attachment_urls
        : (Array.isArray(req.body.attachments) ? req.body.attachments : []);

      const processedUrls: string[] = [];
      for (const att of rawAttachments) {
        if (typeof att === 'string') {
          const trimmed = att.trim();
          if (trimmed.startsWith('data:image/') || /^data:[^;]+;base64,/i.test(trimmed)) {
            try {
              const mimeMatch = trimmed.match(/^data:([^;]+);base64,(.*)$/s);
              const cType = mimeMatch ? mimeMatch[1] : 'image/png';
              const b64Data = mimeMatch ? mimeMatch[2] : trimmed.replace(/^data:[^;]+;base64,/i, '');
              const buf = Buffer.from(b64Data.replace(/\s+/g, '+'), 'base64');
              const uploadedUrl = await uploadImageBuffer(boardId as string, 'pre_uploads', buf, 'attachment.png', cType);
              processedUrls.push(uploadedUrl);
              continue;
            } catch (upErr) {
              console.error('[API] Failed to auto-upload base64 attachment:', upErr);
            }
          }
          processedUrls.push(trimmed);
        } else if (att && typeof att === 'object') {
          if (att.url) {
            processedUrls.push(att.url);
          } else if (att.base64) {
            try {
              const cType = att.content_type || att.mimeType || 'image/png';
              const fName = att.file_name || att.fileName || 'attachment.png';
              const cleanB64 = att.base64.replace(/^data:[^;]+;base64,/i, '');
              const buf = Buffer.from(cleanB64.replace(/\s+/g, '+'), 'base64');
              const uploadedUrl = await uploadImageBuffer(boardId as string, 'pre_uploads', buf, fName, cType);
              processedUrls.push(uploadedUrl);
            } catch (upErr) {
              console.error('[API] Failed to auto-upload object base64 attachment:', upErr);
            }
          }
        }
      }
      if (processedUrls.length > 0) {
        payload.attachment_urls = processedUrls;
      }
      if (due_at) payload.due_at = new Date(due_at).toISOString();

      const { data, error } = await client.from('tasks').insert(payload).select().single();
      if (error) {
        sendDatabaseError(res, error, 'create item');
        return;
      }

      res.status(201).json({
        success: true,
        item: data,
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  };

  // POST /api/v1/boards/:boardId/items
  app.post('/api/v1/boards/:boardId/items', authenticate, (req, res) => handleCreateItem(req, res, 'task'));

  // POST /api/v1/boards/:boardId/stories (convenience endpoint)
  app.post('/api/v1/boards/:boardId/stories', authenticate, (req, res) => handleCreateItem(req, res, 'story'));

  // POST /api/v1/boards/:boardId/bugs (convenience endpoint)
  app.post('/api/v1/boards/:boardId/bugs', authenticate, (req, res) => handleCreateItem(req, res, 'bug'));

  // POST /api/v1/boards/:boardId/epics (convenience endpoint)
  app.post('/api/v1/boards/:boardId/epics', authenticate, (req, res) => handleCreateItem(req, res, 'epic'));

  // PATCH /api/v1/items/:itemId
  app.patch('/api/v1/items/:itemId', authenticate, async (req: Request, res: Response) => {
    if (!checkWriteScope(req)) {
      res.status(403).json({ error: 'Forbidden', message: 'This API key has read-only permission.' });
      return;
    }

    const { itemId } = req.params;

    try {
      const { client } = await getSupabase();

      // Check current task
      const { data: existing, error: fetchError } = await client
        .from('tasks')
        .select('*')
        .eq('id', itemId)
        .maybeSingle();

      if (fetchError || !existing) {
        res.status(404).json({ error: 'NotFound', message: 'Item not found.' });
        return;
      }

      const denied = await boardAccessDenial(req, existing.board_id, 'write');
      if (denied) {
        res.status(denied.status).json(denied.body);
        return;
      }

      const updates: Record<string, any> = {
        updated_at: new Date().toISOString(),
        updated_by: req.apiKeyContext!.userId,
      };

      const b = req.body;
      if (b.title !== undefined) updates.title = String(b.title).trim();
      if (b.description !== undefined) updates.description = b.description ? String(b.description).trim() : null;
      if (b.stage_id !== undefined) updates.stage_id = b.stage_id;
      else if (b.status !== undefined) updates.status = String(b.status).trim();
      if (b.priority !== undefined) updates.priority = String(b.priority).toLowerCase().trim();
      if (b.item_type !== undefined) updates.item_type = String(b.item_type).toLowerCase().trim();
      if (b.story_points !== undefined) updates.story_points = b.story_points;
      if (b.parent_task_id !== undefined) updates.parent_task_id = b.parent_task_id;
      if (b.acceptance_criteria !== undefined) updates.acceptance_criteria = b.acceptance_criteria;
      if (b.tags !== undefined) updates.task_tags = b.tags;
      if (b.attachment_urls !== undefined) updates.attachment_urls = b.attachment_urls;
      if (b.due_at !== undefined) updates.due_at = b.due_at ? new Date(b.due_at).toISOString() : null;

      const { data: updated, error: updateError } = await client
        .from('tasks')
        .update(updates)
        .eq('id', itemId)
        .select()
        .single();

      if (updateError) {
        sendDatabaseError(res, updateError, 'update item');
        return;
      }

      res.json({
        success: true,
        item: updated,
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  // DELETE /api/v1/items/:itemId
  app.delete('/api/v1/items/:itemId', authenticate, async (req: Request, res: Response) => {
    if (!checkWriteScope(req)) {
      res.status(403).json({ error: 'Forbidden', message: 'This API key has read-only permission.' });
      return;
    }

    const { itemId } = req.params;

    try {
      const { client } = await getSupabase();
      const { data: existing } = await client.from('tasks').select('board_id').eq('id', itemId).maybeSingle();

      if (!existing) {
        res.status(404).json({ error: 'NotFound', message: 'Item not found.' });
        return;
      }
      const denied = await boardAccessDenial(req, existing.board_id, 'write');
      if (denied) {
        res.status(denied.status).json(denied.body);
        return;
      }

      const { error } = await client.from('tasks').delete().eq('id', itemId);
      if (error) {
        sendDatabaseError(res, error, 'delete item');
        return;
      }

      res.json({
        success: true,
        deleted_id: itemId,
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  // --------------------------------------------------------------------------
  // 3. Image Uploads (Pre-save & Post-save)
  // --------------------------------------------------------------------------

  // Helper: a link that opens a stored attachment for ATTACHMENT_LINK_SECONDS.
  const signedAttachmentUrl = async (path: string): Promise<string> => {
    const { client } = await getSupabase();
    const { data, error } = await client.storage
      .from(ATTACHMENT_BUCKET)
      .createSignedUrl(path, ATTACHMENT_LINK_SECONDS);
    if (error || !data) throw new Error(`Failed to sign attachment: ${error?.message}`);
    return data.signedUrl;
  };

  // Helper: process and upload image bytes to Supabase Storage
  const uploadImageBuffer = async (
    boardId: string,
    prefixId: string,
    buffer: Buffer,
    fileName: string = 'image.png',
    contentType: string = 'image/png'
  ): Promise<string> => {
    const { client } = await getSupabase();
    const detectedType = validateImage(buffer);
    void fileName;
    void contentType;
    const path = `${boardId}/${prefixId}/${crypto.randomUUID()}.${ALLOWED_IMAGE_TYPES[detectedType]}`;

    const { error: uploadError } = await client.storage
      .from('task-attachments')
      .upload(path, buffer, {
        contentType: detectedType,
        upsert: false,
      });

    if (uploadError) {
      throw new Error(`Failed to upload to storage: ${uploadError.message}`);
    }

    const { data: publicUrlData } = client.storage.from('task-attachments').getPublicUrl(path);
    return publicUrlData.publicUrl;
  };

  // POST /api/v1/boards/:boardId/uploads (Upload before task is saved)
  app.post('/api/v1/boards/:boardId/uploads', authenticate, async (req: Request, res: Response) => {
    if (!checkWriteScope(req)) {
      res.status(403).json({ error: 'Forbidden', message: 'This API key has read-only permission.' });
      return;
    }

    const { boardId } = req.params;
    const denied = await boardAccessDenial(req, boardId, 'write');
    if (denied) {
      res.status(denied.status).json(denied.body);
      return;
    }

    try {
      let buffer: Buffer | null = null;
      let fileName = 'upload.png';
      let contentType = 'image/png';

      // 1. Raw binary body
      if (Buffer.isBuffer(req.body) && req.body.length > 0) {
        buffer = req.body;
        contentType = (req.headers['content-type'] as string) || 'image/png';
        if (req.query.filename) fileName = String(req.query.filename);
      }
      // 2. Base64 JSON body: { base64: "...", file_name?: "...", content_type?: "..." }
      else if (req.body && typeof req.body.base64 === 'string') {
        const rawBase64 = req.body.base64.replace(/^data:image\/\w+;base64,/, '');
        buffer = Buffer.from(rawBase64, 'base64');
        if (req.body.file_name) fileName = String(req.body.file_name);
        if (req.body.content_type) contentType = String(req.body.content_type);
      }

      if (!buffer || buffer.length === 0) {
        res.status(400).json({
          error: 'BadRequest',
          message: 'No image data received. Send raw binary with Content-Type header or JSON with { "base64": "..." }',
        });
        return;
      }

      const publicUrl = await uploadImageBuffer(boardId as string, 'pre_uploads', buffer, fileName, contentType);

      res.status(201).json({
        success: true,
        // Store `url` on the item; open the file with `download_url`.
        url: publicUrl,
        download_url: await signedAttachmentUrl(attachmentPath(publicUrl)!),
        download_url_expires_in: ATTACHMENT_LINK_SECONDS,
        file_name: fileName,
        content_type: contentType,
        bytes: buffer.length,
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  // POST /api/v1/items/:itemId/attachments (Upload and immediately append to item)
  app.post('/api/v1/items/:itemId/attachments', authenticate, async (req: Request, res: Response) => {
    if (!checkWriteScope(req)) {
      res.status(403).json({ error: 'Forbidden', message: 'This API key has read-only permission.' });
      return;
    }

    const { itemId } = req.params;

    try {
      const { client } = await getSupabase();

      const { data: existing, error: fetchError } = await client
        .from('tasks')
        .select('*')
        .eq('id', itemId)
        .maybeSingle();

      if (fetchError || !existing) {
        res.status(404).json({ error: 'NotFound', message: 'Item not found.' });
        return;
      }

      const denied = await boardAccessDenial(req, existing.board_id, 'write');
      if (denied) {
        res.status(denied.status).json(denied.body);
        return;
      }

      let buffer: Buffer | null = null;
      let fileName = 'attachment.png';
      let contentType = 'image/png';

      if (Buffer.isBuffer(req.body) && req.body.length > 0) {
        buffer = req.body;
        contentType = (req.headers['content-type'] as string) || 'image/png';
        if (req.query.filename) fileName = String(req.query.filename);
      } else if (req.body && typeof req.body.base64 === 'string') {
        const rawBase64 = req.body.base64.replace(/^data:image\/\w+;base64,/, '');
        buffer = Buffer.from(rawBase64, 'base64');
        if (req.body.file_name) fileName = String(req.body.file_name);
        if (req.body.content_type) contentType = String(req.body.content_type);
      } else if (req.body && typeof req.body.url === 'string') {
        // Direct append of already hosted URL
        const nextUrls = [...(existing.attachment_urls || []), req.body.url];
        const { data: updated } = await client
          .from('tasks')
          .update({ attachment_urls: nextUrls, updated_at: new Date().toISOString() })
          .eq('id', itemId)
          .select()
          .single();

        res.json({ success: true, url: req.body.url, item: updated });
        return;
      }

      if (!buffer || buffer.length === 0) {
        res.status(400).json({
          error: 'BadRequest',
          message: 'No image data received. Send binary image, base64 JSON, or { "url": "..." }',
        });
        return;
      }

      const publicUrl = await uploadImageBuffer(existing.board_id, itemId as string, buffer, fileName, contentType);

      const nextUrls = [...(existing.attachment_urls || []), publicUrl];
      const { data: updated, error: updateError } = await client
        .from('tasks')
        .update({
          attachment_urls: nextUrls,
          updated_at: new Date().toISOString(),
          updated_by: req.apiKeyContext!.userId,
        })
        .eq('id', itemId)
        .select()
        .single();

      if (updateError) {
        sendDatabaseError(res, updateError, 'update item');
        return;
      }

      res.status(201).json({
        success: true,
        url: publicUrl,
        download_url: await signedAttachmentUrl(attachmentPath(publicUrl)!),
        download_url_expires_in: ATTACHMENT_LINK_SECONDS,
        item: updated,
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  // --------------------------------------------------------------------------
  // 4. Comments
  // --------------------------------------------------------------------------

  // GET /api/v1/items/:itemId/comments
  // GET /api/v1/items/:itemId/attachments: links that open the item's attachments
  app.get('/api/v1/items/:itemId/attachments', authenticate, async (req: Request, res: Response) => {
    const { itemId } = req.params;

    try {
      const { client } = await getSupabase();
      const { data: task } = await client
        .from('tasks')
        .select('board_id, attachment_urls')
        .eq('id', itemId)
        .maybeSingle();
      if (!task) {
        res.status(404).json({ error: 'NotFound', message: 'Item not found.' });
        return;
      }
      const denied = await boardAccessDenial(req, task.board_id, 'read');
      if (denied) {
        res.status(denied.status).json(denied.body);
        return;
      }

      const urls: unknown[] = Array.isArray(task.attachment_urls) ? task.attachment_urls : [];
      const attachments = await Promise.all(
        urls
          .filter((url): url is string => typeof url === 'string')
          .map(async (url) => {
            const path = attachmentPath(url);
            if (path === null) return { url, download_url: url };
            // Only sign files stored under this item's board, so a URL copied
            // from another board cannot be used to read that board's files.
            const ownFile = path.startsWith(`${task.board_id}/`);
            return { url, download_url: ownFile ? await signedAttachmentUrl(path) : null };
          }),
      );

      res.json({
        attachments,
        count: attachments.length,
        download_url_expires_in: ATTACHMENT_LINK_SECONDS,
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  app.get('/api/v1/items/:itemId/comments', authenticate, async (req: Request, res: Response) => {
    const { itemId } = req.params;

    try {
      const { client } = await getSupabase();
      const { data: task } = await client.from('tasks').select('board_id').eq('id', itemId).maybeSingle();
      if (!task) {
        res.status(404).json({ error: 'NotFound', message: 'Item not found.' });
        return;
      }
      const denied = await boardAccessDenial(req, task.board_id, 'read');
      if (denied) {
        res.status(denied.status).json(denied.body);
        return;
      }

      const { data, error } = await client
        .from('task_comments')
        .select('*')
        .eq('task_id', itemId)
        .order('created_at', { ascending: true });

      if (error) {
        sendDatabaseError(res, error, 'list comments');
        return;
      }

      res.json({
        comments: data || [],
        count: data?.length || 0,
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  // POST /api/v1/items/:itemId/comments
  app.post('/api/v1/items/:itemId/comments', authenticate, async (req: Request, res: Response) => {
    if (!checkWriteScope(req)) {
      res.status(403).json({ error: 'Forbidden', message: 'This API key has read-only permission.' });
      return;
    }

    const { itemId } = req.params;
    const { body } = req.body;

    if (!body || typeof body !== 'string' || body.trim().length === 0) {
      res.status(400).json({ error: 'BadRequest', message: 'Comment "body" is required' });
      return;
    }

    try {
      const { client } = await getSupabase();

      const { data: task, error: taskError } = await client
        .from('tasks')
        .select('board_id')
        .eq('id', itemId)
        .maybeSingle();

      if (taskError || !task) {
        res.status(404).json({ error: 'NotFound', message: 'Item not found.' });
        return;
      }

      const denied = await boardAccessDenial(req, task.board_id, 'write');
      if (denied) {
        res.status(denied.status).json(denied.body);
        return;
      }

      const { data: comment, error: commentError } = await client
        .from('task_comments')
        .insert({
          task_id: itemId,
          board_id: task.board_id,
          author_id: req.apiKeyContext!.userId,
          body: body.trim(),
        })
        .select()
        .single();

      if (commentError) {
        res.status(500).json({ error: commentError.message });
        return;
      }

      res.status(201).json({
        success: true,
        comment,
      });
    } catch (err: any) {
      sendUnexpectedError(res, err);
    }
  });

  return app;
}

// Allow direct execution: `node dist/api.js`
if (process.env.START_HTTP_API !== 'false') {
  const port = process.env.PORT || process.env.API_PORT || 3000;
  const app = createApiApp();
  app.listen(port, () => {
    console.error(`[CraneTask REST API] Server listening on http://localhost:${port}`);
  });
}
