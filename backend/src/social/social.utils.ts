import { BadRequestException } from '@nestjs/common';
import {
  FEED_SCOPES,
  FeedScope,
  POST_AUDIENCES,
  POST_AUDIENCE_LABELS,
  PostAudience,
  SOCIAL_LIMITS,
} from './social.constants';

export interface PostMediaInput {
  type: 'PHOTO' | 'VIDEO';
  url: string;
  caption: string | null;
  sizeBytes: number;
}

const PHOTO_DATA_URL = /^data:image\/(png|jpe?g|webp|gif);base64,([A-Za-z0-9+/=\s]+)$/i;
const VIDEO_DATA_URL = /^data:video\/(mp4|webm|quicktime|ogg|x-matroska);base64,([A-Za-z0-9+/=\s]+)$/i;
const REMOTE_MEDIA_URL = /^https?:\/\/\S+$/i;
const VIDEO_URL_HINT = /\.(mp4|webm|mov|ogg|ogv)(\?|#|$)/i;
const HASHTAG_IN_TEXT = /#([A-Za-z0-9_]+)/g;
const HASHTAG_TOKEN = /^[A-Za-z0-9_]{1,30}$/;

/** Best-effort media type for legacy URL lists (no explicit type stored). */
export function mediaTypeFromUrl(url: string): 'PHOTO' | 'VIDEO' {
  const value = String(url ?? '').trim().toLowerCase();
  if (value.startsWith('data:video/')) return 'VIDEO';
  return VIDEO_URL_HINT.test(value) ? 'VIDEO' : 'PHOTO';
}

function decodedBase64Bytes(payload: string, label: string): number {
  const clean = payload.replace(/\s+/g, '');
  if (!clean || !/^[A-Za-z0-9+/]*={0,2}$/.test(clean) || clean.length % 4 === 1) {
    throw new BadRequestException(`${label} is not valid base64 data`);
  }
  if (clean.includes('=') && clean.length % 4 !== 0) {
    throw new BadRequestException(`${label} is not valid base64 data`);
  }
  const padding = clean.endsWith('==') ? 2 : clean.endsWith('=') ? 1 : 0;
  return Math.floor((clean.length * 3) / 4) - padding;
}

/** Trims post body text and enforces the 2,000 character limit. */
export function normalizePostText(value: unknown): string {
  if (value === undefined || value === null) return '';
  if (typeof value !== 'string') throw new BadRequestException('Post text must be text');
  const text = value.replace(/\r\n/g, '\n').trim();
  if (text.length > SOCIAL_LIMITS.maxTextLength) {
    throw new BadRequestException(
      `Post text cannot be longer than ${SOCIAL_LIMITS.maxTextLength} characters`,
    );
  }
  return text;
}

/** Trims a photo/video caption; blank captions become null. */
export function normalizeCaption(value: unknown, label = 'Caption'): string | null {
  if (value === undefined || value === null) return null;
  if (typeof value !== 'string') throw new BadRequestException(`${label} must be text`);
  const caption = value.trim();
  if (!caption) return null;
  if (caption.length > SOCIAL_LIMITS.maxCaptionLength) {
    throw new BadRequestException(
      `${label} cannot be longer than ${SOCIAL_LIMITS.maxCaptionLength} characters`,
    );
  }
  return caption;
}

function normalizeMediaType(value: unknown): 'PHOTO' | 'VIDEO' {
  if (typeof value !== 'string') {
    throw new BadRequestException('Media type must be PHOTO or VIDEO');
  }
  const type = value.trim().toUpperCase();
  if (type === 'PHOTO' || type === 'IMAGE') return 'PHOTO';
  if (type === 'VIDEO') return 'VIDEO';
  throw new BadRequestException('Media type must be PHOTO or VIDEO');
}

/** Validates one photo/video upload: type, data URL/URL, base64 size and caption. */
export function validatePostMediaItem(raw: unknown, index: number): PostMediaInput {
  const position = index + 1;
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    throw new BadRequestException(`Media item ${position} is invalid`);
  }
  const input = raw as Record<string, unknown>;
  const type = normalizeMediaType(input.type ?? 'PHOTO');
  const noun = type === 'PHOTO' ? 'Photo' : 'Video';
  const label = `${noun} ${position}`;

  const rawUrl =
    typeof input.dataUrl === 'string'
      ? input.dataUrl
      : typeof input.url === 'string'
        ? input.url
        : '';
  const url = rawUrl.trim();
  if (!url) throw new BadRequestException(`Choose a ${type === 'PHOTO' ? 'photo' : 'video'} to upload`);

  const caption = normalizeCaption(input.caption, `${label} caption`);

  if (REMOTE_MEDIA_URL.test(url)) {
    // Remote media links are stored as-is; they carry no upload bytes to size.
    return { type, url, caption, sizeBytes: 0 };
  }

  const pattern = type === 'PHOTO' ? PHOTO_DATA_URL : VIDEO_DATA_URL;
  const match = pattern.exec(url);
  if (!match) {
    throw new BadRequestException(
      type === 'PHOTO'
        ? `${label} must be a PNG, JPEG, WebP or GIF image`
        : `${label} must be an MP4, WebM, MOV, OGG or MKV video`,
    );
  }
  const maxBytes = type === 'PHOTO' ? SOCIAL_LIMITS.photoMaxBytes : SOCIAL_LIMITS.videoMaxBytes;
  const maxMb = type === 'PHOTO' ? SOCIAL_LIMITS.photoMaxMb : SOCIAL_LIMITS.videoMaxMb;
  const sizeBytes = decodedBase64Bytes(match[2], label);
  if (sizeBytes <= 0) throw new BadRequestException(`${label} is empty`);
  if (sizeBytes > maxBytes) {
    throw new BadRequestException(`${label} is too large (max ${maxMb} MB)`);
  }
  return { type, url, caption, sizeBytes };
}

