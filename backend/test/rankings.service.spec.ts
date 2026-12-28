import {
  computeAchievementBadges,
  computeNextRankRequirements,
  computeXp,
  periodWindowStart,
} from '../src/rankings/rankings.constants';
import { RankingsService } from '../src/rankings/rankings.service';

function createMemoryPrisma() {
  const now = new Date();
  const future = new Date(now.getTime() + 10 * 24 * 60 * 60 * 1000);
  const old = new Date(now.getTime() - 45 * 24 * 60 * 60 * 1000);

  const users = [
    {
      id: 'u1',
      username: 'nova',
      fullName: 'Nova Lee',
      country: 'US',
      status: 'ACTIVE',
      lastActiveAt: now,
      profile: {
        displayName: 'Nova Lee',
        avatarUrl: 'data:image/png;base64,abc',
        biography: 'A long biography that easily passes forty characters for testing.',
        interests: ['Music', 'Travel', 'Coffee', 'Fitness', 'Art'],
        age: 26,
        location: 'New York',
        relationshipIntent: 'Looking for Love',
        isVerified: true,
        rank: 100,
      },
      vipSubscriptions: [
        { status: 'ACTIVE', planId: 'GOLD', expiresAt: future, currentPeriodEnd: future },
      ],
    },
    {
      id: 'u2',
      username: 'kai',
      fullName: 'Kai Chen',
      country: 'GB',
      status: 'ACTIVE',
      lastActiveAt: old,
      profile: {
        displayName: 'Kai Chen',
        avatarUrl: null,
        biography: 'Short bio',
        interests: ['Gaming'],
        age: 24,
        location: 'London',
        relationshipIntent: null,
        isVerified: false,
        rank: 35,
      },
      vipSubscriptions: [],
    },
  ];

  const follows = [
    { followingId: 'u1', createdAt: now },
    { followingId: 'u1', createdAt: now },
    { followingId: 'u2', createdAt: old },
  ];
  const posts = [
    { authorId: 'u1', createdAt: now },
    { authorId: 'u2', createdAt: now },
    { authorId: 'u2', createdAt: now },
  ];
  const comments = [
    { authorId: 'u2', createdAt: now, deletedAt: null },
    { authorId: 'u2', createdAt: now, deletedAt: null },
    { authorId: 'u2', createdAt: now, deletedAt: null },
  ];
  const messages = [{ senderId: 'u2', createdAt: now, deletedAt: null }];
  const gifts = [
    { senderId: 'u2', recipientId: 'u1', priceCoins: 500, createdAt: now },
  ];
  const views = [{ viewedUserId: 'u1', viewedAt: now }];
  const liveRooms = [{ hostId: 'u1', startedAt: now }];
  const calls = [{ callerId: 'u1', calleeId: 'u2', status: 'ENDED', createdAt: now }];
  const snapshots = new Map<string, any>();

  const filterBySince = (rows: any[], field: string, where: any) => {
    const gte = where?.[field]?.gte;
    if (!gte) return rows;
    return rows.filter((r) => new Date(r[field]).getTime() >= new Date(gte).getTime());
  };

  return {
    _snapshots: snapshots,
    user: {
      findMany: async ({ where }: any = {}) => {
        let result = users.filter((u) => u.status === (where?.status ?? 'ACTIVE'));
        if (where?.country?.equals) {
          const target = String(where.country.equals).toUpperCase();
          result = result.filter((u) => u.country?.toUpperCase() === target);
        }
        return result;
      },
      findUnique: async ({ where }: any) => users.find((u) => u.id === where.id) ?? null,
      findFirst: async ({ where }: any) =>
        users.find((u) => u.username.toLowerCase() === where.username?.equals?.toLowerCase()) ??
        null,
    },
    follow: {
      findMany: async ({ where }: any = {}) => filterBySince(follows, 'createdAt', where),
    },
    post: {
      findMany: async ({ where }: any = {}) => filterBySince(posts, 'createdAt', where),
    },
    comment: {
      findMany: async ({ where }: any = {}) => filterBySince(comments, 'createdAt', where),
    },
    message: {
      findMany: async ({ where }: any = {}) => filterBySince(messages, 'createdAt', where),
    },
    giftSend: {
      findMany: async ({ where }: any = {}) => filterBySince(gifts, 'createdAt', where),
    },
    profileView: {
      findMany: async ({ where }: any = {}) => filterBySince(views, 'viewedAt', where),
    },
    liveRoom: {
      findMany: async ({ where }: any = {}) => filterBySince(liveRooms, 'startedAt', where),
    },
    call: {
      findMany: async ({ where }: any = {}) => filterBySince(calls, 'createdAt', where),
    },
    rankingSnapshot: {
      upsert: async ({ where, create, update }: any) => {
        const key = `${where.userId_periodKey.userId}:${where.userId_periodKey.periodKey}`;
        const existing = snapshots.get(key);
        const row = existing
          ? { ...existing, ...update }
          : { id: `snap_${snapshots.size + 1}`, ...create, createdAt: new Date() };
        snapshots.set(key, row);
        return row;
      },
      findMany: async ({ where }: any = {}) =>
        [...snapshots.values()].filter((s) => !where?.userId || s.userId === where.userId),
    },
  } as any;
}

