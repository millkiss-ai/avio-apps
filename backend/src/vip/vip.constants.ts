import { formatUsdPrice } from '../wallet/wallet.constants';

/**
 * Server-owned VIP membership catalogue for Module 11 (Pages 43-45).
 * The API is authoritative: clients send only a plan id and the server
 * decides price, billing interval and which benefits a plan includes.
 */

export const VIP_CURRENCY = 'USD';
export const VIP_BILLING_INTERVAL = 'month' as const;

export const VIP_PLAN_IDS = ['basic', 'silver', 'gold', 'premium'] as const;
export type VipPlanId = (typeof VIP_PLAN_IDS)[number];

export const VIP_BENEFIT_KEYS = [
  'vip_badge',
  'visibility_boost',
  'advanced_discovery_filters',
  'profile_customisation',
  'exclusive_gifts',
  'daily_matching',
] as const;
export type VipBenefitKey = (typeof VIP_BENEFIT_KEYS)[number];

export type VipBenefitDefinition = {
  key: VipBenefitKey;
  title: string;
  description: string;
};

export const VIP_BENEFITS: readonly VipBenefitDefinition[] = [
  {
    key: 'vip_badge',
    title: 'VIP badge',
    description:
      'A visible VIP badge on your profile and across Pulse so members can see your status.',
  },
  {
    key: 'visibility_boost',
    title: 'Profile visibility boost',
    description:
      'Your profile gets extra reach in discovery and recommendations so more people can find you.',
  },
  {
    key: 'advanced_discovery_filters',
    title: 'Advanced discovery filters',
    description:
      'Use advanced discovery filters to narrow matches by intent, interests, rank and more.',
  },
  {
    key: 'profile_customisation',
    title: 'Additional profile customisation',
    description:
      'Extra profile customisation options to make your page stand out from the crowd.',
  },
  {
    key: 'exclusive_gifts',
    title: 'Exclusive gifts',
    description: 'Unlock VIP-only gifts and extras that are not available to Basic members.',
  },
  {
    key: 'daily_matching',
    title: 'Additional daily matching opportunities',
    description: 'Get extra daily Quick Match opportunities on top of the standard daily limit.',
  },
] as const;

export type VipPlan = {
  id: VipPlanId;
  name: string;
  priceCents: number;
  priceLabel: string;
  priceCaption: string;
  currency: string;
  interval: 'forever' | 'month';
  intervalLabel: string;
  productId: string | null;
  tagline: string;
  description: string;
  popular: boolean;
  rank: number;
  benefitKeys: VipBenefitKey[];
};

export const VIP_PLANS: readonly VipPlan[] = [
  {
    id: 'basic',
    name: 'Basic',
    priceCents: 0,
    priceLabel: '$0',
    priceCaption: 'Free forever',
    currency: VIP_CURRENCY,
    interval: 'forever',
    intervalLabel: 'forever',
    productId: null,
    tagline: 'Everything you need to get started.',
    description: 'The free Pulse membership. No expiry and no renewal — your account stays Basic until you upgrade.',
    popular: false,
    rank: 0,
    benefitKeys: [],
  },
  {
    id: 'silver',
    name: 'Silver',
    priceCents: 499,
    priceLabel: '$4.99',
    priceCaption: '$4.99 / month',
    currency: VIP_CURRENCY,
    interval: 'month',
    intervalLabel: 'month',
    productId: 'pulse_vip_silver_monthly',
    tagline: 'Stand out and get seen more.',
    description: 'Silver unlocks the VIP badge, a profile visibility boost and additional daily matching opportunities.',
    popular: false,
    rank: 1,
    benefitKeys: ['vip_badge', 'visibility_boost', 'daily_matching'],
  },
  {
    id: 'gold',
    name: 'Gold',
    priceCents: 999,
    priceLabel: '$9.99',
    priceCaption: '$9.99 / month',
    currency: VIP_CURRENCY,
    interval: 'month',
    intervalLabel: 'month',
    productId: 'pulse_vip_gold_monthly',
    tagline: 'More ways to discover great matches.',
    description:
      'Gold adds advanced discovery filters and exclusive gifts on top of every Silver benefit.',
    popular: true,
    rank: 2,
    benefitKeys: [
      'vip_badge',
      'visibility_boost',
      'advanced_discovery_filters',
      'exclusive_gifts',
      'daily_matching',
    ],
  },
  {
    id: 'premium',
    name: 'Premium',
    priceCents: 1999,
    priceLabel: '$19.99',
    priceCaption: '$19.99 / month',
    currency: VIP_CURRENCY,
    interval: 'month',
    intervalLabel: 'month',
    productId: 'pulse_vip_premium_monthly',
    tagline: 'The complete VIP experience.',
    description: 'Premium includes every benefit — badge, boost, filters, customisation, exclusive gifts and daily matches.',
    popular: false,
    rank: 3,
    benefitKeys: [...VIP_BENEFIT_KEYS],
  },
] as const;

