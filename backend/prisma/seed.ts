import { PrismaClient } from '@prisma/client';
import * as bcrypt from 'bcrypt';

const prisma = new PrismaClient();

async function main() {
  const passwordHash = await bcrypt.hash('Pulse!123', 12);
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
}

main()
  .then(() => prisma.$disconnect())
  .catch(async (error) => {
    console.error(error);
    await prisma.$disconnect();
    process.exit(1);
  });
