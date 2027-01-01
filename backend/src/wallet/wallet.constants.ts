import { COUNTRIES } from '../profile/profile.constants';

/**
 * Server-owned coin store, reward and payment-method definitions for Module 10
 * (Coins & Wallet). The API is authoritative: the client only sends a package
 * id or reward id and the server decides coins, prices and bonus amounts.
 */

export type CoinPackage = {
  id: string;
  name: string;
  coins: number;
  bonusCoins: number;
  totalCoins: number;
  priceCents: number;
  currency: string;
  /** Store product id used by Google Play Billing and Apple In-App Purchase. */
  productId: string;
  description: string;
  popular: boolean;
};

export const COIN_CURRENCY = 'USD';

export const COIN_PACKAGES: readonly CoinPackage[] = [
  {
    id: 'starter',
    name: 'Starter package',
    coins: 100,
    bonusCoins: 0,
    totalCoins: 100,
    priceCents: 99,
    currency: COIN_CURRENCY,
    productId: 'pulse_coins_starter',
    description: 'A quick top-up for small gifts.',
    popular: false,
  },
  {
    id: 'standard',
    name: 'Standard package',
    coins: 500,
    bonusCoins: 50,
    totalCoins: 550,
    priceCents: 499,
    currency: COIN_CURRENCY,
    productId: 'pulse_coins_standard',
    description: 'Everyday coins with a 10% bonus.',
    popular: true,
  },
  {
    id: 'premium',
    name: 'Premium package',
    coins: 1200,
    bonusCoins: 180,
    totalCoins: 1380,
    priceCents: 999,
    currency: COIN_CURRENCY,
    productId: 'pulse_coins_premium',
    description: 'More coins for LIVE nights, with a 15% bonus.',
    popular: false,
  },
  {
    id: 'vip',
    name: 'VIP package',
    coins: 6500,
    bonusCoins: 1300,
    totalCoins: 7800,
    priceCents: 4999,
    currency: COIN_CURRENCY,
    productId: 'pulse_coins_vip',
    description: 'Best value for big gifters, with a 20% bonus.',
    popular: false,
  },
] as const;

export const COIN_STORE_NOTE =
  'Coin packages are priced in USD. Google Play and the App Store charge in your local currency using their store price tiers; web card payments are processed by Stripe Checkout.';

export type RewardCadence = 'daily' | 'weekly';

export type WalletRewardDefinition = {
  id: string;
  title: string;
  description: string;
  coins: number;
  cadence: RewardCadence;
};

export const WALLET_REWARDS: readonly WalletRewardDefinition[] = [
  {
    id: 'daily',
    title: 'Daily reward',
    description: 'Claim 10 free coins once each day (UTC).',
    coins: 10,
    cadence: 'daily',
  },
  {
    id: 'weekly',
    title: 'Weekly reward',
    description: 'Claim 50 free coins once each week (UTC).',
    coins: 50,
    cadence: 'weekly',
  },
] as const;

export type PaymentProviderId = 'GOOGLE_PLAY' | 'APP_STORE' | 'WEB_GATEWAY';
export type PaymentMethodId = 'google_play' | 'app_store' | 'web_gateway';
export type PaymentPlatform = 'android' | 'ios' | 'web';

export type PaymentMethodDefinition = {
  id: PaymentMethodId;
  provider: PaymentProviderId;
  name: string;
  shortName: string;
  description: string;
  platforms: PaymentPlatform[];
  badge: string;
};

export const PAYMENT_METHODS: readonly PaymentMethodDefinition[] = [
  {
    id: 'google_play',
    provider: 'GOOGLE_PLAY',
    name: 'Google Play Billing',
    shortName: 'Google Play',
    description:
      'Buy coin packages inside the Pulse Android app with the payment method saved to your Google Play account.',
    platforms: ['android'],
    badge: 'Android app',
  },
  {
    id: 'app_store',
    provider: 'APP_STORE',
    name: 'Apple In-App Purchase',
    shortName: 'App Store',
    description:
      'Buy coin packages inside the Pulse iPhone and iPad app using your Apple ID payment method.',
    platforms: ['ios'],
    badge: 'iPhone & iPad',
  },
  {
    id: 'web_gateway',
    provider: 'WEB_GATEWAY',
    name: 'Card & wallet checkout',
    shortName: 'Web checkout',
    description:
      'Secure Stripe Checkout on the web with a card or supported wallet. Coins are credited only after Stripe confirms payment.',
    platforms: ['web'],
    badge: 'Web',
  },
] as const;

