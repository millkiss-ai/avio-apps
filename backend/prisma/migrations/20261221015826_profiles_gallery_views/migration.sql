-- AlterTable
ALTER TABLE "Profile" ADD COLUMN     "galleryVisibility" TEXT NOT NULL DEFAULT 'PUBLIC',
ADD COLUMN     "relationshipIntentVisible" BOOLEAN NOT NULL DEFAULT true,
ADD COLUMN     "relationshipStatusVisible" BOOLEAN NOT NULL DEFAULT true;

-- CreateTable
CREATE TABLE "GalleryItem" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "type" TEXT NOT NULL DEFAULT 'PHOTO',
    "url" TEXT NOT NULL,
    "sortOrder" INTEGER NOT NULL DEFAULT 0,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "GalleryItem_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ProfileView" (
    "id" TEXT NOT NULL,
    "viewedUserId" TEXT NOT NULL,
    "viewerId" TEXT NOT NULL,
    "viewedAt" TIMESTAMP(3) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ProfileView_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "GalleryItem_userId_sortOrder_idx" ON "GalleryItem"("userId", "sortOrder");

-- CreateIndex
CREATE INDEX "ProfileView_viewedUserId_idx" ON "ProfileView"("viewedUserId");

-- CreateIndex
CREATE UNIQUE INDEX "ProfileView_viewedUserId_viewerId_key" ON "ProfileView"("viewedUserId", "viewerId");

-- AddForeignKey
ALTER TABLE "GalleryItem" ADD CONSTRAINT "GalleryItem_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ProfileView" ADD CONSTRAINT "ProfileView_viewedUserId_fkey" FOREIGN KEY ("viewedUserId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ProfileView" ADD CONSTRAINT "ProfileView_viewerId_fkey" FOREIGN KEY ("viewerId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Canonicalise relationship values to the Module 4 option lists.
UPDATE "Profile" SET "relationshipStatus" = 'In a Relationship' WHERE lower("relationshipStatus") = 'in a relationship';
UPDATE "Profile" SET "relationshipStatus" = 'Prefer Not to Say' WHERE lower("relationshipStatus") = 'prefer not to say';
UPDATE "Profile" SET "relationshipStatus" = 'Single' WHERE "relationshipStatus" NOT IN ('Single', 'Dating', 'In a Relationship', 'Engaged', 'Married', 'Prefer Not to Say');

UPDATE "Profile" SET "relationshipIntent" = 'Looking for a Serious Relationship' WHERE "relationshipIntent" IN ('Long-term relationship', 'Long-term partner', 'Long-term, open to short');
UPDATE "Profile" SET "relationshipIntent" = 'Looking for Friendship' WHERE "relationshipIntent" IN ('New friends');
UPDATE "Profile" SET "relationshipIntent" = 'Looking for Love' WHERE "relationshipIntent" IN ('Short-term, open to long');
UPDATE "Profile" SET "relationshipIntent" = 'Not Looking for a Relationship' WHERE "relationshipIntent" IN ('Short-term fun', 'Still figuring it out');
UPDATE "Profile" SET "relationshipIntent" = NULL WHERE "relationshipIntent" IS NOT NULL AND "relationshipIntent" NOT IN ('Looking for Love', 'Looking for Friendship', 'Looking for a Serious Relationship', 'Looking for Marriage', 'Not Looking for a Relationship');
