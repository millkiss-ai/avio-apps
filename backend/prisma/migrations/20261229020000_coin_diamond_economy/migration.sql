-- CreateEnum
CREATE TYPE "UserRole" AS ENUM ('USER', 'ADMIN');

-- CreateEnum
CREATE TYPE "DiamondTransactionType" AS ENUM ('EARNING', 'GIFT_EARNING', 'WITHDRAWAL', 'WITHDRAWAL_REFUND', 'ADJUSTMENT');

-- AlterEnum
ALTER TYPE "TransactionType" ADD VALUE 'CHAT_CHARGE';

-- AlterTable
ALTER TABLE "User" ADD COLUMN     "role" "UserRole" NOT NULL DEFAULT 'USER';

-- CreateTable
CREATE TABLE "DiamondWallet" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "balance" BIGINT NOT NULL DEFAULT 0,
    "pending" BIGINT NOT NULL DEFAULT 0,
    "lifetimeEarned" BIGINT NOT NULL DEFAULT 0,
    "lifetimeWithdrawn" BIGINT NOT NULL DEFAULT 0,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "DiamondWallet_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "DiamondLedgerEntry" (
    "id" TEXT NOT NULL,
    "diamondWalletId" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "type" "DiamondTransactionType" NOT NULL,
    "amount" BIGINT NOT NULL,
    "balanceAfter" BIGINT NOT NULL,
    "pendingAfter" BIGINT NOT NULL DEFAULT 0,
    "sourceType" TEXT,
    "sourceId" TEXT,
    "counterpartyId" TEXT,
    "description" TEXT,
    "idempotencyKey" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "DiamondLedgerEntry_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "EconomySettings" (
    "id" TEXT NOT NULL DEFAULT 'default',
    "billingEnabled" BOOLEAN NOT NULL DEFAULT true,
    "chatBillingEnabled" BOOLEAN NOT NULL DEFAULT true,
    "callBillingEnabled" BOOLEAN NOT NULL DEFAULT true,
    "giftEarningEnabled" BOOLEAN NOT NULL DEFAULT true,
    "chatRateCoins" INTEGER NOT NULL DEFAULT 30,
    "voiceRateCoinsPerMinute" INTEGER NOT NULL DEFAULT 250,
    "videoRateCoinsPerMinute" INTEGER NOT NULL DEFAULT 1000,
    "diamondEarnBps" INTEGER NOT NULL DEFAULT 5000,
    "withdrawalsEnabled" BOOLEAN NOT NULL DEFAULT true,
    "requireKyc" BOOLEAN NOT NULL DEFAULT true,
    "diamondsPerUsd" INTEGER NOT NULL DEFAULT 5000,
    "minWithdrawalDiamonds" INTEGER NOT NULL DEFAULT 5000,
    "withdrawalFeeBps" INTEGER NOT NULL DEFAULT 0,
    "payoutMethods" TEXT[] DEFAULT ARRAY['bank_transfer', 'paypal', 'gcash', 'payoneer']::TEXT[],
    "payoutNote" TEXT NOT NULL DEFAULT 'Manual payout after admin review. Processing usually takes 1-3 business days.',
    "updatedById" TEXT,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "EconomySettings_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "CoinPackageConfig" (
    "id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "coins" INTEGER NOT NULL,
    "bonusCoins" INTEGER NOT NULL DEFAULT 0,
    "priceCents" INTEGER NOT NULL,
    "currency" TEXT NOT NULL DEFAULT 'USD',
    "productId" TEXT NOT NULL,
    "description" TEXT NOT NULL DEFAULT '',
    "popular" BOOLEAN NOT NULL DEFAULT false,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "sortOrder" INTEGER NOT NULL DEFAULT 0,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "CoinPackageConfig_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "CallBilling" (
    "id" TEXT NOT NULL,
    "callId" TEXT NOT NULL,
    "minuteIndex" INTEGER NOT NULL,
    "callerId" TEXT NOT NULL,
    "calleeId" TEXT NOT NULL,
    "kind" TEXT NOT NULL,
    "coinsCharged" INTEGER NOT NULL,
    "diamondsCredited" INTEGER NOT NULL,
    "earnBps" INTEGER NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "CallBilling_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "KycProfile" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "legalName" TEXT NOT NULL,
    "country" TEXT,
    "phone" TEXT,
    "idType" TEXT NOT NULL,
    "idNumber" TEXT NOT NULL,
    "status" TEXT NOT NULL DEFAULT 'PENDING',
    "note" TEXT,
    "submittedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "reviewedAt" TIMESTAMP(3),
    "reviewedById" TEXT,

    CONSTRAINT "KycProfile_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "WithdrawalRequest" (
    "id" TEXT NOT NULL,
    "reference" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "diamonds" INTEGER NOT NULL,
    "feeDiamonds" INTEGER NOT NULL DEFAULT 0,
    "netDiamonds" INTEGER NOT NULL,
    "diamondsPerUsd" INTEGER NOT NULL,
    "feeBps" INTEGER NOT NULL DEFAULT 0,
    "payoutUsdCents" INTEGER NOT NULL,
    "currency" TEXT NOT NULL DEFAULT 'USD',
    "method" TEXT NOT NULL,
    "accountName" TEXT NOT NULL,
    "accountNumber" TEXT NOT NULL,
    "bankName" TEXT,
    "note" TEXT,
    "status" TEXT NOT NULL DEFAULT 'PENDING',
    "idempotencyKey" TEXT NOT NULL,
    "adminNote" TEXT,
    "payoutReference" TEXT,
    "processedById" TEXT,
    "submittedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "reviewedAt" TIMESTAMP(3),
    "paidAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "WithdrawalRequest_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "EconomyAuditLog" (
    "id" TEXT NOT NULL,
    "adminId" TEXT NOT NULL,
    "action" TEXT NOT NULL,
    "targetType" TEXT NOT NULL,
    "targetId" TEXT,
    "details" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "EconomyAuditLog_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "DiamondWallet_userId_key" ON "DiamondWallet"("userId");

-- CreateIndex
CREATE UNIQUE INDEX "DiamondLedgerEntry_idempotencyKey_key" ON "DiamondLedgerEntry"("idempotencyKey");

-- CreateIndex
CREATE INDEX "DiamondLedgerEntry_userId_createdAt_idx" ON "DiamondLedgerEntry"("userId", "createdAt");

-- CreateIndex
CREATE INDEX "DiamondLedgerEntry_type_idx" ON "DiamondLedgerEntry"("type");

-- CreateIndex
CREATE INDEX "DiamondLedgerEntry_sourceType_sourceId_idx" ON "DiamondLedgerEntry"("sourceType", "sourceId");

-- CreateIndex
CREATE UNIQUE INDEX "CoinPackageConfig_productId_key" ON "CoinPackageConfig"("productId");

-- CreateIndex
CREATE INDEX "CallBilling_callerId_createdAt_idx" ON "CallBilling"("callerId", "createdAt");

-- CreateIndex
CREATE INDEX "CallBilling_calleeId_createdAt_idx" ON "CallBilling"("calleeId", "createdAt");

-- CreateIndex
CREATE UNIQUE INDEX "CallBilling_callId_minuteIndex_key" ON "CallBilling"("callId", "minuteIndex");

-- CreateIndex
CREATE UNIQUE INDEX "KycProfile_userId_key" ON "KycProfile"("userId");

-- CreateIndex
CREATE INDEX "KycProfile_status_idx" ON "KycProfile"("status");

-- CreateIndex
CREATE UNIQUE INDEX "WithdrawalRequest_reference_key" ON "WithdrawalRequest"("reference");

-- CreateIndex
CREATE UNIQUE INDEX "WithdrawalRequest_idempotencyKey_key" ON "WithdrawalRequest"("idempotencyKey");

-- CreateIndex
CREATE INDEX "WithdrawalRequest_userId_createdAt_idx" ON "WithdrawalRequest"("userId", "createdAt");

-- CreateIndex
CREATE INDEX "WithdrawalRequest_status_createdAt_idx" ON "WithdrawalRequest"("status", "createdAt");

-- CreateIndex
CREATE INDEX "EconomyAuditLog_adminId_createdAt_idx" ON "EconomyAuditLog"("adminId", "createdAt");

-- CreateIndex
CREATE INDEX "EconomyAuditLog_targetType_targetId_idx" ON "EconomyAuditLog"("targetType", "targetId");

-- AddForeignKey
ALTER TABLE "DiamondWallet" ADD CONSTRAINT "DiamondWallet_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "DiamondLedgerEntry" ADD CONSTRAINT "DiamondLedgerEntry_diamondWalletId_fkey" FOREIGN KEY ("diamondWalletId") REFERENCES "DiamondWallet"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "DiamondLedgerEntry" ADD CONSTRAINT "DiamondLedgerEntry_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "CallBilling" ADD CONSTRAINT "CallBilling_callId_fkey" FOREIGN KEY ("callId") REFERENCES "Call"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "KycProfile" ADD CONSTRAINT "KycProfile_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "WithdrawalRequest" ADD CONSTRAINT "WithdrawalRequest_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "WithdrawalRequest" ADD CONSTRAINT "WithdrawalRequest_processedById_fkey" FOREIGN KEY ("processedById") REFERENCES "User"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "EconomyAuditLog" ADD CONSTRAINT "EconomyAuditLog_adminId_fkey" FOREIGN KEY ("adminId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;


