import { BadRequestException } from '@nestjs/common';
import { CHAT_LIMITS } from './chat.constants';

export type MediaMessageType = 'IMAGE' | 'VIDEO' | 'AUDIO' | 'FILE';

const DATA_URL =
  /^data:([a-z0-9!#$&^_.+-]+\/[a-z0-9!#$&^_.+-]+)((?:;[a-z0-9=.+-]+)*);base64,([A-Za-z0-9+/=\s]+)$/i;
const REMOTE_URL = /^https?:\/\/\S+$/i;

const IMAGE_MIMES = new Set(['image/png', 'image/jpeg', 'image/jpg', 'image/pjpeg', 'image/webp', 'image/gif']);
const VIDEO_MIMES = new Set([
  'video/mp4',
  'video/webm',
  'video/quicktime',
  'video/ogg',
  'video/x-matroska',
]);
const AUDIO_MIMES = new Set([
  'audio/webm',
  'audio/ogg',
  'audio/mpeg',
  'audio/mp3',
  'audio/mp4',
  'audio/m4a',
  'audio/x-m4a',
  'audio/wav',
  'audio/x-wav',
  'audio/wave',
  'audio/aac',
  'audio/opus',
  'audio/x-opus',
  'audio/3gpp',
  'audio/amr',
]);

export interface ValidatedMedia {
  url: string;
  mime: string;
  size: number | null;
  name: string | null;
  remote: boolean;
}

function maxBytesFor(type: MediaMessageType): number {
  switch (type) {
    case 'IMAGE':
      return CHAT_LIMITS.maxImageBytes;
    case 'VIDEO':
      return CHAT_LIMITS.maxVideoBytes;
    case 'AUDIO':
      return CHAT_LIMITS.maxAudioBytes;
    case 'FILE':
    default:
      return CHAT_LIMITS.maxFileBytes;
  }
}

function maxMbFor(type: MediaMessageType): number {
  switch (type) {
    case 'IMAGE':
      return CHAT_LIMITS.maxImageMb;
    case 'VIDEO':
      return CHAT_LIMITS.maxVideoMb;
    case 'AUDIO':
      return CHAT_LIMITS.maxAudioMb;
    case 'FILE':
    default:
      return CHAT_LIMITS.maxFileMb;
  }
}

/** Validates that a mime type is acceptable for the given kind of chat media. */
export function isAllowedMime(type: MediaMessageType, mime: string): boolean {
  const value = mime.toLowerCase();
  if (type === 'IMAGE') return IMAGE_MIMES.has(value);
  if (type === 'VIDEO') return VIDEO_MIMES.has(value);
  if (type === 'AUDIO') return AUDIO_MIMES.has(value);
  // Any well-formed non-empty mime is accepted for generic files.
  return /^[a-z0-9][a-z0-9.+-]*\/[a-z0-9][a-z0-9.+-]*$/.test(value);
}

/** Strips paths, control characters and excess length from an uploaded file name. */
export function sanitizeFileName(name: unknown, fallback = 'file'): string {
  if (typeof name !== 'string') return fallback;
  const base = name.split(/[\\/]/).pop() ?? '';
  // eslint-disable-next-line no-control-regex
  const cleaned = base.replace(/[\u0000-\u001f\u007f]/g, '').trim();
  const trimmed = cleaned.slice(0, CHAT_LIMITS.maxFileNameLength).trim();
  return trimmed || fallback;
}

function mimeForUrl(type: MediaMessageType, url: string): string {
  let path = url;
  try {
    path = new URL(url).pathname;
  } catch {
    path = url;
  }
  const ext = path.split('.').pop()?.toLowerCase() ?? '';
  const imageMap: Record<string, string> = {
    png: 'image/png',
    jpg: 'image/jpeg',
    jpeg: 'image/jpeg',
    webp: 'image/webp',
    gif: 'image/gif',
  };
  const videoMap: Record<string, string> = {
    mp4: 'video/mp4',
    m4v: 'video/mp4',
    webm: 'video/webm',
    mov: 'video/quicktime',
    ogv: 'video/ogg',
  };
  if (type === 'IMAGE' && imageMap[ext]) return imageMap[ext];
  if (type === 'VIDEO' && videoMap[ext]) return videoMap[ext];
  if (type === 'IMAGE') return 'image/jpeg';
  if (type === 'VIDEO') return 'video/mp4';
  return 'application/octet-stream';
}

function defaultFileName(type: MediaMessageType, mime: string): string {
  const subtype = mime.split('/')[1]?.split(';')[0] ?? 'bin';
  const normalized = subtype.replace(/[^a-z0-9]/gi, '').toLowerCase();
  if (type === 'AUDIO') {
    const ext = normalized === 'mpeg' || normalized === 'mp3' ? 'mp3' : normalized === 'webm' ? 'webm' : 'audio';
    return `voice-message.${ext}`;
  }
  if (type === 'IMAGE') return `photo.${normalized === 'jpeg' ? 'jpg' : normalized}`;
  if (type === 'VIDEO') return `video.${normalized === 'quicktime' ? 'mov' : normalized}`;
  return 'file';
}

/** Exact decoded byte length of a base64 payload without allocating a Buffer. */
export function decodedBase64Size(payload: string): number {
  const clean = payload.replace(/\s+/g, '');
  if (!clean || !/^[A-Za-z0-9+/]*={0,2}$/.test(clean) || clean.length % 4 === 1) {
    throw new BadRequestException('Attachment is not valid base64 data');
  }
  if (clean.includes('=') && clean.length % 4 !== 0) {
    throw new BadRequestException('Attachment is not valid base64 data');
  }
  const padding = clean.endsWith('==') ? 2 : clean.endsWith('=') ? 1 : 0;
  return Math.floor((clean.length * 3) / 4) - padding;
}

/**
 * Validates an attachment for a chat message and returns the normalised
 * media fields. Accepts inline base64 data URLs (size + mime enforced) or
 * direct https links for photos, videos and files.
 */
export function validateChatMedia(type: MediaMessageType, value: unknown, fileName?: unknown): ValidatedMedia {
  if (typeof value !== 'string' || !value.trim()) {
    throw new BadRequestException('Attachment data is required');
  }
  const raw = value.trim();
  const fallbackName = sanitizeFileName(fileName, '');

  if (REMOTE_URL.test(raw)) {
    if (type === 'AUDIO') throw new BadRequestException('Voice messages must be recorded in the app');
    if (raw.length > 2048) throw new BadRequestException('Attachment link is too long');
    const mime = mimeForUrl(type, raw);
    let remoteName = fallbackName;
    if (!remoteName) {
      try {
        const last = new URL(raw).pathname.split('/').filter(Boolean).pop() ?? '';
        remoteName = sanitizeFileName(decodeURIComponent(last), defaultFileName(type, mime));
      } catch {
        remoteName = defaultFileName(type, mime);
      }
    }
    return { url: raw, mime, size: null, name: remoteName || defaultFileName(type, mime), remote: true };
  }

  const match = DATA_URL.exec(raw);
  if (!match) throw new BadRequestException('Attachment must be a base64 data URL');
  const mime = match[1].toLowerCase();
  const payload = match[3];
  if (!isAllowedMime(type, mime)) {
    const label = type === 'IMAGE' ? 'photo' : type === 'VIDEO' ? 'video' : type === 'AUDIO' ? 'voice message' : 'file';
    throw new BadRequestException(`This ${label} format is not supported`);
  }
  const size = decodedBase64Size(payload);
  if (size <= 0) throw new BadRequestException('Attachment is empty');
  if (size > maxBytesFor(type)) {
    throw new BadRequestException(`Attachment is too large. Maximum size is ${maxMbFor(type)} MB`);
  }
  const name = fallbackName || defaultFileName(type, mime);
  return { url: `data:${mime};base64,${payload.replace(/\s+/g, '')}`, mime, size, name, remote: false };
}

/** Truncates text to a short, single-line preview. */
export function previewText(text: unknown, maxLength = 140): string {
  if (typeof text !== 'string') return '';
  const normalized = text.replace(/\s+/g, ' ').trim();
  if (normalized.length <= maxLength) return normalized;
  return `${normalized.slice(0, Math.max(0, maxLength - 1))}…`;
}

/** Runs an async mapper with bounded concurrency while keeping input order. */
export async function mapLimit<T, R>(items: T[], limit: number, mapper: (item: T, index: number) => Promise<R>): Promise<R[]> {
  const results = new Array<R>(items.length);
  let next = 0;
  const workers = Array.from({ length: Math.min(Math.max(limit, 1), items.length || 1) }, async () => {
    while (next < items.length) {
      const index = next++;
      results[index] = await mapper(items[index], index);
    }
  });
  await Promise.all(workers);
  return results;
}
