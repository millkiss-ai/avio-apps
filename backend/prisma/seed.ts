import { PrismaClient } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import { computeRank } from '../src/discovery/rank';
import {
  RELATIONSHIP_INTENTS,
  RELATIONSHIP_STATUSES,
} from '../src/profile/profile.constants';
import { ageFromBirthday } from '../src/profile/profile.utils';
import {
  DEFAULT_COIN_PACKAGE_SEEDS,
  DEFAULT_ECONOMY_SETTINGS,
  ECONOMY_SETTINGS_ID,
} from '../src/economy/economy.constants';
import { gradientPhotoDataUrl } from './seed-media';

const prisma = new PrismaClient();

async function seedGallery(userId: string, photos: string[]) {
  // Only seed demo photos for an empty gallery so re-seeding never overwrites
  // photos the user uploaded themselves.
  const existing = await prisma.galleryItem.count({ where: { userId } });
  if (existing > 0) return;
  await prisma.galleryItem.createMany({
    data: photos.map((url, index) => ({ userId, type: 'PHOTO', url, sortOrder: index })),
  });
  const profile = await prisma.profile.findUnique({ where: { userId } });
  if (!profile) return;
  const changes: { avatarUrl?: string; coverUrl?: string } = {};
  if (!profile.avatarUrl) changes.avatarUrl = photos[0];
  if (!profile.coverUrl) changes.coverUrl = photos[1] ?? photos[0];
  if (Object.keys(changes).length) {
    const rank = computeRank({ ...profile, ...changes });
    await prisma.profile.update({ where: { userId }, data: { ...changes, rank } });
  }
}

