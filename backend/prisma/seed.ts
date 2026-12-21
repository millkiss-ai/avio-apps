import { PrismaClient } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import { computeRank } from '../src/discovery/rank';

const prisma = new PrismaClient();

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
  const relationshipStatuses = [
    'Single', 'In a relationship', 'Engaged', 'Married',
    'Separated', 'Divorced', 'Widowed', 'Prefer not to say',
  ];
  const relationshipIntents = [
    'Long-term partner',
    'Long-term, open to short',
    'Short-term, open to long',
    'Short-term fun',
    'New friends',
    'Still figuring it out',
  ];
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
  await prisma.user.upsert({
    where: { username: 'nova' },
    update: {
      gender: 'Woman',
      country: 'NG',
      profile: {
        update: {
          location: 'Lagos',
          relationshipIntent: 'Long-term partner',
          rank: computeRank({ isVerified: true, biography: 'Coffee, live music and spontaneous weekend trips.', interests: ['Music', 'Travel'], age: 27, location: 'Lagos', relationshipIntent: 'Long-term partner' }),
        },
      },
    },
    create: {
      email: 'nova@pulse.local',
      username: 'nova',
      passwordHash,
      gender: 'Woman',
      country: 'NG',
      lastActiveAt: new Date(now),
      profile: { create: { displayName: 'Nova', biography: 'Coffee, live music and spontaneous weekend trips.', interests: ['Music', 'Travel'], age: 27, distanceKm: 3, location: 'Lagos', relationshipIntent: 'Long-term partner', isVerified: true, rank: computeRank({ isVerified: true, biography: 'Coffee, live music and spontaneous weekend trips.', interests: ['Music', 'Travel'], age: 27, location: 'Lagos', relationshipIntent: 'Long-term partner' }) } },
      wallet: { create: { balance: 250 } },
    },
  });
  await prisma.user.upsert({
    where: { username: 'kai' },
    update: {
      gender: 'Man',
      country: 'NG',
      profile: {
        update: {
          location: 'Lagos',
          relationshipIntent: 'New friends',
          rank: computeRank({ isVerified: true, biography: 'Photographer looking for good conversations and new places.', interests: ['Photography', 'Gaming'], age: 29, location: 'Lagos', relationshipIntent: 'New friends' }),
        },
      },
    },
    create: {
      email: 'kai@pulse.local',
      username: 'kai',
      passwordHash,
      gender: 'Man',
      country: 'NG',
      lastActiveAt: new Date(now - 60_000),
      profile: { create: { displayName: 'Kai', biography: 'Photographer looking for good conversations and new places.', interests: ['Photography', 'Gaming'], age: 29, distanceKm: 8, location: 'Lagos', relationshipIntent: 'New friends', isVerified: true, rank: computeRank({ isVerified: true, biography: 'Photographer looking for good conversations and new places.', interests: ['Photography', 'Gaming'], age: 29, location: 'Lagos', relationshipIntent: 'New friends' }) } },
      wallet: { create: { balance: 100 } },
    },
  });

  const testUsers = Array.from({ length: 498 }, (_, index) => {
    const number = index + 1;
    const firstName = firstNames[index % firstNames.length];
    const lastName = lastNames[(index * 3) % lastNames.length];
    const displayName = `${firstName} ${lastName}`;
    const username = `test${String(number).padStart(3, '0')}`;
    const country = countries[index % countries.length];
    const cities = citiesByCountry[country];
    const gender = index % 23 === 0 ? 'Non-binary' : index % 2 === 0 ? 'Woman' : 'Man';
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
      age: 21 + (index % 48),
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
      dateOfBirth: new Date(
        1990 + (index % 18),
        index % 12,
        1 + (index % 28),
      ),
      // Spread recent activity so online-first matching has an availability pool.
      lastActiveAt: index % 5 === 0 ? new Date(now - (index % 4) * 60_000) : new Date(now - (index % 72 + 1) * 3600_000),
      profile: { ...profile, rank: computeRank(profile) },
      wallet: {
        balance: BigInt((index % 20) * 100),
      },
    };
  });

  for (const testUser of testUsers) {
    await prisma.user.upsert({
      where: { username: testUser.username },
      // Test accounts are seed-owned: refresh discovery fields on re-seed so
      // existing local databases pick up new derived columns.
      update: {
        country: testUser.country,
        gender: testUser.gender,
        lastActiveAt: testUser.lastActiveAt,
        profile: {
          update: {
            location: testUser.profile.location,
            interests: testUser.profile.interests,
            relationshipIntent: testUser.profile.relationshipIntent,
            rank: testUser.profile.rank,
          },
        },
      },
      create: {
        email: testUser.email,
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

  console.log(`Seeded 500 Pulse test accounts (Nova, Kai, and 498 test profiles).`);
}

main()
  .then(() => prisma.$disconnect())
  .catch(async (error) => {
    console.error(error);
    await prisma.$disconnect();
    process.exit(1);
  });
