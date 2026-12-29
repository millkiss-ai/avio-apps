-- VIP profile customisation: selected theme/frame chosen by entitled members.
-- These columns are read by ProfileService and written when applying VIP
-- entitlements, so they must exist in the database.
ALTER TABLE "Profile"
ADD COLUMN "profileTheme" TEXT,
ADD COLUMN "profileFrame" TEXT;
