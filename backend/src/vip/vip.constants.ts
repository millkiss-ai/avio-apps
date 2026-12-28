import { formatUsdPrice } from '../wallet/wallet.constants';

/**
 * Server-owned VIP membership plans, benefits and customisation definitions
 * for Module 11 (Pages 43-45). Clients only send a plan id or customisation
 * choice; pricing, billing cycle and entitlements are authoritative here.
 */

export const VIP_CURRENCY = 'USD';
export const VIP_BILLING_CYCLE_DAYS = 30;
export const FREE_DAILY_MATCH_LIMIT = 10;

export type VipPlanIdValue = 'BASIC' | 'SILVER' | 'GOLD' | 'PREMIUM';

export type VipBenefitId =
  | 'vip_badge'
  | 'visibility_boost'
  | 'advanced_filters'
  | 'profile_customisation'
  | 'exclusive_gifts'
  | 'daily_matches';

export type VipProfileThemeId = 'default' | 'midnight' | 'sunset' | 'royal' | 'aurora';
export type VipProfileFrameId = 'none' | 'silver_glow' | 'gold_crown' | 'aurora_ring';

export type VipBenefitDefinition = {
  id: VipBenefitId;
  title: string;
  description: string;
  icon: string;
  minimumPlanId: VipPlanIdValue;
};

export const VIP_BENEFITS: readonly VipBenefitDefinition[] = [
  {
    id: 'vip_badge',
    title: 'VIP badge',
    description: 'Stand out with a verified VIP membership badge on your profile and in discovery.',
    icon: 'workspace_premium',
    minimumPlanId: 'BASIC',
  },
  {
    id: 'visibility_boost',
    title: 'Profile visibility boost',
    description: 'Appear higher in Recommended discovery feeds so more people see your profile first.',
    icon: 'trending_up',
    minimumPlanId: 'BASIC',
  },
  {
    id: 'advanced_filters',
    title: 'Advanced discovery filters',
    description: 'Unlock extra discovery preferences including minimum rank, intent and online-only matching.',
    icon: 'tune',
    minimumPlanId: 'SILVER',
  },
  {
    id: 'profile_customisation',
    title: 'Additional profile customisation',
    description: 'Personalise your profile with exclusive themes and avatar frames matched to your VIP tier.',
    icon: 'palette',
    minimumPlanId: 'SILVER',
  },
  {
    id: 'exclusive_gifts',
    title: 'Exclusive gifts',
    description: 'Unlock access to VIP-tier luxury and full-screen animated gift collections.',
    icon: 'card_giftcard',
    minimumPlanId: 'GOLD',
  },
  {
    id: 'daily_matches',
    title: 'Additional daily matching opportunities',
    description: 'Get more daily Quick Match rounds every day — up to unlimited matching on Premium.',
    icon: 'bolt',
    minimumPlanId: 'BASIC',
  },
] as const;

export type VipPlanDefinition = {
  id: VipPlanIdValue;
  name: string;
  tier: number;
  priceCents: number;
  currency: string;
  billingCycleDays: number;
  productId: string;
  badgeLabel: string;
  tagline: string;
  popular: boolean;
  /** Multiplier applied to Recommended discovery visibility. */
  visibilityBoostMultiplier: number;
  /** Extra daily Quick Match opportunities above the free limit. null = unlimited. */
  extraDailyMatches: number | null;
  /** Total daily Quick Match limit. null = unlimited. */
  dailyMatchLimit: number | null;
  benefits: VipBenefitId[];
  highlights: string[];
  allowedThemes: VipProfileThemeId[];
  allowedFrames: VipProfileFrameId[];
};

