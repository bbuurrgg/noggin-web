// Image uploads and links to attachments in the private bucket.

import type { SupabaseClient } from '@supabase/supabase-js';
import { ApiError, badRequest } from './http.ts';

export const MAX_UPLOAD_BYTES = 10 * 1024 * 1024;
/** Signed attachment links are valid for one hour. */
export const ATTACHMENT_LINK_SECONDS = 3600;
const BUCKET = 'task-attachments';

const EXTENSIONS: Record<string, string> = {
  'image/png': 'png',
  'image/jpeg': 'jpg',
  'image/gif': 'gif',
  'image/webp': 'webp',
};

/** The Supabase address clients use (it differs from SUPABASE_URL locally). */
function publicBaseUrl(): string {
  return (Deno.env.get('NOGGIN_PUBLIC_URL') || Deno.env.get('SUPABASE_URL') || '').replace(/\/+$/, '');
}

/** The image type from its first bytes, or null for anything else. */
export function detectImageType(bytes: Uint8Array): string | null {
  const ascii = (start: number, end: number) => String.fromCharCode(...bytes.subarray(start, end));
  if ([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a].every((b, i) => bytes[i] === b)) return 'image/png';
  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'image/jpeg';
  if (ascii(0, 6) === 'GIF87a' || ascii(0, 6) === 'GIF89a') return 'image/gif';
  if (ascii(0, 4) === 'RIFF' && ascii(8, 12) === 'WEBP') return 'image/webp';
  return null;
}

/**
 * The path inside the attachments bucket that `url` refers to, or null for
 * any other URL. Stored attachment URLs identify a file; they do not open it.
 */
export function attachmentPath(url: string): string | null {
  const match = /\/storage\/v1\/object\/(?:public\/|authenticated\/|sign\/)?task-attachments\/([^?#]+)/.exec(url);
  if (!match) return null;
  const path = decodeURIComponent(match[1]);
  return path.length === 0 || path.includes('..') ? null : path;
}

/** A link that opens a stored attachment for ATTACHMENT_LINK_SECONDS. */
export async function signedAttachmentUrl(db: SupabaseClient, path: string): Promise<string> {
  const { data, error } = await db.storage.from(BUCKET).createSignedUrl(path, ATTACHMENT_LINK_SECONDS);
  if (error || !data) {
    console.error('[noggin-api] Could not sign an attachment:', error?.message);
    throw new ApiError(502, 'UpstreamError', 'The file service is temporarily unavailable.');
  }
  const signed = new URL(data.signedUrl);
  return publicBaseUrl() + signed.pathname + signed.search;
}

export interface StoredImage {
  url: string;
  download_url: string;
  download_url_expires_in: number;
  fileName: string;
  mimeType: string;
  size: number;
}

/** Checks the bytes are an allowed image and stores them under the board. */
export async function storeImage(
  db: SupabaseClient,
  boardId: string,
  bytes: Uint8Array,
  fileName: string,
): Promise<StoredImage> {
  if (bytes.length === 0) throw badRequest('No image data received.');
  if (bytes.length > MAX_UPLOAD_BYTES) {
    throw new ApiError(413, 'PayloadTooLarge', 'Images must be 10 MB or smaller.');
  }
  const mimeType = detectImageType(bytes);
  if (!mimeType) {
    throw new ApiError(415, 'UnsupportedMediaType', 'Only PNG, JPEG, GIF and WebP images are accepted.');
  }

  const path = `${boardId}/pre_uploads/${crypto.randomUUID()}.${EXTENSIONS[mimeType]}`;
  const { error } = await db.storage.from(BUCKET).upload(path, bytes, { contentType: mimeType, upsert: false });
  if (error) {
    console.error('[noggin-api] Storage upload failed:', error.message);
    throw new ApiError(502, 'UpstreamError', 'The file service is temporarily unavailable.');
  }
  return {
    // Store `url` on the item; open the file with `download_url`.
    url: `${publicBaseUrl()}/storage/v1/object/public/${BUCKET}/${path}`,
    download_url: await signedAttachmentUrl(db, path),
    download_url_expires_in: ATTACHMENT_LINK_SECONDS,
    fileName: fileName.split(/[\\/]/).pop() || `upload.${EXTENSIONS[mimeType]}`,
    mimeType,
    size: bytes.length,
  };
}

export function decodeBase64Image(value: string): Uint8Array {
  let clean = value.trim();
  const dataUrl = /^data:[^;]+;base64,(.*)$/is.exec(clean);
  if (dataUrl) clean = dataUrl[1];
  try {
    return Uint8Array.from(atob(clean.replace(/ /g, '+').replace(/\s/g, '')), (c) => c.charCodeAt(0));
  } catch {
    throw badRequest('Image data is not valid base64.');
  }
}

function isHttpUrl(value: string): boolean {
  try {
    const url = new URL(value);
    return url.protocol === 'https:' || url.protocol === 'http:';
  } catch {
    return false;
  }
}

/** Attachment entries (URLs or base64 images) as stored URLs. */
export async function resolveAttachments(db: SupabaseClient, raw: unknown, boardId: string): Promise<string[]> {
  if (!Array.isArray(raw)) return [];
  const urls: string[] = [];
  for (let entry of raw) {
    if (entry && typeof entry === 'object' && typeof (entry as Record<string, unknown>).url === 'string') {
      entry = (entry as Record<string, unknown>).url;
    }
    if (typeof entry === 'string') {
      const value = entry.trim();
      if (value.startsWith('data:')) {
        urls.push((await storeImage(db, boardId, decodeBase64Image(value), 'attachment')).url);
      } else if (isHttpUrl(value)) {
        urls.push(value);
      } else {
        throw badRequest('Attachments must be http(s) URLs or base64 image data.');
      }
    } else if (entry && typeof entry === 'object' && typeof (entry as Record<string, unknown>).base64 === 'string') {
      const object = entry as Record<string, unknown>;
      const name = String(object.fileName ?? object.file_name ?? 'attachment');
      urls.push((await storeImage(db, boardId, decodeBase64Image(object.base64 as string), name)).url);
    }
  }
  return urls;
}