export const VIP_PLANS_NOTE =
  'VIP plans are billed monthly in USD through Stripe Checkout. Your membership and benefits are activated only after the server verifies payment; Basic is free forever.';

export const VIP_PAYMENT_METHOD_ID = 'web_gateway';
export const VIP_PAYMENT_METHOD_PROVIDER = 'WEB_GATEWAY';

export const VIP_SUBSCRIPTION_STATUSES = ['ACTIVE', 'CANCELLED', 'EXPIRED'] as const;
export type VipSubscriptionStatus = (typeof VIP_SUBSCRIPTION_STATUSES)[number];

export const VIP_PAYMENT_KINDS = ['NEW', 'UPGRADE', 'RENEWAL'] as const;
export type VipPaymentKind = (typeof VIP_PAYMENT_KINDS)[number];

export function findVipPlan(planId: unknown): VipPlan | null {
  if (typeof planId !== 'string') return null;
  const id = planId.trim().toLowerCase();
  return VIP_PLANS.find((plan) => plan.id === id) ?? null;
}

export function basicVipPlan(): VipPlan {
  return VIP_PLANS[0];
}

export function vipBenefitDefinition(key: VipBenefitKey): VipBenefitDefinition {
  return VIP_BENEFITS.find((benefit) => benefit.key === key) ?? VIP_BENEFITS[0];
}

export function publicVipPlan(plan: VipPlan) {
  return {
    id: plan.id,
    name: plan.name,
    priceCents: plan.priceCents,
    priceLabel: plan.priceCents === 0 ? '$0' : formatUsdPrice(plan.priceCents),
    priceCaption: plan.priceCaption,
    currency: plan.currency,
    interval: plan.interval,
    intervalLabel: plan.intervalLabel,
    productId: plan.productId,
    tagline: plan.tagline,
    description: plan.description,
    popular: plan.popular,
    rank: plan.rank,
    isFree: plan.priceCents === 0,
    benefitKeys: [...plan.benefitKeys],
    benefits: plan.benefitKeys.map((key) => vipBenefitDefinition(key)),
  };
}

/** Adds calendar months in UTC, clamping to the last day of the target month. */
export function addMonthsUtc(date: Date, months: number): Date {
  const day = date.getUTCDate();
  const target = new Date(date.getTime());
  target.setUTCDate(1);
  target.setUTCMonth(target.getUTCMonth() + months);
  const lastDay = new Date(
    Date.UTC(target.getUTCFullYear(), target.getUTCMonth() + 1, 0),
  ).getUTCDate();
  target.setUTCDate(Math.min(day, lastDay));
  return target;
}

export function createVipReference(now: Date = new Date(), randomHex = ''): string {
  const time = now.getTime().toString(36).toUpperCase();
  const suffix = (randomHex || Math.random().toString(16).slice(2, 10)).toUpperCase().padEnd(6, '0').slice(0, 8);
  return `VIP-${time}-${suffix}`;
}

// ---------------------------------------------------------------------------
// Compatibility view for modules that predate the Stripe-backed VIP schema
// (discovery boosts, rankings and badges). Plan ids keep the uppercase tier
// names expected by ranking XP tables while the public VIP API keeps lowercase
// plan ids.
// ---------------------------------------------------------------------------

export type VipPlanIdValue = 'BASIC' | 'SILVER' | 'GOLD' | 'PREMIUM';