export const VIP_PLANS: readonly VipPlanDefinition[] = [
  {
    id: 'BASIC',
    name: 'Basic',
    tier: 1,
    priceCents: 499,
    currency: VIP_CURRENCY,
    billingCycleDays: VIP_BILLING_CYCLE_DAYS,
    productId: 'pulse_vip_basic',
    badgeLabel: 'Basic VIP',
    tagline: 'A gentle boost to get noticed and match more each day.',
    popular: false,
    visibilityBoostMultiplier: 1.2,
    extraDailyMatches: 5,
    dailyMatchLimit: FREE_DAILY_MATCH_LIMIT + 5,
    benefits: ['vip_badge', 'visibility_boost', 'daily_matches'],
    highlights: [
      'Basic VIP badge on your profile',
      '1.2× profile visibility boost',
      '+5 daily matching opportunities (15/day)',
    ],
    allowedThemes: ['default'],
    allowedFrames: ['none'],
  },
  {
    id: 'SILVER',
    name: 'Silver',
    tier: 2,
    priceCents: 999,
    currency: VIP_CURRENCY,
    billingCycleDays: VIP_BILLING_CYCLE_DAYS,
    productId: 'pulse_vip_silver',
    badgeLabel: 'Silver VIP',
    tagline: 'Advanced filters and custom styling for active members.',
    popular: false,
    visibilityBoostMultiplier: 1.5,
    extraDailyMatches: 15,
    dailyMatchLimit: FREE_DAILY_MATCH_LIMIT + 15,
    benefits: [
      'vip_badge',
      'visibility_boost',
      'advanced_filters',
      'profile_customisation',
      'daily_matches',
    ],
    highlights: [
      'Silver VIP badge on your profile',
      '1.5× profile visibility boost',
      'Advanced discovery filters',
      'Midnight & Sunset profile themes + Silver Glow frame',
      '+15 daily matching opportunities (25/day)',
    ],
    allowedThemes: ['default', 'midnight', 'sunset'],
    allowedFrames: ['none', 'silver_glow'],
  },
  {
    id: 'GOLD',
    name: 'Gold',
    tier: 3,
    priceCents: 1999,
    currency: VIP_CURRENCY,
    billingCycleDays: VIP_BILLING_CYCLE_DAYS,
    productId: 'pulse_vip_gold',
    badgeLabel: 'Gold VIP',
    tagline: 'Our most popular tier with exclusive gifts and full customisation.',
    popular: true,
    visibilityBoostMultiplier: 2.0,
    extraDailyMatches: 30,
    dailyMatchLimit: FREE_DAILY_MATCH_LIMIT + 30,
    benefits: [
      'vip_badge',
      'visibility_boost',
      'advanced_filters',
      'profile_customisation',
      'exclusive_gifts',
      'daily_matches',
    ],
    highlights: [
      'Gold VIP badge on your profile',
      '2× profile visibility boost',
      'Advanced discovery filters',
      'All profile themes + Gold Crown frame',
      'Access to exclusive VIP gifts',
      '+30 daily matching opportunities (40/day)',
    ],
    allowedThemes: ['default', 'midnight', 'sunset', 'royal', 'aurora'],
    allowedFrames: ['none', 'silver_glow', 'gold_crown'],
  },
  {
    id: 'PREMIUM',
    name: 'Premium',
    tier: 4,
    priceCents: 3499,
    currency: VIP_CURRENCY,
    billingCycleDays: VIP_BILLING_CYCLE_DAYS,
    productId: 'pulse_vip_premium',
    badgeLabel: 'Premium VIP',
    tagline: 'Top-priority visibility, unlimited daily matches and every perk.',
    popular: false,
    visibilityBoostMultiplier: 3.0,
    extraDailyMatches: null,
    dailyMatchLimit: null,
    benefits: [
      'vip_badge',
      'visibility_boost',
      'advanced_filters',
      'profile_customisation',
      'exclusive_gifts',
      'daily_matches',
    ],
    highlights: [
      'Premium VIP badge on your profile',
      '3× top-priority visibility boost',
      'Advanced discovery filters',
      'All profile themes + Aurora Ring frame',
      'Full access to exclusive VIP gifts',
      'Unlimited daily matching opportunities',
    ],
    allowedThemes: ['default', 'midnight', 'sunset', 'royal', 'aurora'],
    allowedFrames: ['none', 'silver_glow', 'gold_crown', 'aurora_ring'],
  },
] as const;

