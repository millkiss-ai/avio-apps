import { BadRequestException } from '@nestjs/common';
import {
  CITIES_BY_COUNTRY,
  COUNTRIES,
  GALLERY_LIMITS,
  GALLERY_VISIBILITIES,
  GENDERS,
  RELATIONSHIP_INTENTS,
  RELATIONSHIP_STATUSES,
} from './profile.constants';

const STATUS_ALIASES: Record<string, string> = {
  single: 'Single',
  dating: 'Dating',
  'in a relationship': 'In a Relationship',
  engaged: 'Engaged',
  married: 'Married',
  'prefer not to say': 'Prefer Not to Say',
  // Legacy values from earlier builds.
  separated: 'Single',
  divorced: 'Single',
  widowed: 'Single',
};

const INTENT_ALIASES: Record<string, string> = {
  'looking for love': 'Looking for Love',
  love: 'Looking for Love',
  'short-term, open to long': 'Looking for Love',
  'looking for friendship': 'Looking for Friendship',
  friendship: 'Looking for Friendship',
  'new friends': 'Looking for Friendship',
  'looking for a serious relationship': 'Looking for a Serious Relationship',
  'serious relationship': 'Looking for a Serious Relationship',
  'long-term relationship': 'Looking for a Serious Relationship',
  'long-term partner': 'Looking for a Serious Relationship',
  'long-term, open to short': 'Looking for a Serious Relationship',
  'looking for marriage': 'Looking for Marriage',
  marriage: 'Looking for Marriage',
  'not looking for a relationship': 'Not Looking for a Relationship',
  'short-term fun': 'Not Looking for a Relationship',
  'still figuring it out': 'Not Looking for a Relationship',
};

const GENDER_ALIASES: Record<string, string> = {
  woman: 'Woman',
  female: 'Woman',
  man: 'Man',
  male: 'Man',
  'non-binary': 'Non-binary',
  nonbinary: 'Non-binary',
  'non binary': 'Non-binary',
};

const COUNTRY_BY_NAME: Record<string, string> = COUNTRIES.reduce(
  (acc, country) => {
    acc[country.name.toLowerCase()] = country.code;
    acc[country.code.toLowerCase()] = country.code;
    return acc;
  },
  {} as Record<string, string>,
);

export function normalizeStatus(input: unknown): string | null {
  if (typeof input !== 'string') return null;
  return STATUS_ALIASES[input.trim().toLowerCase()] ?? null;
}

export function normalizeIntent(input: unknown): string | null {
  if (typeof input !== 'string') return null;
  return INTENT_ALIASES[input.trim().toLowerCase()] ?? null;
}

export function normalizeGender(input: unknown): string | null {
  if (typeof input !== 'string') return null;
  return GENDER_ALIASES[input.trim().toLowerCase()] ?? null;
}

export function normalizeCountry(input: unknown): string | null {
  if (typeof input !== 'string') return null;
  return COUNTRY_BY_NAME[input.trim().toLowerCase()] ?? null;
}

export function countryName(code: string | null | undefined): string | null {
  if (!code) return null;
  return COUNTRIES.find((country) => country.code === code)?.name ?? code;
}

export function normalizeVisibility(input: unknown): string | null {
  if (typeof input !== 'string') return null;
  const value = input.trim().toUpperCase();
  return GALLERY_VISIBILITIES.some((option) => option.value === value) ? value : null;
}

export function citiesFor(country: string | null | undefined): string[] {
  return country ? CITIES_BY_COUNTRY[country] ?? [] : [];
}

/** Whole years between a birthday and a reference day. */
export function ageFromBirthday(birthday: Date, now: Date = new Date()): number {
  let age = now.getUTCFullYear() - birthday.getUTCFullYear();
  const monthDelta = now.getUTCMonth() - birthday.getUTCMonth();
  if (monthDelta < 0 || (monthDelta === 0 && now.getUTCDate() < birthday.getUTCDate())) {
    age -= 1;
  }
  return age;
}

/**
 * Parses a birthday from `YYYY-MM-DD` (preferred) or an ISO date string.
 * Rejects impossible dates such as 2001-02-30.
 */
