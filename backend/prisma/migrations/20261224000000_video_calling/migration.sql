-- AlterTable
ALTER TABLE "Call" ADD COLUMN "kind" TEXT NOT NULL DEFAULT 'VOICE';

-- CreateIndex
CREATE INDEX "Call_kind_idx" ON "Call"("kind");