export const VIP_PLANS_BY_ID = new Map<VipPlanIdValue, VipPlanDefinition>(
  VIP_PLANS.map((plan) => [plan.id, plan]),
);

export const VIP_PROFILE_THEMES: readonly {
  id: VipProfileThemeId;
  label: string;
  description: string;
  minimumPlanId: VipPlanIdValue | null;
  primaryHex: string;
  accentHex: string;
}[] = [
  {
    id: 'default',
    label: 'Classic Pulse',
    description: 'Clean default Pulse styling.',
    minimumPlanId: null,
    primaryHex: '#6C63FF',
    accentHex: '#EDEAFD',
  },
  {
    id: 'midnight',
    label: 'Midnight Slate',
    description: 'Deep twilight accent palette.',
    minimumPlanId: 'SILVER',
    primaryHex: '#232946',
    accentHex: '#D8DCFF',
  },
  {
    id: 'sunset',
    label: 'Sunset Rose',
    description: 'Warm coral and dusk tones.',
    minimumPlanId: 'SILVER',
    primaryHex: '#D95D6F',
    accentHex: '#FFE4E8',
  },
  {
    id: 'royal',
    label: 'Royal Gold',
    description: 'Rich gold and plum highlights.',
    minimumPlanId: 'GOLD',
    primaryHex: '#B8860B',
    accentHex: '#FFF3CC',
  },
  {
    id: 'aurora',
    label: 'Aurora Teal',
    description: 'Shimmering violet-to-teal profile glow.',
    minimumPlanId: 'GOLD',
    primaryHex: '#0E9594',
    accentHex: '#D9F5F4',
  },
] as const;

export const VIP_PROFILE_FRAMES: readonly {
  id: VipProfileFrameId;
  label: string;
  description: string;
  minimumPlanId: VipPlanIdValue | null;
  colorHex: string;
}[] = [
  {
    id: 'none',
    label: 'None',
    description: 'Standard profile border.',
    minimumPlanId: null,
    colorHex: '#E6E8EF',
  },
  {
    id: 'silver_glow',
    label: 'Silver Glow',
    description: 'Metallic silver halo around your avatar.',
    minimumPlanId: 'SILVER',
    colorHex: '#8E9AAF',
  },
  {
    id: 'gold_crown',
    label: 'Gold Crown',
    description: 'Polished gold ring for Gold & Premium VIPs.',
    minimumPlanId: 'GOLD',
    colorHex: '#D99700',
  },
  {
    id: 'aurora_ring',
    label: 'Aurora Ring',
    description: 'Signature iridescent ring exclusive to Premium VIP.',
    minimumPlanId: 'PREMIUM',
    colorHex: '#6C63FF',
  },
] as const;

export const VIP_EXCLUSIVE_GIFT_HIGHLIGHTS: readonly {
  code: string;
  name: string;
  emoji: string;
  minimumPlanId: VipPlanIdValue;
  note: string;
}[] = [
  {
    code: 'little_crown',
    name: 'Little Crown',
    emoji: '👑',
    minimumPlanId: 'GOLD',
    note: 'VIP-badged luxury crown spotlight.',
  },
  {
    code: 'sports_car',
    name: 'Sports Car',
    emoji: '🏎️',
    minimumPlanId: 'GOLD',
    note: 'VIP full-screen entrance animation.',
  },
  {
    code: 'yacht',
    name: 'Yacht',
    emoji: '🛥️',
    minimumPlanId: 'PREMIUM',
    note: 'Premium-tier luxury stream spectacle.',
  },
  {
    code: 'pegasus',
    name: 'Pegasus',
    emoji: '🦄',
    minimumPlanId: 'PREMIUM',
    note: 'Flagship mythical animation reserved for top VIPs.',
  },
] as const;

export const VIP_STORE_NOTE =
  'VIP plans are priced in USD per 30-day billing period. Web checkout uses Stripe Checkout; Google Play and the App Store charge in your local store currency. Membership activates only after verified payment.';