export function parseBirthday(input: unknown): Date | null {
  if (typeof input !== 'string') return null;
  const value = input.trim();
  const match = /^(\d{4})-(\d{2})-(\d{2})(?:T.*)?$/.exec(value);
  if (!match) return null;
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  if (year < 1900 || month < 1 || month > 12 || day < 1 || day > 31) return null;
  const date = new Date(Date.UTC(year, month - 1, day));
  if (
    date.getUTCFullYear() !== year ||
    date.getUTCMonth() !== month - 1 ||
    date.getUTCDate() !== day
  ) {
    return null;
  }
  return date;
}

export function birthdayToInput(birthday: Date): string {
  const year = birthday.getUTCFullYear();
  const month = String(birthday.getUTCMonth() + 1).padStart(2, '0');
  const day = String(birthday.getUTCDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

export function isOnlineAt(lastActiveAt: Date | null | undefined, windowMs: number, now: Date = new Date()): boolean {
  return lastActiveAt instanceof Date && now.getTime() - lastActiveAt.getTime() <= windowMs;
}

const PHOTO_DATA_URL = /^data:image\/(png|jpe?g|webp|gif);base64,([A-Za-z0-9+/=\s]+)$/i;
const VIDEO_DATA_URL = /^data:video\/(mp4|webm|quicktime|ogg|x-matroska);base64,([A-Za-z0-9+/=\s]+)$/i;
const REMOTE_URL = /^https?:\/\/\S+$/i;

function decodedBase64Bytes(payload: string): number {
  return Buffer.byteLength(payload.replace(/\s+/g, ''), 'base64');
}

/** Validates an image supplied as a data URL (or an https URL) for avatar/cover fields. */
export function validateImageUrl(value: unknown, field: string, maxBytes = GALLERY_LIMITS.photoMaxBytes): string {
  if (typeof value !== 'string') {
    throw new BadRequestException(`${field} must be an image`);
  }
  const trimmed = value.trim();
  if (REMOTE_URL.test(trimmed)) {
    if (trimmed.length > 2048) throw new BadRequestException(`${field} URL is too long`);
    return trimmed;
  }
  const match = PHOTO_DATA_URL.exec(trimmed);
  if (!match) {
    throw new BadRequestException(`${field} must be a PNG, JPEG, WebP or GIF image`);
  }
  if (decodedBase64Bytes(match[2]) > maxBytes) {
    throw new BadRequestException(`${field} is too large (max ${Math.round(maxBytes / (1024 * 1024))} MB)`);
  }
  return trimmed;
}

/** Validates a gallery upload and returns its decoded size in bytes. */
export function validateGalleryMedia(dataUrl: unknown, type: 'PHOTO' | 'VIDEO'): number {
  const label = type === 'PHOTO' ? 'Photo' : 'Video';
  if (typeof dataUrl !== 'string' || !dataUrl.trim()) {
    throw new BadRequestException(`Choose a ${type === 'PHOTO' ? 'photo' : 'video'} to upload`);
  }
  const trimmed = dataUrl.trim();
  const pattern = type === 'PHOTO' ? PHOTO_DATA_URL : VIDEO_DATA_URL;
  const match = pattern.exec(trimmed);
  if (!match) {
    throw new BadRequestException(
      type === 'PHOTO'
        ? 'Photos must be PNG, JPEG, WebP or GIF images'
        : 'Videos must be MP4, WebM, MOV or OGG files',
    );
  }
  const size = decodedBase64Bytes(match[2]);
  const maxBytes = type === 'PHOTO' ? GALLERY_LIMITS.photoMaxBytes : GALLERY_LIMITS.videoMaxBytes;
  if (size > maxBytes) {
    throw new BadRequestException(
      `${label} is too large (max ${Math.round(maxBytes / (1024 * 1024))} MB)`,
    );
  }
  return size;
}

export const ALLOWED_STATUSES = RELATIONSHIP_STATUSES;
export const ALLOWED_INTENTS = RELATIONSHIP_INTENTS;
export const ALLOWED_GENDERS = GENDERS;
