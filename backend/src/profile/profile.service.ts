import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { computeRank, rankTier } from '../discovery/rank';
import { ONLINE_WINDOW_MS } from '../discovery/discovery.service';
import { computeEntitlements, isSubscriptionActive, VipPlanIdValue } from '../vip/vip.constants';
import {
  CITIES_BY_COUNTRY,
  COUNTRIES,
  GALLERY_LIMITS,
  GALLERY_VISIBILITIES,
  GENDERS,
  PROFILE_INTERESTS,
  PROFILE_TEXT_LIMITS,
  RELATIONSHIP_INTENTS,
  RELATIONSHIP_STATUSES,
} from './profile.constants';
import {
  ageFromBirthday,
  birthdayToInput,
  countryName,
  isOnlineAt,
  normalizeCountry,
  normalizeGender,
  normalizeIntent,
  normalizeStatus,
  normalizeVisibility,
  parseBirthday,
  validateGalleryMedia,
  validateImageUrl,
} from './profile.utils';

export interface ProfileUpdateBody {
  displayName?: string;
  username?: string;
  biography?: string;
  gender?: string;
  birthday?: string | null;
  country?: string | null;
  city?: string | null;
  location?: string | null;
  interests?: string[];
  relationshipStatus?: string;
  relationshipIntent?: string | null;
  relationshipStatusVisible?: boolean;
  relationshipIntentVisible?: boolean;
  relationshipVisible?: boolean;
  avatarUrl?: string | null;
  coverUrl?: string | null;
  isPrivate?: boolean;
  preferredLanguage?: string;
  age?: number;
}

export interface RelationshipUpdateBody {
  relationshipStatus?: string;
  relationshipIntent?: string | null;
  relationshipStatusVisible?: boolean;
  relationshipIntentVisible?: boolean;
}

type GalleryRow = { id: string; type: string; url: string; sortOrder: number; createdAt: Date };

@Injectable()
export class ProfileService {
  constructor(private readonly prisma: PrismaService) {}

  // ---------------------------------------------------------------------------
  // Options
  // ---------------------------------------------------------------------------

  async options() {
    const profiles = await this.prisma.profile.findMany({
      select: { interests: true, location: true },
      take: 2000,
    });
    const interests = new Set<string>(PROFILE_INTERESTS);
    const knownCities = new Set<string>(Object.values(CITIES_BY_COUNTRY).flat());
    const extraCities = new Set<string>();
    for (const profile of profiles) {
      for (const interest of profile.interests ?? []) interests.add(interest);
      if (profile.location && !knownCities.has(profile.location)) extraCities.add(profile.location);
    }
    return {
      genders: [...GENDERS],
      countries: COUNTRIES,
      citiesByCountry: CITIES_BY_COUNTRY,
      extraCities: [...extraCities].sort(),
      interests: [...interests].sort(),
      relationshipStatuses: [...RELATIONSHIP_STATUSES],
      relationshipIntentions: [...RELATIONSHIP_INTENTS],
      galleryVisibilities: GALLERY_VISIBILITIES,
      limits: {
        maxGalleryItems: GALLERY_LIMITS.maxItems,
        photoMaxMb: GALLERY_LIMITS.maxPhotoMb,
        videoMaxMb: GALLERY_LIMITS.maxVideoMb,
        maxInterests: PROFILE_TEXT_LIMITS.maxInterests,
        maxBiography: PROFILE_TEXT_LIMITS.maxBiography,
        maxDisplayName: PROFILE_TEXT_LIMITS.maxDisplayName,
        minUsername: PROFILE_TEXT_LIMITS.minUsername,
        maxUsername: PROFILE_TEXT_LIMITS.maxUsername,
        minAge: PROFILE_TEXT_LIMITS.minAge,
        maxAge: PROFILE_TEXT_LIMITS.maxAge,
      },
    };
  }

  // ---------------------------------------------------------------------------
  // Profile views
  // ---------------------------------------------------------------------------