/**
 * Normalizes new-style `media: [{ type, dataUrl, caption }]` uploads, or the
 * legacy `mediaUrls: string[]` list sent by older clients.
 */
export function normalizePostMedia(rawMedia: unknown, legacyMediaUrls: unknown): PostMediaInput[] {
  const items: PostMediaInput[] = [];
  const max = SOCIAL_LIMITS.maxMedia;

  if (rawMedia !== undefined && rawMedia !== null) {
    if (!Array.isArray(rawMedia)) throw new BadRequestException('Media must be a list');
    if (rawMedia.length > max) {
      throw new BadRequestException(`You can attach up to ${max} photos or videos to a post`);
    }
    rawMedia.forEach((raw, index) => items.push(validatePostMediaItem(raw, index)));
    const totalBytes = items.reduce((sum, item) => sum + item.sizeBytes, 0);
    if (totalBytes > SOCIAL_LIMITS.maxTotalMediaBytes) {
      throw new BadRequestException(
        `Attachments are too large together (max ${SOCIAL_LIMITS.maxTotalMediaMb} MB per post)`,
      );
    }
    return items;
  }

  if (legacyMediaUrls !== undefined && legacyMediaUrls !== null) {
    if (!Array.isArray(legacyMediaUrls)) throw new BadRequestException('Media must be a list');
    if (legacyMediaUrls.length > max) {
      throw new BadRequestException(`You can attach up to ${max} photos or videos to a post`);
    }
    legacyMediaUrls.forEach((raw, index) => {
      if (typeof raw !== 'string' || !raw.trim()) {
        throw new BadRequestException(`Media item ${index + 1} is invalid`);
      }
      const url = raw.trim();
      items.push(
        validatePostMediaItem(
          { type: mediaTypeFromUrl(url), dataUrl: url },
          index,
        ),
      );
    });
  }
  const totalBytes = items.reduce((sum, item) => sum + item.sizeBytes, 0);
  if (totalBytes > SOCIAL_LIMITS.maxTotalMediaBytes) {
    throw new BadRequestException(
      `Attachments are too large together (max ${SOCIAL_LIMITS.maxTotalMediaMb} MB per post)`,
    );
  }
  return items;
}

