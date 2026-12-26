import { BadRequestException } from '@nestjs/common';
import { GIFT_BY_CODE, GIFT_CATEGORIES, GIFT_LIMITS, GiftCatalogItem } from './gifts.constants';

export function parseTake(value: unknown, fallback = GIFT_LIMITS.defaultTake): number {
  if (value === undefined || value === null || value === '') return fallback;
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(1, Math.min(Math.floor(n), GIFT_LIMITS.maxTake));
}

export function parseSkip(value: unknown): number {
  if (value === undefined || value === null || value === '') return 0;
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) return 0;
  return Math.max(0, Math.floor(n));
}

export function resolveGift(code: unknown): GiftCatalogItem {
  if (typeof code !== 'string' || !code.trim()) {
    throw new BadRequestException('Gift is required');
  }
  const gift = GIFT_BY_CODE.get(code.trim().toLowerCase());
  if (!gift) throw new BadRequestException('Selected gift was not found');
  return gift;
}

export function resolveCategory(value: unknown): string | null {
  if (value === undefined || value === null || value === '' || value === 'all') return null;
  if (typeof value !== 'string') throw new BadRequestException('Invalid gift category');
  const id = value.trim().toLowerCase();
  const match = GIFT_CATEGORIES.find((category) => category.id === id);
  if (!match) throw new BadRequestException('Invalid gift category');
  return match.id;
}
