import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { computeRank, rankTier } from '../discovery/rank';
import { COUNTRIES } from '../profile/profile.constants';
import { countryName } from '../profile/profile.utils';
import { VIP_PLANS_BY_ID, VipPlanIdValue, isSubscriptionActive } from '../vip/vip.constants';
import {
  CATEGORY_LABELS,
  LEADERBOARD_CATEGORIES,
  LEADERBOARD_PERIODS,
  LeaderboardCategory,
  LeaderboardPeriod,
  PERIOD_LABELS,
  UserActivityCounts,
  computeAchievementBadges,
  computeActivityScore,
  computeNextRankRequirements,
  computePopularityScore,
  computeXp,
  normalizeCategory,
  normalizePeriod,
  periodWindowStart,
  utcSnapshotKey,
} from './rankings.constants';

type RankedRecord = {
  id: string;
  username: string;
  displayName: string;
  avatarUrl: string | null;
  country: string | null;
  countryName: string | null;
  city: string | null;
  isVerified: boolean;
  isOnline: boolean;
  vipPlanId: VipPlanIdValue | null;
  vipBadge: string | null;
  profileRank: number;
  tier: string;
  xp: number;
  level: number;
  xpInLevel: number;
  xpForNextLevel: number;
  xpBreakdown: ReturnType<typeof computeXp>['breakdown'];
  popularityScore: number;
  activityScore: number;
  counts: UserActivityCounts;
  profileInput: {
    isVerified: boolean;
    avatarUrl: string | null;
    biography: string;
    interests: string[];
    age: number | null;
    location: string | null;
    relationshipIntent: string | null;
  };
};

const ONLINE_WINDOW_MS = 5 * 60 * 1000;

function parseTake(value: unknown, fallback = 30): number {
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(1, Math.min(Math.floor(n), 100));
}

function parseSkip(value: unknown): number {
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) return 0;
  return Math.max(0, Math.floor(n));
}

function inc(map: Map<string, number>, key: string | null | undefined, by = 1) {
  if (!key) return;
  map.set(key, (map.get(key) ?? 0) + by);
}

function compareByCategory(category: LeaderboardCategory) {
  return (a: RankedRecord, b: RankedRecord) => {
    switch (category) {
      case 'popular':
        return (
          b.popularityScore - a.popularityScore ||
          b.counts.followers - a.counts.followers ||
          b.xp - a.xp ||
          a.username.localeCompare(b.username)
        );
      case 'gifters':
        return (
          b.counts.giftCoinsReceived - a.counts.giftCoinsReceived ||
          b.counts.giftsReceived - a.counts.giftsReceived ||
          b.xp - a.xp ||
          a.username.localeCompare(b.username)
        );
      case 'active':
        return (
          b.activityScore - a.activityScore ||
          b.xp - a.xp ||
          b.profileRank - a.profileRank ||
          a.username.localeCompare(b.username)
        );
      case 'vip': {
        const tierOf = (id: VipPlanIdValue | null) =>
          id ? VIP_PLANS_BY_ID.get(id)?.tier ?? 0 : 0;
        return (
          tierOf(b.vipPlanId) - tierOf(a.vipPlanId) ||
          b.xp - a.xp ||
          b.profileRank - a.profileRank ||
          a.username.localeCompare(b.username)
        );
      }
      case 'top':
      default:
        return (
          b.xp - a.xp ||
          b.profileRank - a.profileRank ||
          b.counts.followers - a.counts.followers ||
          a.username.localeCompare(b.username)
        );
    }
  };
}

function metricForCategory(record: RankedRecord, category: LeaderboardCategory) {
  switch (category) {
    case 'popular':
      return { value: record.counts.followers, label: 'followers' };
    case 'gifters':
      return { value: record.counts.giftCoinsReceived, label: 'coins received' };
    case 'active':
      return { value: record.activityScore, label: 'activity pts' };
    case 'vip':
      return { value: record.xp, label: record.vipBadge ?? 'VIP' };
    case 'top':
    default:
      return { value: record.xp, label: 'XP' };
  }
}

