/**
 * Defaults and pure helpers for the Pulse coin -> diamond economy.
 *
 * Sources and defaults
 * --------------------
 * - Public SOYO charge settings reported by Dating App Report's hands-on check
 *   (Android, US, Sep 2026): 30 coins per message, 250 coins per voice minute,
 *   1,000 coins per video minute. Pulse owner-configured defaults are 20 coins
 *   per message, 400 per voice minute and 600 per video minute; every rate is
 *   editable in the admin dashboard.
 * - Public SOYO reseller listings (MENA) list packages such as 20,000 coins for
 *   $1.99, 50,000 for $4.99, 100,000 for $9.99, 200,000 for $19.99, 500,000 for
 *   $49.99, 800,000 for $79.99 and 1,000,000 for $99.99. Those are the default
 *   store packages; admins can change every one of them.
 * - SOYO does not publish its coin -> diamond earning share. The default 50%
 *   (`diamondEarnBps = 5000`) is a configurable Pulse default, not a claim
 *   about SOYO. Admins can change it without a code change.
 * - The 5,000 diamonds = $1 USD rate and the 5,000 diamond minimum withdrawal
 *   are the values requested by the product owner. Public reports conflict
 *   (for example a 250,000 diamond / $56 payout implies ~4,464 diamonds per
 *   dollar), so both values are stored in `EconomySettings` and editable in the
 *   admin dashboard.
 */

export const ECONOMY_SETTINGS_ID = 'default';

export type EconomySettingsValues = {
  billingEnabled: boolean;
  chatBillingEnabled: boolean;
  callBillingEnabled: boolean;
  giftEarningEnabled: boolean;
  chatRateCoins: number;
  voiceRateCoinsPerMinute: number;
  videoRateCoinsPerMinute: number;
  diamondEarnBps: number;
  withdrawalsEnabled: boolean;
  requireKyc: boolean;
  diamondsPerUsd: number;
  minWithdrawalDiamonds: number;
  withdrawalFeeBps: number;
  payoutMethods: string[];
  payoutNote: string;
};

export const DEFAULT_ECONOMY_SETTINGS: EconomySettingsValues = {
  billingEnabled: true,
  chatBillingEnabled: true,
  callBillingEnabled: true,
  giftEarningEnabled: true,
  chatRateCoins: 20,
  voiceRateCoinsPerMinute: 400,
  videoRateCoinsPerMinute: 600,
  diamondEarnBps: 5000,
  withdrawalsEnabled: true,
  requireKyc: true,
  diamondsPerUsd: 5000,
  minWithdrawalDiamonds: 5000,
  withdrawalFeeBps: 0,
  payoutMethods: ['bank_transfer', 'paypal', 'gcash', 'payoneer'],
  payoutNote:
    'Manual payout after admin review. Processing usually takes 1-3 business days.',
};

export const KYC_ID_TYPES = ['PASSPORT', 'NATIONAL_ID', 'DRIVERS_LICENSE'] as const;
export const WITHDRAWAL_STATUSES = ['PENDING', 'APPROVED', 'PAID', 'REJECTED', 'CANCELLED'] as const;
export type WithdrawalStatus = (typeof WITHDRAWAL_STATUSES)[number];

export const PAYOUT_METHODS: ReadonlyArray<{ id: string; label: string; accountLabel: string; bankLabel: string }> = [
  { id: 'bank_transfer', label: 'Bank transfer (IBAN / account)', accountLabel: 'IBAN or account number', bankLabel: 'Bank name' },
  { id: 'paypal', label: 'PayPal', accountLabel: 'PayPal email', bankLabel: 'PayPal account name' },
  { id: 'gcash', label: 'GCash', accountLabel: 'GCash mobile number', bankLabel: 'GCash account name' },
  { id: 'payoneer', label: 'Payoneer', accountLabel: 'Payoneer email or account', bankLabel: 'Payoneer account name' },
  { id: 'usdt', label: 'USDT (crypto)', accountLabel: 'Wallet address', bankLabel: 'Network (e.g. TRC20)' },
];

