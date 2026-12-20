/** Image upload rules shared by the REST API and the MCP server. */

export const MAX_UPLOAD_BYTES = 10 * 1024 * 1024;

export const ALLOWED_IMAGE_TYPES: Record<string, string> = {
  'image/png': 'png',
  'image/jpeg': 'jpg',
  'image/gif': 'gif',
  'image/webp': 'webp',
};

/** Raised for client-side upload problems (bad type or size). */
export class UploadValidationError extends Error {
  /** HTTP status and error code to answer with (the same as the PHP API). */
  constructor(
    message: string,
    readonly status: 400 | 413 | 415 = 400,
    readonly code: 'BadRequest' | 'PayloadTooLarge' | 'UnsupportedMediaType' = 'BadRequest'
  ) {
    super(message);
  }
}

/** Identifies an allowed image type from its magic bytes. */
export function detectImageType(buffer: Buffer): string | null {
  if (buffer.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'image/png';
  if (buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) return 'image/jpeg';
  const head = buffer.subarray(0, 6).toString('ascii');
  if (head === 'GIF87a' || head === 'GIF89a') return 'image/gif';
  if (buffer.subarray(0, 4).toString('ascii') === 'RIFF' && buffer.subarray(8, 12).toString('ascii') === 'WEBP') {
    return 'image/webp';
  }
  return null;
}

/** Validates image bytes and returns their MIME type, or throws. */
export function validateImage(buffer: Buffer): string {
  if (buffer.length === 0) {
    throw new UploadValidationError('No image data received.');
  }
  if (buffer.length > MAX_UPLOAD_BYTES) {
    throw new UploadValidationError('Images must be 10 MB or smaller.', 413, 'PayloadTooLarge');
  }
  const type = detectImageType(buffer);
  if (!type) {
    throw new UploadValidationError(
      'Only PNG, JPEG, GIF and WebP images are accepted.',
      415,
      'UnsupportedMediaType'
    );
  }
  return type;
}

/** The private bucket that holds item attachments. */
export const ATTACHMENT_BUCKET = 'task-attachments';

/** Signed attachment links are valid for one hour. */
export const ATTACHMENT_LINK_SECONDS = 3600;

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