function shapeEntry(
  record: RankedRecord,
  position: number,
  category: LeaderboardCategory,
  viewerId: string,
) {
  const metric = metricForCategory(record, category);
  return {
    position,
    userId: record.id,
    username: record.username,
    displayName: record.displayName,
    avatarUrl: record.avatarUrl,
    country: record.country,
    countryName: record.countryName,
    city: record.city,
    isVerified: record.isVerified,
    isOnline: record.isOnline,
    isMe: record.id === viewerId,
    vipPlanId: record.vipPlanId,
    vipBadge: record.vipBadge,
    profileRank: record.profileRank,
    tier: record.tier,
    xp: record.xp,
    level: record.level,
    followers: record.counts.followers,
    giftCoinsReceived: record.counts.giftCoinsReceived,
    activityScore: record.activityScore,
    metricValue: metric.value,
    metricLabel: metric.label,
  };
}

@Injectable()
export class RankingsService {
  constructor(private readonly prisma: PrismaService) {}

  // ---------------------------------------------------------------------------
  // Aggregation from real database tables
  // ---------------------------------------------------------------------------

  private async loadRankedRecords(
    opts: { since?: Date | null; country?: string | null; now?: Date } = {},
  ): Promise<RankedRecord[]> {
    const now = opts.now ?? new Date();
    const since = opts.since ?? null;
    const countryFilter = opts.country?.trim().toUpperCase() || null;

    const userWhere: any = { status: 'ACTIVE' };
    if (countryFilter) {
      userWhere.country = { equals: countryFilter, mode: 'insensitive' };
    }

    const dateFilter = since ? { createdAt: { gte: since } } : undefined;

    const [
      users,
      follows,
      posts,
      comments,
      messages,
      gifts,
      profileViews,
      liveRooms,
      calls,
    ] = await Promise.all([
      this.prisma.user.findMany({
        where: userWhere,
        select: {
          id: true,
          username: true,
          fullName: true,
          country: true,
          lastActiveAt: true,
          profile: true,
          vipSubscriptions: {
            where: { status: 'ACTIVE' },
            orderBy: { createdAt: 'desc' },
            take: 1,
            select: { status: true, planId: true, expiresAt: true, currentPeriodEnd: true },
          },
        },
        take: 1000,
      }),
      this.prisma.follow.findMany({
        where: dateFilter,
        select: { followingId: true },
      }),
      this.prisma.post.findMany({
        where: dateFilter,
        select: { authorId: true },
      }),
      this.prisma.comment.findMany({
        where: since ? { createdAt: { gte: since }, deletedAt: null } : { deletedAt: null },
        select: { authorId: true },
      }),
      this.prisma.message.findMany({
        where: since ? { createdAt: { gte: since }, deletedAt: null } : { deletedAt: null },
        select: { senderId: true },
      }),
      this.prisma.giftSend.findMany({
        where: dateFilter,
        select: { senderId: true, recipientId: true, priceCoins: true },
      }),
      this.prisma.profileView.findMany({
        where: since ? { viewedAt: { gte: since } } : undefined,
        select: { viewedUserId: true },
      }),
      this.prisma.liveRoom.findMany({
        where: since ? { startedAt: { gte: since } } : undefined,
        select: { hostId: true },
      }),
      this.prisma.call.findMany({
        where: since
          ? { createdAt: { gte: since }, status: 'ENDED' }
          : { status: 'ENDED' },
        select: { callerId: true, calleeId: true },
      }),
    ]);

    const followersMap = new Map<string, number>();
    const postsMap = new Map<string, number>();
    const commentsMap = new Map<string, number>();
    const messagesMap = new Map<string, number>();
    const giftsSentMap = new Map<string, number>();
    const giftsReceivedMap = new Map<string, number>();
    const giftCoinsMap = new Map<string, number>();
    const viewsMap = new Map<string, number>();
    const liveMap = new Map<string, number>();
    const callsMap = new Map<string, number>();

    for (const f of follows) inc(followersMap, f.followingId);
    for (const p of posts) inc(postsMap, p.authorId);
    for (const c of comments) inc(commentsMap, c.authorId);
    for (const m of messages) inc(messagesMap, m.senderId);
    for (const g of gifts) {
      inc(giftsSentMap, g.senderId);
      inc(giftsReceivedMap, g.recipientId);
      inc(giftCoinsMap, g.recipientId, g.priceCoins ?? 0);
    }
    for (const v of profileViews) inc(viewsMap, v.viewedUserId);
    for (const r of liveRooms) inc(liveMap, r.hostId);
    for (const call of calls) {
      inc(callsMap, call.callerId);
      inc(callsMap, call.calleeId);
    }

    return users.map((user: any) => {
      const profile = user.profile ?? {};
      const profileInput = {
        isVerified: profile.isVerified === true,
        avatarUrl: profile.avatarUrl ?? null,
        biography: profile.biography ?? '',
        interests: Array.isArray(profile.interests) ? profile.interests : [],
        age: profile.age ?? null,
        location: profile.location ?? null,
        relationshipIntent: profile.relationshipIntent ?? null,
      };
      const profileRank = profile.rank > 0 ? profile.rank : computeRank(profileInput);
      const tier = rankTier(profileRank);
      const activeVip = Array.isArray(user.vipSubscriptions) ? user.vipSubscriptions[0] : null;
      const vipPlan =
        activeVip && isSubscriptionActive(activeVip, now)
          ? VIP_PLANS_BY_ID.get(activeVip.planId as VipPlanIdValue) ?? null
          : null;

      const counts: UserActivityCounts = {
        profileRank: since ? 0 : profileRank,
        posts: postsMap.get(user.id) ?? 0,
        comments: commentsMap.get(user.id) ?? 0,
        followers: followersMap.get(user.id) ?? 0,
        messages: messagesMap.get(user.id) ?? 0,
        giftsSent: giftsSentMap.get(user.id) ?? 0,
        giftsReceived: giftsReceivedMap.get(user.id) ?? 0,
        giftCoinsReceived: giftCoinsMap.get(user.id) ?? 0,
        liveRooms: liveMap.get(user.id) ?? 0,
        calls: callsMap.get(user.id) ?? 0,
        profileViews: viewsMap.get(user.id) ?? 0,
        vipPlanId: since ? null : vipPlan?.id ?? null,
      };

      const xpResult = computeXp(counts);
      const lastActive = user.lastActiveAt instanceof Date ? user.lastActiveAt : null;
      const isOnline =
        lastActive !== null && now.getTime() - lastActive.getTime() <= ONLINE_WINDOW_MS;

      return {
        id: user.id,
        username: user.username,
        displayName: profile.displayName || user.fullName || user.username,
        avatarUrl: profile.avatarUrl ?? null,
        country: user.country ?? null,
        countryName: countryName(user.country),
        city: profile.location ?? null,
        isVerified: profile.isVerified === true,
        isOnline,
        vipPlanId: vipPlan?.id ?? null,
        vipBadge: vipPlan?.badgeLabel ?? null,
        profileRank,
        tier,
        xp: xpResult.xp,
        level: xpResult.level,
        xpInLevel: xpResult.xpInLevel,
        xpForNextLevel: xpResult.xpForNextLevel,
        xpBreakdown: xpResult.breakdown,
        popularityScore: computePopularityScore(counts),
        activityScore: computeActivityScore(counts),
        counts,
        profileInput,
      };
    });
  }