export function findVipPlan(planId: unknown): VipPlanDefinition | null {
  if (typeof planId !== 'string') return null;
  const normalized = planId.trim().toUpperCase() as VipPlanIdValue;
  return VIP_PLANS_BY_ID.get(normalized) ?? null;
}

export function planTier(planId: VipPlanIdValue | null | undefined): number {
  if (!planId) return 0;
  return VIP_PLANS_BY_ID.get(planId)?.tier ?? 0;
}

export function canUpgradeTo(
  currentPlanId: VipPlanIdValue | null | undefined,
  targetPlanId: VipPlanIdValue,
): boolean {
  return planTier(targetPlanId) > planTier(currentPlanId);
}

export function publicVipPlan(plan: VipPlanDefinition) {
  return {
    id: plan.id,
    name: plan.name,
    tier: plan.tier,
    priceCents: plan.priceCents,
    priceLabel: formatUsdPrice(plan.priceCents),
    periodLabel: `${formatUsdPrice(plan.priceCents)} / 30 days`,
    currency: plan.currency,
    billingCycleDays: plan.billingCycleDays,
    productId: plan.productId,
    badgeLabel: plan.badgeLabel,
    tagline: plan.tagline,
    popular: plan.popular,
    visibilityBoostMultiplier: plan.visibilityBoostMultiplier,
    extraDailyMatches: plan.extraDailyMatches,
    dailyMatchLimit: plan.dailyMatchLimit,
    benefits: [...plan.benefits],
    highlights: [...plan.highlights],
    allowedThemes: [...plan.allowedThemes],
    allowedFrames: [...plan.allowedFrames],
  };
}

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
  if (!subscription || subscription.status !== 'ACTIVE') return false;
  const endRaw = subscription.expiresAt ?? subscription.currentPeriodEnd;
  if (!endRaw) return true;
  const end = endRaw instanceof Date ? endRaw : new Date(endRaw);
  if (Number.isNaN(end.getTime())) return false;
  return end.getTime() > now.getTime();
}

export function computeEntitlements(
  activePlanId: VipPlanIdValue | null,
  profileCustomisation?: { profileTheme?: string | null; profileFrame?: string | null } | null,
) {
  const plan = activePlanId ? VIP_PLANS_BY_ID.get(activePlanId) ?? null : null;
  const unlocked = new Set<VipBenefitId>(plan ? plan.benefits : []);
  const allowedThemes: VipProfileThemeId[] = plan ? [...plan.allowedThemes] : ['default'];
  const allowedFrames: VipProfileFrameId[] = plan ? [...plan.allowedFrames] : ['none'];
  const requestedTheme = (profileCustomisation?.profileTheme ?? 'default') as VipProfileThemeId;
  const requestedFrame = (profileCustomisation?.profileFrame ?? 'none') as VipProfileFrameId;

  return {
    isVip: plan !== null,
    planId: plan?.id ?? null,
    planName: plan?.name ?? 'Free',
    tier: plan?.tier ?? 0,
    badgeLabel: plan?.badgeLabel ?? null,
    visibilityBoostMultiplier: plan?.visibilityBoostMultiplier ?? 1,
    hasAdvancedFilters: unlocked.has('advanced_filters'),
    hasProfileCustomisation: unlocked.has('profile_customisation'),
    hasExclusiveGifts: unlocked.has('exclusive_gifts'),
    dailyMatchLimit: plan ? plan.dailyMatchLimit : FREE_DAILY_MATCH_LIMIT,
    extraDailyMatches: plan ? plan.extraDailyMatches : 0,
    unlimitedDailyMatches: plan !== null && plan.dailyMatchLimit === null,
    unlockedBenefits: [...unlocked],
    allowedThemes,
    allowedFrames,
    profileTheme: allowedThemes.includes(requestedTheme) ? requestedTheme : 'default',
    profileFrame: allowedFrames.includes(requestedFrame) ? requestedFrame : 'none',
  };
}