export const ECONOMY_RESEARCH_NOTE =
  'Pulse owner-configured defaults are 20 coins/message, 400 coins/voice minute and 600 coins/video minute (publicly reported SOYO charge settings are 30/250/1,000; all rates are editable here). SOYO does not publish its diamond earning share, so the 50% default is a configurable Pulse setting, not a SOYO figure. The 5,000 diamonds = $1 rate and 5,000 diamond minimum withdrawal are the requested Pulse defaults; public payout reports vary by region and are not official.';

export type CoinPackageSeed = {
  id: string;
  name: string;
  coins: number;
  bonusCoins: number;
  priceCents: number;
  currency: string;
  productId: string;
  description: string;
  popular: boolean;
  sortOrder: number;
  active: boolean;
};

/**
 * Default store packages seeded once into CoinPackageConfig. The admin
 * dashboard can edit, deactivate or add packages at any time. Default pricing
 * uses $1.99 = 1,000 coins (same USD price points, scaled coin amounts).
 */
export const DEFAULT_COIN_PACKAGE_SEEDS: readonly CoinPackageSeed[] = [
  { id: 'coins_20k', name: 'Starter', coins: 1000, bonusCoins: 0, priceCents: 199, currency: 'USD', productId: 'pulse_coins_1000', description: '1,000 coins - about 33 chat messages or 4 voice minutes.', popular: false, sortOrder: 1, active: true },
  { id: 'coins_50k', name: 'Popular', coins: 2500, bonusCoins: 0, priceCents: 499, currency: 'USD', productId: 'pulse_coins_2500', description: '2,500 coins - about 83 chat messages or 10 voice minutes.', popular: true, sortOrder: 2, active: true },
  { id: 'coins_100k', name: 'Value', coins: 5000, bonusCoins: 0, priceCents: 999, currency: 'USD', productId: 'pulse_coins_5000', description: '5,000 coins for regular chats, calls and gifts.', popular: false, sortOrder: 3, active: true },
  { id: 'coins_200k', name: 'Plus', coins: 10000, bonusCoins: 0, priceCents: 1489, currency: 'USD', productId: 'pulse_coins_10000', description: '10,000 coins for heavier calling and gifting.', popular: false, sortOrder: 4, active: true },
  { id: 'coins_500k', name: 'Pro', coins: 25000, bonusCoins: 0, priceCents: 4000, currency: 'USD', productId: 'pulse_coins_25000', description: '25,000 coins for big gifters and longer calls.', popular: false, sortOrder: 5, active: true },
  { id: 'coins_800k', name: 'Elite', coins: 50000, bonusCoins: 0, priceCents: 7999, currency: 'USD', productId: 'pulse_coins_50000', description: '50,000 coins for long video calls and premium gifting.', popular: false, sortOrder: 6, active: true },
  { id: 'coins_1m', name: 'Mega', coins: 100000, bonusCoins: 0, priceCents: 15000, currency: 'USD', productId: 'pulse_coins_100000', description: '100,000 coins - the best rate per coin.', popular: false, sortOrder: 7, active: true },
];

export const COIN_STORE_NOTE =
  'Coin packages are priced in USD and set by Pulse. Web card payments use Stripe Checkout; Google Play and the App Store charge in local store currency. Coins are credited only after the payment is verified.';

// ---------------------------------------------------------------------------
// Pure helpers
// ---------------------------------------------------------------------------

export function normalizeGender(value: unknown): 'man' | 'woman' | 'other' {
  const raw = typeof value === 'string' ? value.trim().toLowerCase() : '';
  if (raw === 'man' || raw === 'male' || raw === 'm') return 'man';
  if (raw === 'woman' || raw === 'female' || raw === 'f') return 'woman';
  return 'other';
}

/** True only for the eligible paid pair: a man paying a woman. */
export function isEligiblePaidPair(payerGender: unknown, earnerGender: unknown): boolean {
  return normalizeGender(payerGender) === 'man' && normalizeGender(earnerGender) === 'woman';
}