async function main() {
  const passwordHash = await bcrypt.hash('Pulse!123', 12);
  const firstNames = [
    'Aisha', 'Amara', 'Amelia', 'Aria', 'Avery', 'Bella', 'Chloe', 'Emma',
    'Evelyn', 'Grace', 'Harper', 'Isabella', 'Layla', 'Luna', 'Mia', 'Mila',
    'Nora', 'Olivia', 'Sophia', 'Zoe', 'Adrian', 'Aiden', 'Caleb', 'Daniel',
    'Elijah', 'Ethan', 'Henry', 'Jack', 'Liam', 'Lucas', 'Mason', 'Noah',
    'Oliver', 'Sebastian', 'Theo', 'William', 'Mateo', 'Leo', 'Samuel',
  ];
  const lastNames = [
    'Adams', 'Brown', 'Clark', 'Davis', 'Evans', 'Harris', 'Hill', 'Jackson',
    'Johnson', 'Jones', 'King', 'Lee', 'Lewis', 'Martin', 'Moore', 'Nelson',
    'Perez', 'Robinson', 'Scott', 'Smith', 'Taylor', 'Thomas', 'Walker',
    'White', 'Williams', 'Wilson', 'Young',
  ];
  const countries = ['US', 'GB', 'CA', 'AU', 'NG', 'GH', 'ZA', 'KE', 'FR', 'DE'];
  const interests = [
    'Music', 'Travel', 'Coffee', 'Fitness', 'Food', 'Movies', 'Gaming',
    'Photography', 'Dancing', 'Reading', 'Art', 'Sports', 'Fashion',
  ];
  const relationshipStatuses = [...RELATIONSHIP_STATUSES];
  const relationshipIntents = [...RELATIONSHIP_INTENTS];
  const citiesByCountry: Record<string, string[]> = {
    US: ['New York', 'Austin', 'Seattle'],
    GB: ['London', 'Manchester', 'Bristol'],
    CA: ['Toronto', 'Vancouver', 'Montreal'],
    AU: ['Sydney', 'Melbourne', 'Brisbane'],
    NG: ['Lagos', 'Abuja', 'Port Harcourt'],
    GH: ['Accra', 'Kumasi'],
    ZA: ['Cape Town', 'Johannesburg', 'Durban'],
    KE: ['Nairobi', 'Mombasa'],
    FR: ['Paris', 'Lyon', 'Marseille'],
    DE: ['Berlin', 'Munich', 'Hamburg'],
  };
  const now = Date.now();
  const nowDate = new Date(now);

  // --- Nova (demo account) with seeded gallery photos -----------------------
  const novaPhotos = [0, 1, 2, 3].map((variant) =>
    gradientPhotoDataUrl(['#6C63FF', '#E08AB8', '#FFD9A0'], variant),
  );
  const novaProfile = {
    displayName: 'Nova',
    biography: 'Coffee, live music and spontaneous weekend trips.',
    interests: ['Music', 'Travel', 'Coffee'],
    age: 27,
    distanceKm: 3,
    location: 'Lagos',
    relationshipStatus: 'Single',
    relationshipIntent: 'Looking for a Serious Relationship',
    isVerified: true,
    avatarUrl: novaPhotos[0],
    coverUrl: novaPhotos[1],
  };
  const novaRank = computeRank(novaProfile);
  const nova = await prisma.user.upsert({
    where: { username: 'nova' },
    update: {
      emailVerified: true,
      emailVerifiedAt: new Date(),
      gender: 'Woman',
      country: 'NG',
      dateOfBirth: new Date(Date.UTC(1999, 3, 12)),
      profile: {
        update: {
          location: novaProfile.location,
          relationshipStatus: novaProfile.relationshipStatus,
          relationshipIntent: novaProfile.relationshipIntent,
          rank: novaRank,
        },
      },
    },
    create: {
      email: 'nova@pulse.local',
      emailVerified: true,
      emailVerifiedAt: new Date(),
      username: 'nova',
      passwordHash,
      gender: 'Woman',
      country: 'NG',
      dateOfBirth: new Date(Date.UTC(1999, 3, 12)),
      lastActiveAt: new Date(now),
      profile: { create: { ...novaProfile, rank: novaRank } },
      wallet: { create: { balance: 250 } },
    },
  });
  await seedGallery(nova.id, novaPhotos);

  // --- Kai (second demo account) ---------------------------------------------
  const kaiPhotos = [0, 1, 2].map((variant) =>
    gradientPhotoDataUrl(['#0F766E', '#38BDF8', '#FDE68A'], variant),
  );
  const kaiProfile = {
    displayName: 'Kai',
    biography: 'Photographer looking for good conversations and new places.',
    interests: ['Photography', 'Gaming', 'Coffee'],
    age: 29,
    distanceKm: 8,
    location: 'Lagos',
    relationshipStatus: 'Dating',
    relationshipIntent: 'Looking for Friendship',
    isVerified: true,
    avatarUrl: kaiPhotos[0],
    coverUrl: kaiPhotos[1],
  };
  const kaiRank = computeRank(kaiProfile);
  const kai = await prisma.user.upsert({
    where: { username: 'kai' },
    update: {
      emailVerified: true,
      emailVerifiedAt: new Date(),
      gender: 'Man',
      country: 'NG',
      dateOfBirth: new Date(Date.UTC(1997, 5, 15)),
      profile: {
        update: {
          location: kaiProfile.location,
          relationshipStatus: kaiProfile.relationshipStatus,
          relationshipIntent: kaiProfile.relationshipIntent,
          rank: kaiRank,
        },
      },
    },
    create: {
      email: 'kai@pulse.local',
      emailVerified: true,
      emailVerifiedAt: new Date(),
      username: 'kai',
      passwordHash,
      gender: 'Man',
      country: 'NG',
      dateOfBirth: new Date(Date.UTC(1997, 5, 15)),
      lastActiveAt: new Date(now - 60_000),
      profile: { create: { ...kaiProfile, rank: kaiRank } },
      wallet: { create: { balance: 100 } },
    },
  });
  await seedGallery(kai.id, kaiPhotos);

  // --- 498 test profiles ------------------------------------------------------
  const testUsers = Array.from({ length: 498 }, (_, index) => {
    const number = index + 1;
    const firstName = firstNames[index % firstNames.length];
    const lastName = lastNames[(index * 3) % lastNames.length];
    const displayName = `${firstName} ${lastName}`;
    const username = `test${String(number).padStart(3, '0')}`;
    const country = countries[index % countries.length];
    const cities = citiesByCountry[country];
    const gender = index % 23 === 0 ? 'Non-binary' : index % 2 === 0 ? 'Woman' : 'Man';
    // Birthday and stored age always agree, so editing/showing a birthday is
    // consistent across discovery filters, profiles and quick match.
    const dateOfBirth = new Date(
      Date.UTC(1970 + (index % 35), index % 12, 1 + (index % 28)),
    );
    const age = ageFromBirthday(dateOfBirth, nowDate);
    const profile = {
      displayName,
      biography: [
        'Coffee, good music and honest conversations.',
        'Exploring local places and meeting interesting people.',
        'Weekend adventures, fitness and great food.',
        'Looking for friends, stories and genuine connections.',
      ][index % 4],
      interests: Array.from(
        new Set([
          interests[index % interests.length],
          interests[(index * 5 + 3) % interests.length],
          interests[(index * 7 + 6) % interests.length],
        ]),
      ),
      age,
      distanceKm: 1 + (index % 75),
      location: cities[index % cities.length],
      relationshipStatus: relationshipStatuses[index % relationshipStatuses.length],
      relationshipIntent: relationshipIntents[index % relationshipIntents.length],
      isPrivate: index % 11 === 0,
      isVerified: index % 7 === 0,
    };
    return {
      email: `${username}@pulse.test`,
      username,
      passwordHash,
      status: 'ACTIVE' as const,
      country,
      gender,
      language: 'en',
      dateOfBirth,
      // Spread recent activity so online-first matching has an availability pool.
      lastActiveAt:
        index % 5 === 0
          ? new Date(now - (index % 4) * 60_000)
          : new Date(now - (index % 72 + 1) * 3600_000),
      profile: { ...profile, rank: computeRank(profile) },
      wallet: {
        balance: BigInt((index % 20) * 100),
      },
    };
  });

  for (const testUser of testUsers) {
    const profileUpdate = {
      location: testUser.profile.location,
      interests: testUser.profile.interests,
      relationshipStatus: testUser.profile.relationshipStatus,
      relationshipIntent: testUser.profile.relationshipIntent,
      age: testUser.profile.age,
      rank: testUser.profile.rank,
    };
    await prisma.user.upsert({
      where: { username: testUser.username },
      // Test accounts are seed-owned: refresh discovery/profile fields on
      // re-seed so existing local databases pick up new derived columns.
      update: {
        emailVerified: true,
        emailVerifiedAt: new Date(),
        country: testUser.country,
        gender: testUser.gender,
        dateOfBirth: testUser.dateOfBirth,
        lastActiveAt: testUser.lastActiveAt,
        profile: { update: profileUpdate },
      },
      create: {
        email: testUser.email,
        emailVerified: true,
        emailVerifiedAt: new Date(),
        username: testUser.username,
        passwordHash: testUser.passwordHash,
        status: testUser.status,
        country: testUser.country,
        gender: testUser.gender,
        language: testUser.language,
        dateOfBirth: testUser.dateOfBirth,
        lastActiveAt: testUser.lastActiveAt,
        profile: { create: testUser.profile },
        wallet: { create: { balance: testUser.wallet.balance } },
      },
    });
  }

  // --- Admin account for the economy dashboard -------------------------------
  // Local default password is Pulse!123 (same as demo accounts). Set
  // ADMIN_SEED_PASSWORD before seeding a shared or production database.
  const adminSeedPassword = process.env.ADMIN_SEED_PASSWORD?.trim() || 'Pulse!123';
  const adminPasswordHash =
    adminSeedPassword === 'Pulse!123' ? passwordHash : await bcrypt.hash(adminSeedPassword, 12);
  await prisma.user.upsert({
    where: { username: 'pulseadmin' },
    update: {
      role: 'ADMIN',
      status: 'ACTIVE',
      emailVerified: true,
      emailVerifiedAt: new Date(),
    },
    create: {
      email: 'admin@pulse.local',
      emailVerified: true,
      emailVerifiedAt: new Date(),
      username: 'pulseadmin',
      passwordHash: adminPasswordHash,
      role: 'ADMIN',
      gender: 'Man',
      country: 'NG',
      dateOfBirth: new Date(Date.UTC(1992, 0, 1)),
      lastActiveAt: new Date(now),
      profile: {
        create: {
          displayName: 'Pulse Admin',
          biography: 'Pulse economy administrator.',
          interests: ['Operations'],
          age: 34,
          location: 'Lagos',
          isVerified: true,
        },
      },
      wallet: { create: { balance: 0 } },
    },
  });

  // --- Coin/diamond economy defaults (admin-editable afterwards) ------------
  await prisma.economySettings.upsert({
    where: { id: ECONOMY_SETTINGS_ID },
    update: {},
    create: { id: ECONOMY_SETTINGS_ID, ...DEFAULT_ECONOMY_SETTINGS },
  });
  for (const seed of DEFAULT_COIN_PACKAGE_SEEDS) {
    await prisma.coinPackageConfig.upsert({
      where: { id: seed.id },
      update: {},
      create: seed,
    });
  }

  // --- Nova demo diamond balance (for local withdrawal testing) --------------
  // This is a clearly labelled ADJUSTMENT, never an EARNING: it does not count
  // as lifetime earnings and exists only so the withdrawal flow can be tried.
  const seededNovaDiamonds = 6_500n;
  const novaDiamondWallet = await prisma.diamondWallet.upsert({
    where: { userId: nova.id },
    update: {},
    create: {
      userId: nova.id,
      balance: seededNovaDiamonds,
      pending: 0n,
      lifetimeEarned: 0n,
      lifetimeWithdrawn: 0n,
    },
  });
  const seedEntryKey = `seed:nova:diamonds:${nova.id}`;
  const existingSeedEntry = await prisma.diamondLedgerEntry.findUnique({
    where: { idempotencyKey: seedEntryKey },
  });
  if (!existingSeedEntry) {
    await prisma.diamondLedgerEntry.create({
      data: {
        diamondWalletId: novaDiamondWallet.id,
        userId: nova.id,
        type: 'ADJUSTMENT',
        amount: seededNovaDiamonds,
        balanceAfter: novaDiamondWallet.balance,
        pendingAfter: novaDiamondWallet.pending,
        sourceType: 'SEED',
        description: 'Seeded demo diamond balance for local testing (not earned from payments)',
        idempotencyKey: seedEntryKey,
      },
    });
  }

  console.log(
    `Seeded 500 Pulse test accounts (Nova, Kai, 498 test profiles) + Pulse admin (pulseadmin) + economy defaults.`,
  );
}

main()
  .then(() => prisma.$disconnect())
  .catch(async (error) => {
    console.error(error);
    await prisma.$disconnect();
    process.exit(1);
  });