/**
 * Combines explicit hashtags with `#tags` written in the post text and media
 * captions. Tags are stored lowercase without `#`, de-duplicated and capped at
 * 10. Invalid explicit tags are rejected rather than silently dropped.
 */
export function normalizeHashtags(explicit: unknown, texts: string[]): string[] {
  const tags: string[] = [];
  const add = (value: string) => {
    const tag = value.trim().replace(/^#+/, '').toLowerCase();
    if (tag && !tags.includes(tag)) tags.push(tag);
  };

  if (explicit !== undefined && explicit !== null) {
    if (!Array.isArray(explicit)) throw new BadRequestException('Hashtags must be a list');
    for (const raw of explicit) {
      if (typeof raw !== 'string') throw new BadRequestException('Hashtags must be text');
      const cleaned = raw.trim().replace(/^#+/, '');
      if (!cleaned) continue;
      if (!HASHTAG_TOKEN.test(cleaned)) {
        throw new BadRequestException(
          'Hashtags can use letters, numbers and underscores only (up to 30 characters)',
        );
      }
      add(cleaned);
    }
  }

  for (const text of texts) {
    const matches = String(text ?? '').matchAll(HASHTAG_IN_TEXT);
    for (const match of matches) {
      const candidate = match[1];
      if (candidate.length >= 1 && candidate.length <= SOCIAL_LIMITS.maxHashtagLength) {
        add(candidate);
      }
    }
  }

  if (tags.length > SOCIAL_LIMITS.maxHashtags) {
    throw new BadRequestException(
      `You can add up to ${SOCIAL_LIMITS.maxHashtags} hashtags per post`,
    );
  }
  return tags;
}

export function normalizeAudience(value: unknown): PostAudience {
  if (value === undefined || value === null) return 'PUBLIC';
  if (typeof value !== 'string') {
    throw new BadRequestException('Audience must be Everyone, Followers or Only me');
  }
  const normalized = value.trim().toUpperCase();
  if (!normalized) return 'PUBLIC';
  if ((POST_AUDIENCES as readonly string[]).includes(normalized)) {
    return normalized as PostAudience;
  }
  throw new BadRequestException('Audience must be Everyone, Followers or Only me');
}

export function audienceLabel(audience: unknown): string {
  const key = typeof audience === 'string' ? (audience.trim().toUpperCase() as PostAudience) : 'PUBLIC';
  return POST_AUDIENCE_LABELS[key] ?? POST_AUDIENCE_LABELS.PUBLIC;
}

export function validateCommentText(value: unknown): string {
  if (typeof value !== 'string') throw new BadRequestException('Comment cannot be empty');
  const text = value.replace(/\r\n/g, '\n').trim();
  if (!text) throw new BadRequestException('Comment cannot be empty');
  if (text.length > SOCIAL_LIMITS.maxCommentLength) {
    throw new BadRequestException(
      `Comment cannot be longer than ${SOCIAL_LIMITS.maxCommentLength} characters`,
    );
  }
  return text;
}

export function validateReportReason(value: unknown): string {
  if (typeof value !== 'string' || !value.trim()) {
    throw new BadRequestException('Choose a reason for the report');
  }
  const reason = value.trim();
  if (reason.length > SOCIAL_LIMITS.maxReportReasonLength) {
    throw new BadRequestException('Report reason is too long');
  }
  return reason;
}

export function validateReportDetails(value: unknown): string | null {
  if (value === undefined || value === null) return null;
  if (typeof value !== 'string') throw new BadRequestException('Report details must be text');
  const details = value.trim();
  if (!details) return null;
  if (details.length > SOCIAL_LIMITS.maxReportDetailsLength) {
    throw new BadRequestException(
      `Report details cannot be longer than ${SOCIAL_LIMITS.maxReportDetailsLength} characters`,
    );
  }
  return details;
}

export function normalizeFeedScope(value: unknown): FeedScope {
  if (value === undefined || value === null || value === '') return 'recommended';
  if (typeof value !== 'string') throw new BadRequestException('Feed scope must be text');
  const scope = value.trim().toLowerCase();
  if ((FEED_SCOPES as readonly string[]).includes(scope)) return scope as FeedScope;
  throw new BadRequestException(
    `Unknown feed scope "${value}". Use recommended, following, new or trending.`,
  );
}

export function parseHashtagFilter(value: unknown): string | null {
  if (value === undefined || value === null) return null;
  if (typeof value !== 'string') throw new BadRequestException('Invalid hashtag filter');
  const tag = value.trim().replace(/^#+/, '').toLowerCase();
  if (!tag) return null;
  if (!HASHTAG_TOKEN.test(tag)) throw new BadRequestException('Invalid hashtag filter');
  return tag;
}

export function parsePageNumber(
  value: unknown,
  fallback: number,
  min: number,
  max: number,
): number {
  if (value === undefined || value === null || value === '') return fallback;
  const parsed = typeof value === 'number' ? value : Number.parseInt(String(value), 10);
  if (!Number.isFinite(parsed)) return fallback;
  return Math.min(Math.max(Math.trunc(parsed), min), max);
}

export function normalizeSearchQuery(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const query = value.trim();
  if (!query) return null;
  return query.slice(0, SOCIAL_LIMITS.maxSearchLength);
}

/** Whether a viewer may see a post with this audience. */
export function canViewPostAudience(
  audience: string | null | undefined,
  isOwner: boolean,
  followsAuthor: boolean,
): boolean {
  if (isOwner) return true;
  const value = (audience ?? 'PUBLIC').toUpperCase();
  if (value === 'PRIVATE') return false;
  if (value === 'FOLLOWERS') return followsAuthor;
  return true;
}

/** Weighted engagement used for recommended and trending rankings. */
export function postEngagementScore(counts: {
  likeCount: number;
  commentCount: number;
  shareCount: number;
  saveCount: number;
}): number {
  return counts.likeCount * 3 + counts.commentCount * 4 + counts.shareCount * 3 + counts.saveCount * 2;
}

function ageHours(createdAt: Date | string, now: Date): number {
  const created = createdAt instanceof Date ? createdAt : new Date(createdAt);
  const diff = now.getTime() - created.getTime();
  return Number.isFinite(diff) ? Math.max(0, diff / 3_600_000) : 0;
}

export function scoreRecommended(
  engagement: number,
  createdAt: Date | string,
  now: Date,
  sharedInterests = 0,
): number {
  const age = ageHours(createdAt, now);
  return (engagement + 2) / Math.pow(age + 4, 0.55) + sharedInterests * 2;
}

export function scoreTrending(engagement: number, createdAt: Date | string, now: Date): number {
  const age = ageHours(createdAt, now);
  return engagement / Math.pow(age + 2, 0.6);
}

export function sharedInterestCount(a: unknown, b: unknown): number {
  const left = Array.isArray(a) ? a : [];
  const right = new Set(
    (Array.isArray(b) ? b : [])
      .filter((item): item is string => typeof item === 'string')
      .map((item) => item.trim().toLowerCase())
      .filter(Boolean),
  );
  if (!right.size) return 0;
  const seen = new Set<string>();
  let shared = 0;
  for (const item of left) {
    if (typeof item !== 'string') continue;
    const key = item.trim().toLowerCase();
    if (!key || seen.has(key)) continue;
    seen.add(key);
    if (right.has(key)) shared += 1;
  }
  return shared;
}

/** Clipboard text returned by the share endpoint. */
export function buildShareText(input: {
  displayName: string;
  username: string;
  text: string;
  hashtags: string[];
  mediaCount: number;
}): string {
  const lines = [`${input.displayName} (@${input.username}) on Pulse`];
  const body = input.text.trim();
  if (body) {
    lines.push('', body);
  } else if (input.mediaCount > 0) {
    lines.push(
      '',
      `[Shared ${input.mediaCount} ${input.mediaCount === 1 ? 'attachment' : 'attachments'} on Pulse]`,
    );
  }
  if (input.hashtags.length) {
    lines.push('', input.hashtags.map((tag) => `#${tag}`).join(' '));
  }
  return lines.join('\n');
}