/** Diamonds earned for a number of spent coins at the given share (bps). */
export function diamondsForCoins(coins: number, earnBps: number): number {
  if (!Number.isFinite(coins) || !Number.isFinite(earnBps) || coins <= 0 || earnBps <= 0) return 0;
  return Math.max(0, Math.floor((Math.floor(coins) * Math.floor(earnBps)) / 10000));
}

export type WithdrawalMath = {
  diamonds: number;
  feeDiamonds: number;
  netDiamonds: number;
  grossUsdCents: number;
  payoutUsdCents: number;
  diamondsPerUsd: number;
  feeBps: number;
};

/**
 * Converts a diamond withdrawal into USD cents. Both the rate and the fee are
 * snapshotted on the request. Values always round down in the platform's
 * favour so a request can never pay out more than the diamonds are worth.
 */
export function calculateWithdrawalMath(input: {
  diamonds: number;
  diamondsPerUsd: number;
  feeBps: number;
}): WithdrawalMath {
  const diamonds = Math.max(0, Math.floor(input.diamonds));
  const diamondsPerUsd = Math.max(1, Math.floor(input.diamondsPerUsd));
  const feeBps = Math.max(0, Math.min(10000, Math.floor(input.feeBps)));
  const feeDiamonds = Math.floor((diamonds * feeBps) / 10000);
  const netDiamonds = diamonds - feeDiamonds;
  return {
    diamonds,
    feeDiamonds,
    netDiamonds,
    grossUsdCents: Math.floor((diamonds * 100) / diamondsPerUsd),
    payoutUsdCents: Math.floor((netDiamonds * 100) / diamondsPerUsd),
    diamondsPerUsd,
    feeBps,
  };
}

export function formatUsdCents(cents: number): string {
  if (!Number.isFinite(cents)) return '$0.00';
  const fixed = (Math.max(0, Math.round(cents)) / 100).toFixed(2);
  const [whole, decimals] = fixed.split('.');
  return `$${whole.replace(/\B(?=(\d{3})+(?!\d))/g, ',')}.${decimals}`;
}

export function maskAccountNumber(value: unknown): string {
  const raw = typeof value === 'string' ? value.trim() : '';
  if (!raw) return '';
  if (raw.includes('@')) {
    const [name, domain] = raw.split('@');
    const visible = name.slice(0, 2);
    return `${visible}${'*'.repeat(Math.max(2, name.length - 2))}@${domain}`;
  }
  if (raw.length <= 4) return '*'.repeat(raw.length);
  return `${'*'.repeat(Math.min(6, raw.length - 4))}${raw.slice(-4)}`;
}

export function payoutMethodLabel(id: unknown): string {
  const found = PAYOUT_METHODS.find((method) => method.id === String(id ?? '').toLowerCase());
  return found?.label ?? String(id ?? 'Payout');
}

export function parsePayoutMethods(value: unknown): string[] | null {
  if (!Array.isArray(value)) return null;
  const allowed = new Set(PAYOUT_METHODS.map((method) => method.id));
  const cleaned: string[] = [];
  for (const item of value) {
    if (typeof item !== 'string') return null;
    const id = item.trim().toLowerCase();
    if (!allowed.has(id)) return null;
    if (!cleaned.includes(id)) cleaned.push(id);
  }
  return cleaned;
}

export function isUniqueConstraintError(error: unknown): boolean {
  return !!error && typeof error === 'object' && (error as { code?: unknown }).code === 'P2002';
}

/** Properly structured 402 used whenever a sender/earner cannot pay. */
export function insufficientCoins(
  required: number,
  balance: number,
  purpose: string,
): { statusCode: number; code: string; error: string; message: string; required: number; balance: number } {
  return {
    statusCode: 402,
    code: 'INSUFFICIENT_COINS',
    error: 'Payment Required',
    message: `You need ${required.toLocaleString('en-US')} coins to ${purpose}, but your balance is ${balance.toLocaleString('en-US')} coins. Buy coins to continue.`,
    required,
    balance,
  };
}
