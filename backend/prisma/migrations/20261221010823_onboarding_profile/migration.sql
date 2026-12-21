-- AlterTable
ALTER TABLE "Profile" ADD COLUMN     "location" TEXT,
ADD COLUMN     "preferredLanguage" TEXT,
ADD COLUMN     "relationshipIntent" TEXT;

-- AlterTable
ALTER TABLE "User" ADD COLUMN     "fullName" TEXT,
ADD COLUMN     "gender" TEXT;
