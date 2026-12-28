import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { computeRank, RANK_TIERS, rankTier } from './rank';
import {
  VIP_PLANS_BY_ID,
  VipPlanIdValue,
  isSubscriptionActive,
} from '../vip/vip.constants';

export const ONLINE_WINDOW_MS = 5 * 60 * 1000;

export interface DiscoveryQuery {
  scope?: string;
  search?: string;
  username?: string;
  gender?: string;
  age?: number;
  ageMin?: number;
  ageMax?: number;
  country?: string;
  city?: string;
  interests?: string[];
  minRank?: number;
  maxDistanceKm?: number;
  onlineOnly?: boolean;
  intent?: string;
  take?: number;
  skip?: number;
  exclude?: string[];
}

const USER_SELECT = {
  id: true,
  username: true,
  gender: true,
  country: true,
  lastActiveAt: true,
  createdAt: true,
  profile: true,
  vipSubscriptions: {
    where: { status: 'ACTIVE' },
    orderBy: { createdAt: 'desc' },
    take: 1,
    select: { status: true, planId: true, expiresAt: true, currentPeriodEnd: true },
  },
} as const;

@Injectable()
export class DiscoveryService {
  constructor(private readonly prisma: PrismaService) {}

  async people(viewerId: string, query: DiscoveryQuery) {
    const scope = (query.scope ?? 'recommended').toLowerCase();
    const take = Math.min(Math.max(query.take ?? 50, 1), 500);
    const skip = Math.max(query.skip ?? 0, 0);
    const where = this.buildWhere(viewerId, query);

    const [viewer, rows] = await Promise.all([
      this.viewer(viewerId),
      this.prisma.user.findMany({
        where,
        select: USER_SELECT,
        orderBy: { createdAt: 'desc' },
        take: 500,
      }),
    ]);

    const items = rows.map((user) => this.enrich(user, viewer));
    this.sortForScope(items, scope);
    return { scope, total: items.length, items: items.slice(skip, skip + take) };
  }

  /**
   * Quick Match: find one available profile that satisfies the caller's
   * preferences. Available = active account, recently seen (online) first.
   * `exclude` carries profiles the user already skipped or viewed this session.
   */
  async quickMatch(viewerId: string, query: DiscoveryQuery) {
    await this.touchActivity(viewerId);
    const where = this.buildWhere(viewerId, query, query.exclude ?? []);

    const [viewer, rows] = await Promise.all([
      this.viewer(viewerId),
      this.prisma.user.findMany({
        where,
        select: USER_SELECT,
        orderBy: [{ lastActiveAt: 'desc' }, { createdAt: 'desc' }],
        take: 300,
      }),
    ]);

    if (!rows.length) {
      return { user: null, message: 'No more profiles match your preferences. Try widening your filters.' };
    }

    const pool = rows.map((user) => this.enrich(user, viewer)).slice(0, 60);
    const available = pool.filter((candidate) => candidate.isOnline);
    const source = available.length ? available : pool;
    const user = source[Math.floor(Math.random() * source.length)];
    return { user, message: null };
  }

  async search(viewerId: string, query: DiscoveryQuery) {
    const where = this.buildWhere(viewerId, query);
    if (query.username) {
      where.username = { contains: query.username, mode: 'insensitive' };
    } else {
      delete where.OR;
    }
    const [viewer, rows] = await Promise.all([
      this.viewer(viewerId),
      this.prisma.user.findMany({
        where,
        select: USER_SELECT,
        orderBy: { createdAt: 'desc' },
        take: 200,
      }),
    ]);
    const items = rows.map((user) => this.enrich(user, viewer));
    items.sort((a, b) => b.profile.rank - a.profile.rank || b.matchScore - a.matchScore);
    return { total: items.length, items };
  }

  async options() {
    const users = await this.prisma.user.findMany({
      where: { status: 'ACTIVE' },
      select: {
        country: true,
        gender: true,
        profile: { select: { location: true, interests: true, relationshipIntent: true } },
      },
      take: 2000,
    });
    const countries = new Set<string>();
    const cities = new Set<string>();
    const interests = new Set<string>();
    const genders = new Set<string>();
    const intents = new Set<string>();
    for (const user of users) {
      if (user.country) countries.add(user.country);
      if (user.gender) genders.add(user.gender);
      const profile = user.profile;
      if (!profile) continue;
      if (profile.location) cities.add(profile.location);
      if (profile.relationshipIntent) intents.add(profile.relationshipIntent);
      for (const interest of profile.interests ?? []) interests.add(interest);
    }
    return {
      countries: [...countries].sort(),
      cities: [...cities].sort(),
      interests: [...interests].sort(),
      genders: [...genders].sort(),
      intents: [...intents].sort(),
      ranks: RANK_TIERS,
      onlineWindowMinutes: ONLINE_WINDOW_MS / 60000,
    };
  }

  async touchActivity(userId: string) {
    await this.prisma.user
      .update({ where: { id: userId }, data: { lastActiveAt: new Date() } })
      .catch(() => undefined);
  }