  // ---------------------------------------------------------------------------
  // Page 46 — Ranking Dashboard
  // ---------------------------------------------------------------------------

  async getDashboard(viewerId: string, limit = 5) {
    const now = new Date();
    const take = Math.max(1, Math.min(limit, 20));
    const records = await this.loadRankedRecords({ now });

    const topSorted = [...records].sort(compareByCategory('top'));
    const popularSorted = [...records].sort(compareByCategory('popular'));
    const giftersSorted = [...records]
      .filter((r) => r.counts.giftCoinsReceived > 0 || r.counts.giftsReceived > 0)
      .sort(compareByCategory('gifters'));
    const activeSorted = [...records].sort(compareByCategory('active'));
    const vipSorted = [...records]
      .filter((r) => r.vipPlanId !== null)
      .sort(compareByCategory('vip'));

    const myIndex = topSorted.findIndex((r) => r.id === viewerId);
    const me = myIndex >= 0 ? topSorted[myIndex] : null;
    const myBadges = me ? computeAchievementBadges(me.counts, me.isVerified) : [];

    return {
      updatedAt: now.toISOString(),
      totalUsers: records.length,
      mySummary: me
        ? {
            position: myIndex + 1,
            totalUsers: records.length,
            tier: me.tier,
            profileRank: me.profileRank,
            xp: me.xp,
            level: me.level,
            vipBadge: me.vipBadge,
            vipPlanId: me.vipPlanId,
            badgesUnlocked: myBadges.filter((b) => b.unlocked).length,
            badgesTotal: myBadges.length,
          }
        : null,
      topUsers: topSorted.slice(0, take).map((r, i) => shapeEntry(r, i + 1, 'top', viewerId)),
      popularUsers: popularSorted
        .slice(0, take)
        .map((r, i) => shapeEntry(r, i + 1, 'popular', viewerId)),
      topGiftReceivers: (giftersSorted.length ? giftersSorted : topSorted)
        .slice(0, take)
        .map((r, i) => shapeEntry(r, i + 1, 'gifters', viewerId)),
      mostActiveUsers: activeSorted
        .slice(0, take)
        .map((r, i) => shapeEntry(r, i + 1, 'active', viewerId)),
      vipMembers: vipSorted.slice(0, take).map((r, i) => shapeEntry(r, i + 1, 'vip', viewerId)),
      vipCount: vipSorted.length,
    };
  }

