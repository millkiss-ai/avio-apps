import { RANK_TIERS, RankInput, RankTier } from '../discovery/rank';

/**
 * Deterministic XP, badge, period and leaderboard definitions for Module 12
 * (Rankings & Leaderboards, Pages 46-48). Every metric is derived from real
 * database records — never fabricated.
 */

export const LEADERBOARD_PERIODS = ['daily', 'weekly', 'monthly', 'global', 'country'] as const;
export type LeaderboardPeriod = (typeof LEADERBOARD_PERIODS)[number];

export const LEADERBOARD_CATEGORIES = ['top', 'popular', 'gifters', 'active', 'vip'] as const;
export type LeaderboardCategory = (typeof LEADERBOARD_CATEGORIES)[number];

export const PERIOD_LABELS: Record<LeaderboardPeriod, string> = {
  daily: 'Daily',
  weekly: 'Weekly',
  monthly: 'Monthly',
  global: 'Global',
  country: 'Country',
};

export const CATEGORY_LABELS: Record<LeaderboardCategory, string> = {
  top: 'Top users',
  popular: 'Popular users',
  gifters: 'Top gift receivers',
  active: 'Most active users',
  vip: 'VIP members',
};

export const VIP_XP_BONUS: Record<string, number> = {
  BASIC: 250,
  SILVER: 400,
  GOLD: 600,
  PREMIUM: 900,
};

export const XP_WEIGHTS = {
  profileRankMultiplier: 10,
  post: 25,
  comment: 10,
  follower: 15,
  message: 2,
  messageCap: 250, // 500 XP max
  giftSent: 10,
  giftReceived: 20,
  giftCoinDivisor: 10,
  liveRoom: 40,
  call: 15,
} as const;

export const XP_PER_LEVEL = 250;

export type UserActivityCounts = {
  profileRank: number;
  posts: number;
  comments: number;
  followers: number;
  messages: number;
  giftsSent: number;
  giftsReceived: number;
  giftCoinsReceived: number;
  liveRooms: number;
  calls: number;
  profileViews: number;
  vipPlanId: string | null;
};

export type XpBreakdownItem = {
  key: string;
  label: string;
  count: number;
  xp: number;
};

export function computeXp(counts: UserActivityCounts): {
  xp: number;
  level: number;
  xpInLevel: number;
  xpForNextLevel: number;
  breakdown: XpBreakdownItem[];
} {
  const profileXp = Math.max(0, Math.round(counts.profileRank)) * XP_WEIGHTS.profileRankMultiplier;
  const postsXp = counts.posts * XP_WEIGHTS.post;
  const commentsXp = counts.comments * XP_WEIGHTS.comment;
  const followersXp = counts.followers * XP_WEIGHTS.follower;
  const cappedMessages = Math.min(counts.messages, XP_WEIGHTS.messageCap);
  const messagesXp = cappedMessages * XP_WEIGHTS.message;
  const giftsSentXp = counts.giftsSent * XP_WEIGHTS.giftSent;
  const giftsReceivedXp =
    counts.giftsReceived * XP_WEIGHTS.giftReceived +
    Math.floor(counts.giftCoinsReceived / XP_WEIGHTS.giftCoinDivisor);
  const liveXp = counts.liveRooms * XP_WEIGHTS.liveRoom;
  const callsXp = counts.calls * XP_WEIGHTS.call;
  const vipXp = counts.vipPlanId ? VIP_XP_BONUS[counts.vipPlanId] ?? 0 : 0;

  const breakdown: XpBreakdownItem[] = [
    { key: 'profile', label: 'Profile completeness', count: counts.profileRank, xp: profileXp },
    { key: 'posts', label: 'Posts published', count: counts.posts, xp: postsXp },
    { key: 'comments', label: 'Comments shared', count: counts.comments, xp: commentsXp },
    { key: 'followers', label: 'Followers earned', count: counts.followers, xp: followersXp },
    { key: 'messages', label: 'Messages sent', count: counts.messages, xp: messagesXp },
    { key: 'gifts_sent', label: 'Gifts sent', count: counts.giftsSent, xp: giftsSentXp },
    { key: 'gifts_received', label: 'Gifts received', count: counts.giftsReceived, xp: giftsReceivedXp },
    { key: 'live', label: 'LIVE rooms hosted', count: counts.liveRooms, xp: liveXp },
    { key: 'calls', label: 'Calls completed', count: counts.calls, xp: callsXp },
    { key: 'vip', label: 'VIP membership bonus', count: counts.vipPlanId ? 1 : 0, xp: vipXp },
  ];

  const xp = breakdown.reduce((sum, item) => sum + item.xp, 0);
  const level = Math.floor(xp / XP_PER_LEVEL) + 1;
  const xpInLevel = xp % XP_PER_LEVEL;

  return {
    xp,
    level,
    xpInLevel,
    xpForNextLevel: XP_PER_LEVEL,
    breakdown,
  };
}

