import { BadRequestException } from '@nestjs/common';
import {
  GIFT_BY_CODE,
  GIFT_CATEGORIES,
  GIFT_LIMITS,
  GiftCatalogItem,
  GiftCategoryId,
} from './gifts.constants';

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

export type VerifiedGift = GiftCatalogItem & { priceCoins: number };

export function resolveGift(code: unknown): VerifiedGift {
  if (typeof code !== 'string' || !code.trim()) {
    throw new BadRequestException('Gift is required');
  }
  const gift = GIFT_BY_CODE.get(code.trim().toLowerCase());
  if (!gift) throw new BadRequestException('Selected gift was not found');
  if (!gift.verified) {
    throw new BadRequestException(
      `${gift.name} cannot be sent yet because its TikTok coin price is not verified. ${gift.verificationNote ?? ''}`.trim(),
    );
  }
  if (gift.priceCoins === null) {
    throw new BadRequestException(`${gift.name} cannot be sent because its TikTok coin price is unknown.`);
  }
  return { ...gift, priceCoins: gift.priceCoins };
}

export function resolveCategory(value: unknown): GiftCategoryId | null {
  if (value === undefined || value === null || value === '' || value === 'all') return null;
  if (typeof value !== 'string') throw new BadRequestException('Invalid gift category');
  const id = value.trim().toLowerCase();
  const match = GIFT_CATEGORIES.find((category) => category.id === id);
  if (!match) throw new BadRequestException('Invalid gift category');
  return match.id;
}

/** Normalizes the catalogue search box input (`q` query param). */
export function normalizeGiftSearch(value: unknown): string {
  if (value === undefined || value === null) return '';
  if (typeof value !== 'string') throw new BadRequestException('Invalid gift search');
  return value.trim().replace(/\s+/g, ' ').toLowerCase().slice(0, 80);
}

/** Every whitespace-separated token must match the gift's searchable text. */
export function matchesGiftSearch(gift: GiftCatalogItem, query: string): boolean {
  if (!query) return true;
  const haystack = [
    gift.name,
    gift.code.replace(/_/g, ' '),
    gift.category,
    gift.categoryLabel,
    gift.description,
    String(gift.priceCoins ?? ''),
  ]
    .join(' ')
    .toLowerCase();
  return query.split(' ').every((token) => haystack.includes(token));
}