  /** The signed-in user's own, complete profile. Also marks them active. */
  async getMe(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { profile: true },
    });
    if (!user) throw new NotFoundException('Account not found');
    await this.touch(userId);
    return this.buildView(userId, { isSelf: true, viewerFollows: false });
  }

  /** Someone else's profile. Records one profile view per viewer and applies privacy rules. */
  async getPublic(viewerId: string, username: string) {
    const handle = (username ?? '').trim();
    if (!handle) throw new NotFoundException('Profile not found');
    const target = await this.prisma.user.findFirst({
      where: { username: { equals: handle, mode: 'insensitive' } },
      include: { profile: true },
    });
    if (!target || target.status !== 'ACTIVE') throw new NotFoundException('Profile not found');
    if (target.id === viewerId) return this.getMe(viewerId);

    await this.touch(viewerId);
    await this.prisma.profileView.upsert({
      where: { viewedUserId_viewerId: { viewedUserId: target.id, viewerId } },
      create: { viewedUserId: target.id, viewerId },
      update: { viewedAt: new Date() },
    });
    const viewerFollows = await this.prisma.follow.findUnique({
      where: { followerId_followingId: { followerId: viewerId, followingId: target.id } },
    });
    return this.buildView(target.id, { isSelf: false, viewerFollows: !!viewerFollows });
  }

  private async touch(userId: string) {
    await this.prisma.user
      .update({ where: { id: userId }, data: { lastActiveAt: new Date() } })
      .catch(() => undefined);
  }

  private async buildView(
    profileUserId: string,
    ctx: { isSelf: boolean; viewerFollows: boolean },
  ) {
    const [user, followers, following, profileViews, gallery, activeVip] = await Promise.all([
      this.prisma.user.findUnique({
        where: { id: profileUserId },
        include: { profile: true },
      }),
      this.prisma.follow.count({ where: { followingId: profileUserId } }),
      this.prisma.follow.count({ where: { followerId: profileUserId } }),
      this.prisma.profileView.count({ where: { viewedUserId: profileUserId } }),
      this.prisma.galleryItem.findMany({
        where: { userId: profileUserId },
        orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
      }),
      this.prisma.vipSubscription
        ? this.prisma.vipSubscription.findFirst({
            where: { userId: profileUserId, status: 'ACTIVE' },
            orderBy: { createdAt: 'desc' },
          })
        : Promise.resolve(null),
    ]);
    if (!user) throw new NotFoundException('Profile not found');

    const profile: any = user.profile ?? {};
    const now = new Date();
    const isSelf = ctx.isSelf;
    const rank = profile.rank > 0 ? profile.rank : computeRank(profile);

    const statusVisible = isSelf || profile.relationshipStatusVisible !== false;
    const intentVisible = isSelf || profile.relationshipIntentVisible !== false;
    const galleryVisibility = normalizeVisibility(profile.galleryVisibility) ?? 'PUBLIC';
    const canSeeGallery =
      isSelf ||
      galleryVisibility === 'PUBLIC' ||
      (galleryVisibility === 'FOLLOWERS' && ctx.viewerFollows);

    const age =
      profile.age ?? (user.dateOfBirth ? ageFromBirthday(user.dateOfBirth, now) : null);

    return {
      id: user.id,
      username: user.username,
      displayName: profile.displayName ?? user.fullName ?? user.username,
      age,
      gender: normalizeGender(user.gender) ?? user.gender ?? null,
      country: user.country ?? null,
      countryName: countryName(user.country),
      city: profile.location ?? null,
      biography: profile.biography ?? '',
      interests: Array.from(new Set<string>(profile.interests ?? [])),
      avatarUrl: profile.avatarUrl ?? null,
      coverUrl: profile.coverUrl ?? null,
      relationshipStatus: statusVisible
        ? normalizeStatus(profile.relationshipStatus) ?? profile.relationshipStatus ?? null
        : null,
      relationshipIntent: intentVisible ? profile.relationshipIntent ?? null : null,
      relationshipStatusVisible: profile.relationshipStatusVisible !== false,
      relationshipIntentVisible: profile.relationshipIntentVisible !== false,
      isOnline: isOnlineAt(user.lastActiveAt, ONLINE_WINDOW_MS, now),
      isVerified: profile.isVerified === true,
      rank,
      rankTier: rankTier(rank),
      vip: (() => {
        const planId = isSubscriptionActive(activeVip, now)
          ? (activeVip!.planId as VipPlanIdValue)
          : null;
        const entitlements = computeEntitlements(planId, profile);
        return {
          isVip: entitlements.isVip,
          planId: entitlements.planId,
          planName: entitlements.planName,
          tier: entitlements.tier,
          badgeLabel: entitlements.badgeLabel,
          profileTheme: entitlements.profileTheme,
          profileFrame: entitlements.profileFrame,
        };
      })(),
      followers,
      following,
      profileViews,
      isSelf,
      isFollowing: ctx.viewerFollows,
      birthday: isSelf && user.dateOfBirth ? birthdayToInput(user.dateOfBirth) : null,
      galleryVisibility,
      galleryLocked: !canSeeGallery,
      galleryTotal: gallery.length,
      gallery: canSeeGallery ? gallery.map((item) => this.galleryItemView(item)) : [],
      memberSince: user.createdAt,
    };
  }

  // ---------------------------------------------------------------------------
  // Edit profile (Page 17)
  // ---------------------------------------------------------------------------

  async updateMe(userId: string, body: ProfileUpdateBody) {
    const existingUser = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { profile: true },
    });
    if (!existingUser || !existingUser.profile) throw new NotFoundException('Profile not found');
    const existing = existingUser.profile;

    const userData: Record<string, any> = {};
    const profileData: Record<string, any> = {};

    if (body.displayName !== undefined) {
      if (typeof body.displayName !== 'string') throw new BadRequestException('Name must be text');
      const displayName = body.displayName.trim();
      if (!displayName || displayName.length > PROFILE_TEXT_LIMITS.maxDisplayName) {
        throw new BadRequestException(
          `Name must be between 1 and ${PROFILE_TEXT_LIMITS.maxDisplayName} characters`,
        );
      }
      profileData.displayName = displayName;
      userData.fullName = displayName;
    }

    if (body.username !== undefined) {
      if (typeof body.username !== 'string') throw new BadRequestException('Username must be text');
      const handle = body.username.trim().toLowerCase();
      const valid = new RegExp(
        `^[a-z0-9_.]{${PROFILE_TEXT_LIMITS.minUsername},${PROFILE_TEXT_LIMITS.maxUsername}}$`,
      ).test(handle);
      if (!valid) {
        throw new BadRequestException(
          `Username must be ${PROFILE_TEXT_LIMITS.minUsername}–${PROFILE_TEXT_LIMITS.maxUsername} characters using letters, numbers, dots or underscores`,
        );
      }
      if (handle !== existingUser.username) {
        const taken = await this.prisma.user.findFirst({
          where: { username: handle, id: { not: userId } },
          select: { id: true },
        });
        if (taken) throw new ConflictException('That username is already taken');
        userData.username = handle;
      }
    }

    if (body.biography !== undefined) {
      if (typeof body.biography !== 'string') throw new BadRequestException('Bio must be text');
      const biography = body.biography.trim();
      if (biography.length > PROFILE_TEXT_LIMITS.maxBiography) {
        throw new BadRequestException(
          `Bio cannot be longer than ${PROFILE_TEXT_LIMITS.maxBiography} characters`,
        );
      }
      profileData.biography = biography;
    }

    if (body.gender !== undefined) {
      const gender = normalizeGender(body.gender);
      if (!gender) throw new BadRequestException('Choose a valid gender');
      userData.gender = gender;
    }

    if (body.birthday !== undefined) {
      if (body.birthday === null || body.birthday === '') {
        userData.dateOfBirth = null;
      } else {
        const birthday = parseBirthday(body.birthday);
        if (!birthday) throw new BadRequestException('Birthday must be a valid date');
        const now = new Date();
        if (birthday.getTime() > now.getTime()) {
          throw new BadRequestException('Birthday cannot be in the future');
        }
        const age = ageFromBirthday(birthday, now);
        if (age < PROFILE_TEXT_LIMITS.minAge) {
          throw new BadRequestException('You must be at least 18 years old');
        }
        if (age > PROFILE_TEXT_LIMITS.maxAge) {
          throw new BadRequestException('Birthday is out of range');
        }
        userData.dateOfBirth = birthday;
        profileData.age = age;
      }
    } else if (body.age !== undefined) {
      // Legacy callers send an age instead of a birthday.
      if (!Number.isInteger(body.age) || body.age < 18 || body.age > 90) {
        throw new BadRequestException('Age must be between 18 and 90');
      }
      profileData.age = body.age;
    }

    if (body.country !== undefined) {
      if (body.country === null || body.country === '') {
        userData.country = null;
      } else {
        const country = normalizeCountry(body.country);
        if (!country) throw new BadRequestException('Choose a supported country');
        userData.country = country;
      }
    }

    const cityInput = body.city !== undefined ? body.city : body.location;
    if (cityInput !== undefined) {
      if (cityInput === null || (typeof cityInput === 'string' && cityInput.trim() === '')) {
        profileData.location = null;
      } else if (typeof cityInput !== 'string') {
        throw new BadRequestException('City must be text');
      } else {
        const city = cityInput.trim();
        if (city.length > PROFILE_TEXT_LIMITS.maxCityLength) {
          throw new BadRequestException(
            `City cannot be longer than ${PROFILE_TEXT_LIMITS.maxCityLength} characters`,
          );
        }
        profileData.location = city;
      }
    }

    if (body.interests !== undefined) {
      if (!Array.isArray(body.interests)) throw new BadRequestException('Interests must be a list');
      const cleaned: string[] = [];
      for (const raw of body.interests) {
        if (typeof raw !== 'string') throw new BadRequestException('Interests must be text');
        const interest = raw.trim();
        if (!interest) continue;
        if (interest.length > PROFILE_TEXT_LIMITS.maxInterestLength) {
          throw new BadRequestException(
            `Each interest must be ${PROFILE_TEXT_LIMITS.maxInterestLength} characters or fewer`,
          );
        }
        if (!cleaned.includes(interest)) cleaned.push(interest);
      }
      if (cleaned.length > PROFILE_TEXT_LIMITS.maxInterests) {
        throw new BadRequestException(
          `Choose up to ${PROFILE_TEXT_LIMITS.maxInterests} interests`,
        );
      }
      profileData.interests = cleaned;
    }

    if (body.relationshipStatus !== undefined) {
      const status = normalizeStatus(body.relationshipStatus);
      if (!status) {
        throw new BadRequestException(
          `Relationship status must be one of: ${RELATIONSHIP_STATUSES.join(', ')}`,
        );
      }
      profileData.relationshipStatus = status;
    }

    if (body.relationshipIntent !== undefined) {
      if (body.relationshipIntent === null || body.relationshipIntent === '') {
        profileData.relationshipIntent = null;
      } else {
        const intent = normalizeIntent(body.relationshipIntent);
        if (!intent) {
          throw new BadRequestException(
            `Relationship intention must be one of: ${RELATIONSHIP_INTENTS.join(', ')}`,
          );
        }
        profileData.relationshipIntent = intent;
      }
    }

    if (body.relationshipStatusVisible !== undefined) {
      if (typeof body.relationshipStatusVisible !== 'boolean') {
        throw new BadRequestException('Visibility must be true or false');
      }
      profileData.relationshipStatusVisible = body.relationshipStatusVisible;
    }
    if (body.relationshipIntentVisible !== undefined) {
      if (typeof body.relationshipIntentVisible !== 'boolean') {
        throw new BadRequestException('Visibility must be true or false');
      }
      profileData.relationshipIntentVisible = body.relationshipIntentVisible;
    }
    if (body.relationshipVisible !== undefined) {
      if (typeof body.relationshipVisible !== 'boolean') {
        throw new BadRequestException('Visibility must be true or false');
      }
      if (body.relationshipStatusVisible === undefined) {
        profileData.relationshipStatusVisible = body.relationshipVisible;
      }
      if (body.relationshipIntentVisible === undefined) {
        profileData.relationshipIntentVisible = body.relationshipVisible;
      }
    }

    if (body.avatarUrl !== undefined) {
      profileData.avatarUrl =
        body.avatarUrl === null || body.avatarUrl === ''
          ? null
          : validateImageUrl(body.avatarUrl, 'Profile picture');
    }
    if (body.coverUrl !== undefined) {
      profileData.coverUrl =
        body.coverUrl === null || body.coverUrl === ''
          ? null
          : validateImageUrl(body.coverUrl, 'Cover picture');
    }

    if (body.isPrivate !== undefined) {
      if (typeof body.isPrivate !== 'boolean') {
        throw new BadRequestException('isPrivate must be true or false');
      }
      profileData.isPrivate = body.isPrivate;
    }

    if (body.preferredLanguage !== undefined) {
      if (typeof body.preferredLanguage !== 'string') {
        throw new BadRequestException('Language must be text');
      }
      const language = body.preferredLanguage.trim();
      if (language.length > 30) throw new BadRequestException('Language name is too long');
      profileData.preferredLanguage = language || null;
    }

    if (!Object.keys(profileData).length && !Object.keys(userData).length) {
      return this.getMe(userId);
    }

    const rank = computeRank({
      isVerified: existing.isVerified,
      avatarUrl: 'avatarUrl' in profileData ? profileData.avatarUrl : existing.avatarUrl,
      biography: profileData.biography ?? existing.biography,
      interests: profileData.interests ?? existing.interests,
      age: profileData.age ?? existing.age,
      location: 'location' in profileData ? profileData.location : existing.location,
      relationshipIntent:
        'relationshipIntent' in profileData
          ? profileData.relationshipIntent
          : existing.relationshipIntent,
    });
    profileData.rank = rank;

    const updates: any[] = [
      this.prisma.profile.update({ where: { userId }, data: profileData }),
    ];
    if (Object.keys(userData).length) {
      updates.push(this.prisma.user.update({ where: { id: userId }, data: userData }));
    }
    await this.prisma.$transaction(updates);

    return this.getMe(userId);
  }

  // ---------------------------------------------------------------------------
  // Relationship status & visibility (Page 18)
  // ---------------------------------------------------------------------------

  async updateRelationship(userId: string, body: RelationshipUpdateBody) {
    const existing = await this.prisma.profile.findUnique({ where: { userId } });
    if (!existing) throw new NotFoundException('Profile not found');

    const data: Record<string, any> = {};
    if (body.relationshipStatus !== undefined) {
      const status = normalizeStatus(body.relationshipStatus);
      if (!status) {
        throw new BadRequestException(
          `Relationship status must be one of: ${RELATIONSHIP_STATUSES.join(', ')}`,
        );
      }
      data.relationshipStatus = status;
    }
    if (body.relationshipIntent !== undefined) {
      if (body.relationshipIntent === null || body.relationshipIntent === '') {
        data.relationshipIntent = null;
      } else {
        const intent = normalizeIntent(body.relationshipIntent);
        if (!intent) {
          throw new BadRequestException(
            `Relationship intention must be one of: ${RELATIONSHIP_INTENTS.join(', ')}`,
          );
        }
        data.relationshipIntent = intent;
      }
    }
    if (body.relationshipStatusVisible !== undefined) {
      if (typeof body.relationshipStatusVisible !== 'boolean') {
        throw new BadRequestException('Visibility must be true or false');
      }
      data.relationshipStatusVisible = body.relationshipStatusVisible;
    }
    if (body.relationshipIntentVisible !== undefined) {
      if (typeof body.relationshipIntentVisible !== 'boolean') {
        throw new BadRequestException('Visibility must be true or false');
      }
      data.relationshipIntentVisible = body.relationshipIntentVisible;
    }
    if (!Object.keys(data).length) {
      throw new BadRequestException('Nothing to update');
    }

    data.rank = computeRank({
      isVerified: existing.isVerified,
      avatarUrl: existing.avatarUrl,
      biography: existing.biography,
      interests: existing.interests,
      age: existing.age,
      location: existing.location,
      relationshipIntent:
        'relationshipIntent' in data ? data.relationshipIntent : existing.relationshipIntent,
    });
    await this.prisma.profile.update({ where: { userId }, data });
    return this.getMe(userId);
  }

  // ---------------------------------------------------------------------------
  // Gallery (Page 16)
  // ---------------------------------------------------------------------------

  async getGallery(userId: string) {
    await this.touch(userId);
    return this.galleryFor(userId);
  }

  async addGalleryItem(userId: string, body: { type?: string; dataUrl?: string }) {
    const type = String(body?.type ?? '').trim().toUpperCase();
    if (type !== 'PHOTO' && type !== 'VIDEO') {
      throw new BadRequestException('Type must be PHOTO or VIDEO');
    }
    validateGalleryMedia(body?.dataUrl, type);
    const url = (body.dataUrl as string).trim();

    const [profile, count, maxSort] = await Promise.all([
      this.prisma.profile.findUnique({ where: { userId } }),
      this.prisma.galleryItem.count({ where: { userId } }),
      this.prisma.galleryItem.aggregate({ where: { userId }, _max: { sortOrder: true } }),
    ]);
    if (!profile) throw new NotFoundException('Profile not found');
    if (count >= GALLERY_LIMITS.maxItems) {
      throw new BadRequestException(
        `Gallery is full. You can keep up to ${GALLERY_LIMITS.maxItems} photos and videos — delete one to add another.`,
      );
    }

    // `dataUrl` was validated above.
    const item = await this.prisma.galleryItem.create({
      data: { userId, type, url, sortOrder: (maxSort._max.sortOrder ?? -1) + 1 },
    });

    // The first photo becomes the profile picture so a new profile is never blank.
    if (type === 'PHOTO' && !profile.avatarUrl) {
      await this.applyProfileMedia(userId, { avatarUrl: item.url });
    }
    return this.galleryFor(userId);
  }

  async deleteGalleryItem(userId: string, itemId: string) {
    const item = await this.prisma.galleryItem.findFirst({ where: { id: itemId, userId } });
    if (!item) throw new NotFoundException('Gallery item not found');
    const profile = await this.prisma.profile.findUnique({ where: { userId } });
    await this.prisma.galleryItem.delete({ where: { id: item.id } });

    if (profile) {
      const changes: { avatarUrl?: string | null; coverUrl?: string | null } = {};
      if (profile.avatarUrl === item.url || profile.coverUrl === item.url) {
        const nextPhoto = await this.prisma.galleryItem.findFirst({
          where: { userId, type: 'PHOTO' },
          orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
        });
        if (profile.avatarUrl === item.url) changes.avatarUrl = nextPhoto?.url ?? null;
        if (profile.coverUrl === item.url) changes.coverUrl = nextPhoto?.url ?? null;
      }
      if (Object.keys(changes).length) await this.applyProfileMedia(userId, changes);
    }
    return this.galleryFor(userId);
  }

  async reorderGallery(userId: string, body: { ids?: unknown }) {
    const ids = body?.ids;
    if (!Array.isArray(ids) || ids.some((id) => typeof id !== 'string')) {
      throw new BadRequestException('Order must be a list of gallery item ids');
    }
    const items = await this.prisma.galleryItem.findMany({
      where: { userId },
      select: { id: true },
    });
    const existing = new Set(items.map((item) => item.id));
    const unique = new Set(ids as string[]);
    if (
      unique.size !== ids.length ||
      ids.length !== existing.size ||
      (ids as string[]).some((id) => !existing.has(id))
    ) {
      throw new BadRequestException('Gallery order does not match your current gallery items');
    }
    await this.prisma.$transaction(
      (ids as string[]).map((id, index) =>
        this.prisma.galleryItem.update({ where: { id }, data: { sortOrder: index } }),
      ),
    );
    return this.galleryFor(userId);
  }

  /** Use a gallery photo as the profile picture or cover picture. */
  async setProfileMediaFromGallery(userId: string, itemId: string, kind: 'avatar' | 'cover') {
    const item = await this.prisma.galleryItem.findFirst({ where: { id: itemId, userId } });
    if (!item) throw new NotFoundException('Gallery item not found');
    if (item.type !== 'PHOTO') {
      throw new BadRequestException(
        kind === 'avatar'
          ? 'Only photos can be used as a profile picture'
          : 'Only photos can be used as a cover picture',
      );
    }
    await this.applyProfileMedia(
      userId,
      kind === 'avatar' ? { avatarUrl: item.url } : { coverUrl: item.url },
    );
    return this.galleryFor(userId);
  }

  async setGalleryPrivacy(userId: string, body: { visibility?: string }) {
    const visibility = normalizeVisibility(body?.visibility);
    if (!visibility) {
      throw new BadRequestException(
        `Gallery privacy must be one of: ${GALLERY_VISIBILITIES.map((option) => option.value).join(', ')}`,
      );
    }
    await this.prisma.profile.update({ where: { userId }, data: { galleryVisibility: visibility } });
    return this.galleryFor(userId);
  }

  private async applyProfileMedia(
    userId: string,
    changes: { avatarUrl?: string | null; coverUrl?: string | null },
  ) {
    const existing = await this.prisma.profile.findUnique({ where: { userId } });
    if (!existing) throw new NotFoundException('Profile not found');
    const rank = computeRank({
      isVerified: existing.isVerified,
      avatarUrl: 'avatarUrl' in changes ? changes.avatarUrl : existing.avatarUrl,
      biography: existing.biography,
      interests: existing.interests,
      age: existing.age,
      location: existing.location,
      relationshipIntent: existing.relationshipIntent,
    });
    await this.prisma.profile.update({ where: { userId }, data: { ...changes, rank } });
  }

  private async galleryFor(userId: string) {
    const [items, profile] = await Promise.all([
      this.prisma.galleryItem.findMany({
        where: { userId },
        orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
      }),
      this.prisma.profile.findUnique({ where: { userId } }),
    ]);
    if (!profile) throw new NotFoundException('Profile not found');
    return {
      items: items.map((item) => this.galleryItemView(item)),
      visibility: normalizeVisibility(profile.galleryVisibility) ?? 'PUBLIC',
      avatarUrl: profile.avatarUrl ?? null,
      coverUrl: profile.coverUrl ?? null,
      limits: {
        maxItems: GALLERY_LIMITS.maxItems,
        photoMaxMb: GALLERY_LIMITS.maxPhotoMb,
        videoMaxMb: GALLERY_LIMITS.maxVideoMb,
      },
    };
  }

  private galleryItemView(item: GalleryRow) {
    return {
      id: item.id,
      type: item.type === 'VIDEO' ? ('VIDEO' as const) : ('PHOTO' as const),
      url: item.url,
      sortOrder: item.sortOrder,
      createdAt: item.createdAt,
    };
  }
}
