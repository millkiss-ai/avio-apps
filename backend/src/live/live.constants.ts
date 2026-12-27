import { BadRequestException } from '@nestjs/common';

export const LIVE_CATEGORIES = ['Chat', 'Music', 'Gaming', 'Dance', 'Lifestyle', 'Other'] as const;

export const LIVE_LIMITS = {
  minTitleLength: 3,
  maxTitleLength: 80,
  defaultTake: 30,
  maxTake: 50,
} as const;

export const LIVE_ROOM_STATUSES = ['live', 'ended', 'all'] as const;

/** Trims and validates a live room title (3-80 characters). */
export function normalizeLiveTitle(value: unknown): string {
  if (typeof value !== 'string') throw new BadRequestException('Live title is required');
  const title = value.trim().replace(/\s+/g, ' ');
  if (title.length < LIVE_LIMITS.minTitleLength) {
    throw new BadRequestException(`Live title must be at least ${LIVE_LIMITS.minTitleLength} characters`);
  }
  if (title.length > LIVE_LIMITS.maxTitleLength) {
    throw new BadRequestException(`Live title must be at most ${LIVE_LIMITS.maxTitleLength} characters`);
  }
  return title;
}

/** Case-insensitive match against the supported live categories (defaults to Chat). */
export function normalizeLiveCategory(value: unknown): string {
  if (value === undefined || value === null || value === '') return LIVE_CATEGORIES[0];
  if (typeof value !== 'string') throw new BadRequestException('Invalid live category');
  const match = LIVE_CATEGORIES.find((category) => category.toLowerCase() === value.trim().toLowerCase());
  if (!match) throw new BadRequestException(`Live category must be one of: ${LIVE_CATEGORIES.join(', ')}`);
  return match;
}

export function normalizeLiveStatus(value: unknown): (typeof LIVE_ROOM_STATUSES)[number] {
  if (value === undefined || value === null || value === '') return 'live';
  if (typeof value !== 'string') throw new BadRequestException('Invalid live status filter');
  const status = value.trim().toLowerCase();
  if (!(LIVE_ROOM_STATUSES as readonly string[]).includes(status)) {
    throw new BadRequestException('Live status filter must be live, ended, or all');
  }
  return status as (typeof LIVE_ROOM_STATUSES)[number];
}