export function computeActivityScore(counts: UserActivityCounts): number {
  return (
    counts.posts * 5 +
    counts.comments * 3 +
    Math.min(counts.messages, 200) +
    counts.liveRooms * 10 +
    counts.calls * 4
  );
}

export function computePopularityScore(counts: UserActivityCounts): number {
  return counts.followers * 10 + counts.profileViews;
}

export type AchievementBadgeResult = {
  id: string;
  title: string;
  description: string;
  icon: string;
  colorHex: string;
  unlocked: boolean;
  progress: number;
  target: number;
};

export function computeAchievementBadges(
  counts: UserActivityCounts,
  isVerified: boolean,
): AchievementBadgeResult[] {
  const defs: Array<{
    id: string;
    title: string;
    description: string;
    icon: string;
    colorHex: string;
    value: number;
    target: number;
  }> = [
    {
      id: 'verified_profile',
      title: 'Verified Member',
      description: 'Complete identity verification on your profile.',
      icon: 'verified',
      colorHex: '#3A78B8',
      value: isVerified ? 1 : 0,
      target: 1,
    },
    {
      id: 'profile_pro',
      title: 'Profile Pro',
      description: 'Reach a profile rank score of 90 or higher.',
      icon: 'badge',
      colorHex: '#6C63FF',
      value: counts.profileRank,
      target: 90,
    },
    {
      id: 'first_post',
      title: 'First Voice',
      description: 'Publish your first community post.',
      icon: 'article',
      colorHex: '#2563EB',
      value: counts.posts,
      target: 1,
    },
    {
      id: 'storyteller',
      title: 'Storyteller',
      description: 'Publish 5 or more community posts.',
      icon: 'auto_stories',
      colorHex: '#7C3AED',
      value: counts.posts,
      target: 5,
    },
    {
      id: 'rising_star',
      title: 'Rising Star',
      description: 'Reach 5 followers on Pulse.',
      icon: 'star',
      colorHex: '#D99700',
      value: counts.followers,
      target: 5,
    },
    {
      id: 'community_favorite',
      title: 'Community Favorite',
      description: 'Reach 25 followers on Pulse.',
      icon: 'favorite',
      colorHex: '#E0245E',
      value: counts.followers,
      target: 25,
    },
    {
      id: 'gift_magnet',
      title: 'Gift Magnet',
      description: 'Receive at least 100 coins in virtual gifts.',
      icon: 'redeem',
      colorHex: '#D97706',
      value: counts.giftCoinsReceived,
      target: 100,
    },
    {
      id: 'generous_soul',
      title: 'Generous Soul',
      description: 'Send 5 or more virtual gifts.',
      icon: 'card_giftcard',
      colorHex: '#0E9594',
      value: counts.giftsSent,
      target: 5,
    },
    {
      id: 'live_host',
      title: 'LIVE Host',
      description: 'Host at least 1 LIVE room.',
      icon: 'sensors',
      colorHex: '#E0245E',
      value: counts.liveRooms,
      target: 1,
    },
    {
      id: 'vip_member',
      title: 'VIP Member',
      description: 'Hold an active VIP membership subscription.',
      icon: 'workspace_premium',
      colorHex: '#B37400',
      value: counts.vipPlanId ? 1 : 0,
      target: 1,
    },
    {
      id: 'rank_gold',
      title: 'Gold Tier',
      description: 'Achieve Gold profile rank (75+).',
      icon: 'military_tech',
      colorHex: '#C98A00',
      value: counts.profileRank,
      target: 75,
    },
    {
      id: 'rank_diamond',
      title: 'Diamond Tier',
      description: 'Achieve Diamond profile rank (95+).',
      icon: 'diamond',
      colorHex: '#6C3CE9',
      value: counts.profileRank,
      target: 95,
    },
  ];

  return defs.map((def) => ({
    id: def.id,
    title: def.title,
    description: def.description,
    icon: def.icon,
    colorHex: def.colorHex,
    unlocked: def.value >= def.target,
    progress: Math.min(def.value, def.target),
    target: def.target,
  }));
}