  // ---------------------------------------------------------------------------
  // Page 47 — User Ranking
  // ---------------------------------------------------------------------------

  async getMyRanking(userId: string) {
    return this.buildUserRanking(userId, userId, true);
  }

  async getUserRankingByUsername(viewerId: string, username: string) {
    const clean = (username ?? '').trim();
    if (!clean) throw new NotFoundException('User not found');
    const target = await this.prisma.user.findFirst({
      where: { username: { equals: clean, mode: 'insensitive' }, status: 'ACTIVE' },
      select: { id: true },
    });
    if (!target) throw new NotFoundException('User not found');
    return this.buildUserRanking(target.id, viewerId, target.id === viewerId);
  }

  private async buildUserRanking(targetId: string, viewerId: string, recordSnapshot: boolean) {
    const now = new Date();
    const records = await this.loadRankedRecords({ now });
    const sorted = [...records].sort(compareByCategory('top'));
    const index = sorted.findIndex((r) => r.id === targetId);
    if (index < 0) throw new NotFoundException('User ranking not found');

    const record = sorted[index];
    const globalPosition = index + 1;

    let countryPosition: number | null = null;
    let countryTotal = 0;
    if (record.country) {
      const sameCountry = sorted.filter(
        (r) => r.country?.toUpperCase() === record.country?.toUpperCase(),
      );
      countryTotal = sameCountry.length;
      const cIdx = sameCountry.findIndex((r) => r.id === targetId);
      countryPosition = cIdx >= 0 ? cIdx + 1 : null;
    }

    if (recordSnapshot && this.prisma.rankingSnapshot) {
      const periodKey = utcSnapshotKey(now);
      await this.prisma.rankingSnapshot
        .upsert({
          where: { userId_periodKey: { userId: targetId, periodKey } },
          create: {
            userId: targetId,
            periodKey,
            periodType: 'DAILY',
            rankPosition: globalPosition,
            profileRank: record.profileRank,
            tier: record.tier,
            xp: record.xp,
            followersCount: record.counts.followers,
            giftCoinsReceived: record.counts.giftCoinsReceived,
          },
          update: {
            rankPosition: globalPosition,
            profileRank: record.profileRank,
            tier: record.tier,
            xp: record.xp,
            followersCount: record.counts.followers,
            giftCoinsReceived: record.counts.giftCoinsReceived,
          },
        })
        .catch(() => undefined);
    }

    const historyRows = this.prisma.rankingSnapshot
      ? await this.prisma.rankingSnapshot.findMany({
          where: { userId: targetId },
          orderBy: { createdAt: 'desc' },
          take: 30,
        })
      : [];

    const badges = computeAchievementBadges(record.counts, record.isVerified);
    const nextRank = computeNextRankRequirements(
      record.profileInput,
      record.profileRank,
      record.tier as any,
    );

    return {
      user: {
        id: record.id,
        username: record.username,
        displayName: record.displayName,
        avatarUrl: record.avatarUrl,
        country: record.country,
        countryName: record.countryName,
        isVerified: record.isVerified,
        isMe: record.id === viewerId,
        vipPlanId: record.vipPlanId,
        vipBadge: record.vipBadge,
      },
      currentRank: {
        globalPosition,
        totalUsers: sorted.length,
        countryPosition,
        countryTotal,
        profileRank: record.profileRank,
        tier: record.tier,
      },
      experience: {
        xp: record.xp,
        level: record.level,
        xpInLevel: record.xpInLevel,
        xpForNextLevel: record.xpForNextLevel,
        breakdown: record.xpBreakdown,
      },
      nextRank,
      badges,
      badgesSummary: {
        unlocked: badges.filter((b) => b.unlocked).length,
        total: badges.length,
      },
      history: historyRows.map((row: any) => ({
        id: row.id,
        periodKey: row.periodKey,
        periodType: row.periodType,
        rankPosition: row.rankPosition,
        profileRank: row.profileRank,
        tier: row.tier,
        xp: row.xp,
        followersCount: row.followersCount,
        giftCoinsReceived: row.giftCoinsReceived,
        recordedAt: row.createdAt,
      })),
    };
  }

