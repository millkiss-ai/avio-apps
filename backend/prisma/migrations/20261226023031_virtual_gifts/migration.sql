-- CreateTable
CREATE TABLE "GiftSend" (
    "id" TEXT NOT NULL,
    "senderId" TEXT NOT NULL,
    "recipientId" TEXT NOT NULL,
    "giftCode" TEXT NOT NULL,
    "giftName" TEXT NOT NULL,
    "category" TEXT NOT NULL,
    "emoji" TEXT NOT NULL,
    "priceCoins" INTEGER NOT NULL,
    "animated" BOOLEAN NOT NULL DEFAULT false,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "GiftSend_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "GiftSend_recipientId_createdAt_idx" ON "GiftSend"("recipientId", "createdAt");

-- CreateIndex
CREATE INDEX "GiftSend_senderId_createdAt_idx" ON "GiftSend"("senderId", "createdAt");

-- CreateIndex
CREATE INDEX "GiftSend_category_idx" ON "GiftSend"("category");

-- AddForeignKey
ALTER TABLE "GiftSend" ADD CONSTRAINT "GiftSend_senderId_fkey" FOREIGN KEY ("senderId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "GiftSend" ADD CONSTRAINT "GiftSend_recipientId_fkey" FOREIGN KEY ("recipientId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