  private buildWhere(viewerId: string, query: DiscoveryQuery, extraExclude: string[] = []) {
    const where: any = {
      status: 'ACTIVE',
      id: { notIn: [viewerId, ...extraExclude] },
    };

    if (query.country) where.country = { equals: query.country, mode: 'insensitive' };
    if (query.gender) where.gender = { equals: query.gender, mode: 'insensitive' };
    if (query.onlineOnly) {
      where.lastActiveAt = { gte: new Date(Date.now() - ONLINE_WINDOW_MS) };
    }
    if (query.search) {
      where.OR = [
        { username: { contains: query.search, mode: 'insensitive' } },
        { profile: { is: { displayName: { contains: query.search, mode: 'insensitive' } } } },
      ];
    }

    const profile: any = {};
    if (query.city) profile.location = { contains: query.city, mode: 'insensitive' };
    if (query.intent) profile.relationshipIntent = { equals: query.intent, mode: 'insensitive' };
    if (query.age !== undefined) profile.age = query.age;
    if (query.ageMin !== undefined || query.ageMax !== undefined) {
      profile.age = {
        ...(typeof profile.age === 'number' ? { equals: profile.age } : {}),
        ...(query.ageMin !== undefined ? { gte: query.ageMin } : {}),
        ...(query.ageMax !== undefined ? { lte: query.ageMax } : {}),
      };
    }
    if (query.minRank !== undefined) profile.rank = { gte: query.minRank };
    if (query.maxDistanceKm !== undefined) profile.distanceKm = { lte: query.maxDistanceKm };
    if (query.interests?.length) profile.interests = { hasSome: query.interests };

    if (Object.keys(profile).length) where.profile = { is: profile };
    return where;
  }

  private viewer(viewerId: string) {
    return this.prisma.user.findUnique({
      where: { id: viewerId },
      select: { id: true, country: true, profile: true },
    });
  }

  private enrich(user: any, viewer: any) {
    const { lastActiveAt, vipSubscriptions, ...safeUser } = user;
    const activeVip = Array.isArray(vipSubscriptions) ? vipSubscriptions[0] : null;
    const vipPlan =
      activeVip && isSubscriptionActive(activeVip)
        ? VIP_PLANS_BY_ID.get(activeVip.planId as VipPlanIdValue) ?? null
        : null;
    const profile = user.profile ?? {};
    const rank = profile.rank > 0 ? profile.rank : computeRank(profile);
    const isOnline =
      lastActiveAt instanceof Date && Date.now() - lastActiveAt.getTime() <= ONLINE_WINDOW_MS;

    const viewerInterests = new Set<string>(viewer?.profile?.interests ?? []);
    const candidateInterests = Array.from(new Set<string>(profile.interests ?? []));
    const sharedInterests = candidateInterests.filter((interest) => viewerInterests.has(interest));

    let matchScore = 0;
    if (viewer) {
      matchScore = Math.min(sharedInterests.length * 10, 50);
      if (viewer.country && viewer.country === user.country) matchScore += 20;
      const viewerAge = viewer.profile?.age;
      if (viewerAge && profile.age) {
        matchScore += Math.max(0, 20 - Math.abs(viewerAge - profile.age) * 2);
      }
      if (
        viewer.profile?.location &&
        profile.location &&
        viewer.profile.location.toLowerCase() === profile.location.toLowerCase()
      ) {
        matchScore += 10;
      }
      matchScore = Math.max(0, Math.min(100, matchScore));
    }

    return {
      ...safeUser,
      profile: {
        ...profile,
        rank,
        rankTier: rankTier(rank),
      },
      isOnline,
      sharedInterests,
      matchScore,
      vipBadge: vipPlan?.badgeLabel ?? null,
      vipPlanId: vipPlan?.id ?? null,
      vipBoost: vipPlan?.visibilityBoostMultiplier ?? 1,
    };
  }

  private sortForScope(items: any[], scope: string) {
    switch (scope) {
      case 'nearby':
        items.sort(
          (a, b) => (a.profile.distanceKm ?? Number.MAX_SAFE_INTEGER) - (b.profile.distanceKm ?? Number.MAX_SAFE_INTEGER),
        );
        break;
      case 'popular':
        items.sort(
          (a, b) =>
            b.profile.rank - a.profile.rank ||
            Number(b.isOnline) - Number(a.isOnline) ||
            b.matchScore - a.matchScore,
        );
        break;
      case 'new':
        items.sort(
          (a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime(),
        );
        break;
      case 'recommended':
      default:
        items.sort(
          (a, b) =>
            b.matchScore * (b.vipBoost ?? 1) - a.matchScore * (a.vipBoost ?? 1) ||
            (b.vipBoost ?? 1) - (a.vipBoost ?? 1) ||
            b.profile.rank - a.profile.rank ||
            Number(b.isOnline) - Number(a.isOnline),
        );
        break;
    }
  }
}
