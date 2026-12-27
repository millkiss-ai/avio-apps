-- CreateEnum
CREATE TYPE "LiveRoomStatus" AS ENUM ('LIVE', 'ENDED');

-- AlterTable
ALTER TABLE "GiftSend" ADD COLUMN     "liveRoomId" TEXT;

-- CreateTable
CREATE TABLE "LiveRoom" (
    "id" TEXT NOT NULL,
    "hostId" TEXT NOT NULL,
    "title" TEXT NOT NULL,
    "category" TEXT NOT NULL DEFAULT 'Chat',
    "status" "LiveRoomStatus" NOT NULL DEFAULT 'LIVE',
    "startedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "endedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "LiveRoom_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "LiveRoom_status_startedAt_idx" ON "LiveRoom"("status", "startedAt");

-- CreateIndex
CREATE INDEX "LiveRoom_hostId_status_idx" ON "LiveRoom"("hostId", "status");

-- CreateIndex
CREATE INDEX "GiftSend_liveRoomId_createdAt_idx" ON "GiftSend"("liveRoomId", "createdAt");

-- AddForeignKey
ALTER TABLE "GiftSend" ADD CONSTRAINT "GiftSend_liveRoomId_fkey" FOREIGN KEY ("liveRoomId") REFERENCES "LiveRoom"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LiveRoom" ADD CONSTRAINT "LiveRoom_hostId_fkey" FOREIGN KEY ("hostId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
