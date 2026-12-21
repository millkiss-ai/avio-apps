export interface RankInput {
  isVerified?: boolean | null;
  avatarUrl?: string | null;
  biography?: string | null;
  interests?: string[] | null;
  age?: number | null;
  location?: string | null;
  relationshipIntent?: string | null;
}

/**
 * Deterministic, explainable profile rank on a 0-100 scale.
 * Higher rank means a more complete, trustworthy and active profile.
 * Never derived from popularity or spending.
 */
export function computeRank(profile: RankInput): number {
  let score = 20;
  if (profile.isVerified) score += 15;
  if (profile.avatarUrl) score += 15;
  if ((profile.biography ?? '').trim().length >= 40) score += 10;
  score += Math.min(profile.interests?.length ?? 0, 5) * 5;
  if (profile.age != null) score += 5;
  if (profile.location) score += 5;
  if (profile.relationshipIntent) score += 5;
  return Math.max(0, Math.min(100, Math.round(score)));
}

export type RankTier = 'Newcomer' | 'Bronze' | 'Silver' | 'Gold' | 'Platinum' | 'Diamond';

export const RANK_TIERS: Array<{ name: RankTier; min: number }> = [
  { name: 'Newcomer', min: 0 },
  { name: 'Bronze', min: 40 },
  { name: 'Silver', min: 60 },
  { name: 'Gold', min: 75 },
  { name: 'Platinum', min: 85 },
  { name: 'Diamond', min: 95 },
];

export function rankTier(rank: number): RankTier {
  let tier: RankTier = 'Newcomer';
  for (const entry of RANK_TIERS) {
    if (rank >= entry.min) tier = entry.name;
  }
  return tier;
}
