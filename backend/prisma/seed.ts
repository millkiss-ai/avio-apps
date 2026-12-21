import { PrismaClient } from '@prisma/client';
import * as bcrypt from 'bcrypt';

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
  await prisma.user.upsert({
    where: { username: 'nova' },
    update: {},
    create: {
      email: 'nova@pulse.local',
      username: 'nova',
      passwordHash,
      profile: { create: { displayName: 'Nova', biography: 'Coffee, live music and spontaneous weekend trips.', interests: ['Music', 'Travel'], age: 27, distanceKm: 3, isVerified: true } },
      wallet: { create: { balance: 250 } },
    },
  });
  await prisma.user.upsert({
    where: { username: 'kai' },
    update: {},
    create: {
      email: 'kai@pulse.local',
      username: 'kai',
      passwordHash,
      profile: { create: { displayName: 'Kai', biography: 'Photographer looking for good conversations and new places.', interests: ['Photography', 'Gaming'], age: 29, distanceKm: 8, isVerified: true } },
      wallet: { create: { balance: 100 } },
    },
  });

  const testUsers = Array.from({ length: 498 }, (_, index) => {
    const number = index + 1;
    const firstName = firstNames[index % firstNames.length];
    const lastName = lastNames[(index * 3) % lastNames.length];
    const displayName = `${firstName} ${lastName}`;
    const username = `test${String(number).padStart(3, '0')}`;
    return {
      email: `${username}@pulse.test`,
      username,
      passwordHash,
      status: 'ACTIVE' as const,
      country: countries[index % countries.length],
      language: 'en',
      dateOfBirth: new Date(
        1990 + (index % 18),
        index % 12,
        1 + (index % 28),
      ),
      profile: {
        displayName,
        biography: [
          'Coffee, good music and honest conversations.',
          'Exploring local places and meeting interesting people.',
          'Weekend adventures, fitness and great food.',
          'Looking for friends, stories and genuine connections.',
        ][index % 4],
        interests: [
          interests[index % interests.length],
          interests[(index * 5 + 3) % interests.length],
          interests[(index * 7 + 6) % interests.length],
        ],
        age: 21 + (index % 48),
        distanceKm: 1 + (index % 75),
        relationshipStatus: relationshipStatuses[index % relationshipStatuses.length],
        isPrivate: index % 11 === 0,
        isVerified: index % 7 === 0,
      },
      wallet: {
        balance: BigInt((index % 20) * 100),
      },
    };
  });

  for (const testUser of testUsers) {
    await prisma.user.upsert({
      where: { username: testUser.username },
      update: {},
      create: {
        email: testUser.email,
        username: testUser.username,
        passwordHash: testUser.passwordHash,
        status: testUser.status,
        country: testUser.country,
        language: testUser.language,
        dateOfBirth: testUser.dateOfBirth,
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