export type NextRankRequirements = {
  currentTier: RankTier;
  currentRank: number;
  nextTier: RankTier | null;
  nextTierMin: number | null;
  pointsNeeded: number;
  progressPercent: number;
  isMaxTier: boolean;
  steps: Array<{
    key: string;
    label: string;
    points: number;
    completed: boolean;
  }>;
};

export function computeNextRankRequirements(
  profile: RankInput,
  currentRank: number,
  currentTier: RankTier,
): NextRankRequirements {
  const nextEntry = RANK_TIERS.find((entry) => entry.min > currentRank) ?? null;
  const currentEntry =
    [...RANK_TIERS].reverse().find((entry) => entry.min <= currentRank) ?? RANK_TIERS[0];

  const pointsNeeded = nextEntry ? Math.max(0, nextEntry.min - currentRank) : 0;
  const progressPercent = nextEntry
    ? Math.min(
        100,
        Math.max(
          0,
          Math.round(
            ((currentRank - currentEntry.min) / Math.max(1, nextEntry.min - currentEntry.min)) *
              100,
          ),
        ),
      )
    : 100;

  const interestsCount = profile.interests?.length ?? 0;
  const bioLen = (profile.biography ?? '').trim().length;

  const steps = [
    {
      key: 'avatar',
      label: 'Add a profile photo',
      points: 15,
      completed: Boolean(profile.avatarUrl),
    },
    {
      key: 'verified',
      label: 'Verify your profile',
      points: 15,
      completed: Boolean(profile.isVerified),
    },
    {
      key: 'bio',
      label: 'Write a biography (40+ characters)',
      points: 10,
      completed: bioLen >= 40,
    },
    {
      key: 'interests',
      label: `Add 5 interests (${Math.min(interestsCount, 5)}/5)`,
      points: 25,
      completed: interestsCount >= 5,
    },
    {
      key: 'age',
      label: 'Add your age',
      points: 5,
      completed: profile.age != null,
    },
    {
      key: 'location',
      label: 'Add your city/location',
      points: 5,
      completed: Boolean(profile.location),
    },
    {
      key: 'intent',
      label: 'Set your relationship intention',
      points: 5,
      completed: Boolean(profile.relationshipIntent),
    },
  ];

  return {
    currentTier,
    currentRank,
    nextTier: nextEntry?.name ?? null,
    nextTierMin: nextEntry?.min ?? null,
    pointsNeeded,
    progressPercent,
    isMaxTier: nextEntry === null,
    steps,
  };
}

export function periodWindowStart(period: LeaderboardPeriod, now: Date = new Date()): Date | null {
  if (period === 'daily') {
    return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  }
  if (period === 'weekly') {
    const start = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
    const day = start.getUTCDay() || 7; // Mon=1 .. Sun=7
    start.setUTCDate(start.getUTCDate() - (day - 1));
    return start;
  }
  if (period === 'monthly') {
    return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1));
  }
  return null;
}

export function utcSnapshotKey(now: Date = new Date()): string {
  return `daily:${now.toISOString().slice(0, 10)}`;
}

export function normalizePeriod(raw: unknown): LeaderboardPeriod {
  const value = typeof raw === 'string' ? raw.trim().toLowerCase() : '';
  if ((LEADERBOARD_PERIODS as readonly string[]).includes(value)) {
    return value as LeaderboardPeriod;
  }
  return 'global';
}

export function normalizeCategory(raw: unknown): LeaderboardCategory {
  const value = typeof raw === 'string' ? raw.trim().toLowerCase() : '';
  if ((LEADERBOARD_CATEGORIES as readonly string[]).includes(value)) {
    return value as LeaderboardCategory;
  }
  return 'top';
}
