-- CreateEnum
CREATE TYPE "VipPlanId" AS ENUM ('BASIC', 'SILVER', 'GOLD', 'PREMIUM');

-- CreateEnum
CREATE TYPE "SubscriptionStatus" AS ENUM ('PENDING', 'ACTIVE', 'CANCELLED', 'EXPIRED', 'FAILED');

-- AlterTable
ALTER TABLE "Profile"
ADD COLUMN "profileTheme" TEXT,
ADD COLUMN "profileFrame" TEXT;

-- CreateTable
CREATE TABLE "VipSubscription" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "planId" "VipPlanId" NOT NULL,
    "planName" TEXT NOT NULL,
    "priceCents" INTEGER NOT NULL,
    "currency" TEXT NOT NULL DEFAULT 'USD',
    "billingCycleDays" INTEGER NOT NULL DEFAULT 30,
    "status" "SubscriptionStatus" NOT NULL DEFAULT 'PENDING',
    "provider" "PaymentProvider" NOT NULL,
    "reference" TEXT NOT NULL,
    "providerRef" TEXT,
    "checkoutUrl" TEXT,
    "autoRenew" BOOLEAN NOT NULL DEFAULT true,
    "cancelAtPeriodEnd" BOOLEAN NOT NULL DEFAULT false,
    "startedAt" TIMESTAMP(3),
    "currentPeriodEnd" TIMESTAMP(3),
    "renewalDate" TIMESTAMP(3),
    "cancelledAt" TIMESTAMP(3),
    "expiresAt" TIMESTAMP(3),
    "failureReason" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "VipSubscription_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "VipPayment" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "subscriptionId" TEXT NOT NULL,
    "planId" "VipPlanId" NOT NULL,
    "planName" TEXT NOT NULL,
    "kind" TEXT NOT NULL DEFAULT 'SUBSCRIPTION',
    "amountCents" INTEGER NOT NULL,
    "currency" TEXT NOT NULL DEFAULT 'USD',
    "provider" "PaymentProvider" NOT NULL,
    "status" "PaymentStatus" NOT NULL DEFAULT 'PENDING',
    "reference" TEXT NOT NULL,
    "providerRef" TEXT,
    "failureReason" TEXT,
    "periodStart" TIMESTAMP(3),
    "periodEnd" TIMESTAMP(3),
    "paidAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "VipPayment_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "VipSubscription_reference_key" ON "VipSubscription"("reference");

-- CreateIndex
CREATE UNIQUE INDEX "VipSubscription_providerRef_key" ON "VipSubscription"("providerRef");

-- CreateIndex
CREATE INDEX "VipSubscription_userId_createdAt_idx" ON "VipSubscription"("userId", "createdAt");

-- CreateIndex
CREATE INDEX "VipSubscription_userId_status_idx" ON "VipSubscription"("userId", "status");

-- CreateIndex
CREATE INDEX "VipSubscription_status_idx" ON "VipSubscription"("status");

-- CreateIndex
CREATE UNIQUE INDEX "VipPayment_reference_key" ON "VipPayment"("reference");

-- CreateIndex
CREATE UNIQUE INDEX "VipPayment_providerRef_key" ON "VipPayment"("providerRef");

-- CreateIndex
CREATE INDEX "VipPayment_userId_createdAt_idx" ON "VipPayment"("userId", "createdAt");

-- CreateIndex
CREATE INDEX "VipPayment_subscriptionId_createdAt_idx" ON "VipPayment"("subscriptionId", "createdAt");

-- CreateIndex
CREATE INDEX "VipPayment_status_idx" ON "VipPayment"("status");

-- AddForeignKey
ALTER TABLE "VipSubscription" ADD CONSTRAINT "VipSubscription_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "VipPayment" ADD CONSTRAINT "VipPayment_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "VipPayment" ADD CONSTRAINT "VipPayment_subscriptionId_fkey" FOREIGN KEY ("subscriptionId") REFERENCES "VipSubscription"("id") ON DELETE CASCADE ON UPDATE CASCADE;
