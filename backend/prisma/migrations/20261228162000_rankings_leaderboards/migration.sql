-- CreateTable
CREATE TABLE "RankingSnapshot" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "periodKey" TEXT NOT NULL,
    "periodType" TEXT NOT NULL DEFAULT 'DAILY',
    "rankPosition" INTEGER NOT NULL,
    "profileRank" INTEGER NOT NULL,
    "tier" TEXT NOT NULL,
    "xp" INTEGER NOT NULL,
    "followersCount" INTEGER NOT NULL DEFAULT 0,
    "giftCoinsReceived" INTEGER NOT NULL DEFAULT 0,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "RankingSnapshot_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "RankingSnapshot_userId_periodKey_key" ON "RankingSnapshot"("userId", "periodKey");

-- CreateIndex
CREATE INDEX "RankingSnapshot_userId_createdAt_idx" ON "RankingSnapshot"("userId", "createdAt");

-- AddForeignKey
ALTER TABLE "RankingSnapshot" ADD CONSTRAINT "RankingSnapshot_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