describe('RankingsService (Module 12)', () => {
  it('computes XP, badges and next rank requirements deterministically', () => {
    const xp = computeXp({
      profileRank: 80,
      posts: 2,
      comments: 3,
      followers: 4,
      messages: 10,
      giftsSent: 1,
      giftsReceived: 2,
      giftCoinsReceived: 120,
      liveRooms: 1,
      calls: 1,
      profileViews: 10,
      vipPlanId: 'GOLD',
    });
    expect(xp.xp).toBeGreaterThan(1500);
    expect(xp.level).toBeGreaterThanOrEqual(7);

    const badges = computeAchievementBadges(
      {
        profileRank: 95,
        posts: 5,
        comments: 0,
        followers: 25,
        messages: 0,
        giftsSent: 5,
        giftsReceived: 1,
        giftCoinsReceived: 100,
        liveRooms: 1,
        calls: 0,
        profileViews: 0,
        vipPlanId: 'GOLD',
      },
      true,
    );
    expect(badges.every((b) => b.unlocked)).toBe(true);

    const next = computeNextRankRequirements({ interests: ['Music'] }, 35, 'Newcomer');
    expect(next.nextTier).toBe('Bronze');
    expect(next.pointsNeeded).toBe(5);
    expect(next.isMaxTier).toBe(false);
    expect(periodWindowStart('daily')).toBeInstanceOf(Date);
    expect(periodWindowStart('weekly')).toBeInstanceOf(Date);
    expect(periodWindowStart('monthly')).toBeInstanceOf(Date);
    expect(periodWindowStart('global')).toBeNull();
  });

  it('returns all 5 sections for the Ranking Dashboard (Page 46)', async () => {
    const service = new RankingsService(createMemoryPrisma());
    const dashboard = await service.getDashboard('u1');

    expect(dashboard.topUsers[0].username).toBe('nova');
    expect(dashboard.popularUsers[0].username).toBe('nova');
    expect(dashboard.topGiftReceivers[0].username).toBe('nova');
    expect(dashboard.mostActiveUsers[0].username).toBe('kai');
    expect(dashboard.vipMembers.length).toBe(1);
    expect(dashboard.vipMembers[0].username).toBe('nova');
    expect(dashboard.mySummary?.position).toBe(1);
  });

  it('persists daily ranking history snapshot on User Ranking (Page 47)', async () => {
    const prisma = createMemoryPrisma();
    const service = new RankingsService(prisma);

    const mine = await service.getMyRanking('u1');
    expect(mine.currentRank.globalPosition).toBe(1);
    expect(mine.currentRank.tier).toBe('Diamond');
    expect(mine.history.length).toBe(1);
    expect(mine.badgesSummary.unlocked).toBeGreaterThan(0);
    expect(mine.nextRank.isMaxTier).toBe(true);
  });

  it('supports daily, weekly, monthly, global and country leaderboards (Page 48)', async () => {
    const service = new RankingsService(createMemoryPrisma());

    const globalBoard = await service.getLeaderboard('u1', { period: 'global', category: 'top' });
    expect(globalBoard.total).toBe(2);
    expect(globalBoard.items[0].username).toBe('nova');

    const countryBoard = await service.getLeaderboard('u1', { period: 'country', country: 'GB' });
    expect(countryBoard.total).toBe(1);
    expect(countryBoard.items[0].username).toBe('kai');

    const dailyActive = await service.getLeaderboard('u1', { period: 'daily', category: 'active' });
    expect(dailyActive.items[0].username).toBe('kai');
    expect(dailyActive.windowStart).toBeTruthy();

    const vipBoard = await service.getLeaderboard('u1', { period: 'global', category: 'vip' });
    expect(vipBoard.total).toBe(1);
    expect(vipBoard.items[0].username).toBe('nova');
  });
});