/** Worldwide payment coverage: every country, grouped by continent. */
export const LAUNCH_COUNTRIES = COUNTRIES.map(({ code, name, continent }) => ({ code, name, continent }));

export const PAYMENT_METHODS_NOTE =
  'Google Play Billing is used inside the Android app, Apple In-App Purchase inside the iOS app, and Stripe Checkout for web purchases. App-store prices follow the local store tier; the USD package list price is shown for reference.';

export const TRANSACTION_TYPES = [
  'ALL',
  'COIN_PURCHASE',
  'GIFT_SENT',
  'GIFT_RECEIVED',
  'REWARD',
  'REFUND',
  'CALL_CHARGE',
  'CHAT_CHARGE',
  'ADJUSTMENT',
] as const;

export type WalletTransactionFilter = (typeof TRANSACTION_TYPES)[number];

export const UNPAID_PURCHASE_STATUSES = ['PENDING', 'FAILED', 'CANCELLED'] as const;

export const CALL_CHARGES_ENABLED = false;

export function findCoinPackage(packageId: unknown): CoinPackage | null {
  if (typeof packageId !== 'string') return null;
  const id = packageId.trim().toLowerCase();
  return COIN_PACKAGES.find((pkg) => pkg.id === id) ?? null;
}

export function findWalletReward(rewardId: unknown): WalletRewardDefinition | null {
  if (typeof rewardId !== 'string') return null;
  const id = rewardId.trim().toLowerCase();
  return WALLET_REWARDS.find((reward) => reward.id === id) ?? null;
}

export function formatUsdPrice(cents: number): string {
  if (!Number.isFinite(cents)) return '$0.00';
  const fixed = (cents / 100).toFixed(2);
  // Thousands separators, e.g. $1,234.56.
  const [whole, decimals] = fixed.split('.');
  const grouped = whole.replace(/\B(?=(\d{3})+(?!\d))/g, ',');
  return `$${grouped}.${decimals}`;
}

export function publicCoinPackage(pkg: CoinPackage) {
  return {
    ...pkg,
    priceLabel: formatUsdPrice(pkg.priceCents),
  };
}

function utcDateKey(date: Date): string {
  return date.toISOString().slice(0, 10);
}

export function isoWeekKey(date: Date): string {
  const day = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
  const weekday = day.getUTCDay() || 7;
  day.setUTCDate(day.getUTCDate() + 4 - weekday);
  const yearStart = new Date(Date.UTC(day.getUTCFullYear(), 0, 1));
  const week = Math.ceil(((day.getTime() - yearStart.getTime()) / 86_400_000 + 1) / 7);
  return `${day.getUTCFullYear()}-W${String(week).padStart(2, '0')}`;
}

export function rewardPeriodKey(cadence: RewardCadence, now: Date = new Date()): string {
  return cadence === 'daily' ? utcDateKey(now) : isoWeekKey(now);
}

export function rewardNextAvailableAt(cadence: RewardCadence, now: Date = new Date()): string {
  const next = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  if (cadence === 'daily') {
    next.setUTCDate(next.getUTCDate() + 1);
  } else {
    const weekday = next.getUTCDay() || 7; // Monday = 1 ... Sunday = 7
    const daysUntilNextMonday = 8 - weekday;
    next.setUTCDate(next.getUTCDate() + daysUntilNextMonday);
  }
  return next.toISOString();
}

export function rewardProviderRef(rewardId: string, periodKey: string): string {
  return `reward:${rewardId}:${periodKey}`;
}

export function parseRewardProviderRef(providerRef: string | null | undefined): { id: string; period: string } | null {
  if (!providerRef) return null;
  const match = /^reward:([a-z_]+):(.+)$/.exec(providerRef);
  if (!match) return null;
  return { id: match[1], period: match[2] };
}