export type VipPlanLookup = {
  id: VipPlanIdValue;
  name: string;
  tier: number;
  rank: number;
  badgeLabel: string;
  visibilityBoostMultiplier: number;
  benefitKeys: VipBenefitKey[];
};

export const VIP_PLANS_BY_ID: ReadonlyMap<VipPlanIdValue, VipPlanLookup> = new Map(
  VIP_PLANS.map((plan) => {
    const id = plan.id.toUpperCase() as VipPlanIdValue;
    const lookup: VipPlanLookup = {
      id,
      name: plan.name,
      tier: plan.rank,
      rank: plan.rank,
      badgeLabel: `${plan.name} VIP`,
      visibilityBoostMultiplier: plan.rank === 0 ? 1 : 1 + plan.rank * 0.15,
      benefitKeys: [...plan.benefitKeys],
    };
    return [id, lookup] as const;
  }),
);

/** True only for an ACTIVE subscription whose paid period has not ended. */
export function isSubscriptionActive(
  subscription:
    | {
        status?: string | null;
        expiresAt?: Date | string | null;
        currentPeriodEnd?: Date | string | null;
      }
    | null
    | undefined,
  now: Date = new Date(),
): boolean {
  if (!subscription) return false;
  if (String(subscription.status ?? '').toUpperCase() !== 'ACTIVE') return false;
  const end = subscription.expiresAt ?? subscription.currentPeriodEnd ?? null;
  if (!end) return false;
  const endTime = end instanceof Date ? end.getTime() : new Date(end).getTime();
  return Number.isFinite(endTime) && endTime > now.getTime();
}

const PROFILE_THEMES_BY_TIER: Record<number, string[]> = {
  0: ['default'],
  1: ['default', 'sky'],
  2: ['default', 'sky', 'gold'],
  3: ['default', 'sky', 'gold', 'premium'],
};

const PROFILE_FRAMES_BY_TIER: Record<number, string[]> = {
  0: ['none'],
  1: ['none', 'silver'],
  2: ['none', 'silver', 'gold'],
  3: ['none', 'silver', 'gold', 'premium'],
};

/**
 * Entitlements snapshot consumed by the profile and ranking modules. The
 * public VIP API remains the source of truth for prices and purchases.
 */
export function computeEntitlements(
  activePlanId: VipPlanIdValue | null | undefined,
  profileCustomisation?: { profileTheme?: string | null; profileFrame?: string | null } | null,
) {
  const plan = activePlanId ? VIP_PLANS_BY_ID.get(activePlanId) ?? null : null;
  const tier = plan?.tier ?? 0;
  const isVip = plan !== null && tier > 0;
  const benefitKeys = plan ? plan.benefitKeys : [];
  const allowedThemes = PROFILE_THEMES_BY_TIER[tier] ?? ['default'];
  const allowedFrames = PROFILE_FRAMES_BY_TIER[tier] ?? ['none'];
  const requestedTheme = profileCustomisation?.profileTheme ?? 'default';
  const requestedFrame = profileCustomisation?.profileFrame ?? 'none';
  return {
    isVip,
    planId: plan?.id ?? null,
    planName: plan?.name ?? 'Basic',
    tier,
    badgeLabel: isVip ? plan?.badgeLabel ?? null : null,
    visibilityBoostMultiplier: plan?.visibilityBoostMultiplier ?? 1,
    hasAdvancedFilters: benefitKeys.includes('advanced_discovery_filters'),
    hasProfileCustomisation: benefitKeys.includes('profile_customisation'),
    hasExclusiveGifts: benefitKeys.includes('exclusive_gifts'),
    dailyMatchLimit: isVip ? (tier >= 3 ? null : 10 + tier * 10) : 5,
    extraDailyMatches: isVip ? tier * 10 : 0,
    unlimitedDailyMatches: isVip && tier >= 3,
    unlockedBenefits: [...benefitKeys],
    allowedThemes,
    allowedFrames,
    profileTheme: allowedThemes.includes(requestedTheme) ? requestedTheme : 'default',
    profileFrame: allowedFrames.includes(requestedFrame) ? requestedFrame : 'none',
  };
}