  // ---------------------------------------------------------------------------
  // Page 48 — Leaderboards
  // ---------------------------------------------------------------------------

  async getLeaderboard(viewerId: string, query: Record<string, string>) {
    const now = new Date();
    const period: LeaderboardPeriod = normalizePeriod(query.period);
    const category: LeaderboardCategory = normalizeCategory(query.category);
    const take = parseTake(query.take, 30);
    const skip = parseSkip(query.skip);

    let country: string | null = null;
    if (period === 'country') {
      const requested = query.country?.trim().toUpperCase();
      if (requested) {
        country = requested;
      } else {
        const viewer = await this.prisma.user.findUnique({
          where: { id: viewerId },
          select: { country: true },
        });
        country = viewer?.country?.toUpperCase() ?? null;
      }
    }

    const windowStart = periodWindowStart(period, now);
    const records = await this.loadRankedRecords({
      since: windowStart,
      country: period === 'country' ? country : null,
      now,
    });

    const filtered =
      category === 'vip' ? records.filter((r) => r.vipPlanId !== null) : records;
    filtered.sort(compareByCategory(category));

    const myIndex = filtered.findIndex((r) => r.id === viewerId);
    const myEntry =
      myIndex >= 0 ? shapeEntry(filtered[myIndex], myIndex + 1, category, viewerId) : null;

    const slice = filtered.slice(skip, skip + take);
    const items = slice.map((record, i) =>
      shapeEntry(record, skip + i + 1, category, viewerId),
    );

    return {
      period,
      periodLabel: PERIOD_LABELS[period],
      category,
      categoryLabel: CATEGORY_LABELS[category],
      periods: LEADERBOARD_PERIODS.map((id) => ({ id, label: PERIOD_LABELS[id] })),
      categories: LEADERBOARD_CATEGORIES.map((id) => ({ id, label: CATEGORY_LABELS[id] })),
      windowStart: windowStart ? windowStart.toISOString() : null,
      country,
      countryName: country ? countryName(country) : null,
      countries: COUNTRIES.map(({ code, name, continent }) => ({ code, name, continent })),
      total: filtered.length,
      take,
      skip,
      hasMore: skip + items.length < filtered.length,
      myEntry,
      items,
      updatedAt: now.toISOString(),
    };
  }
}
