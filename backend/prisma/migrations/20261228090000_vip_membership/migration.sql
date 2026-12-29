-- CreateTable
CREATE TABLE "VipSubscription" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "planId" TEXT NOT NULL,
    "status" TEXT NOT NULL DEFAULT 'ACTIVE',
    "startedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "currentPeriodStart" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "renewalDate" TIMESTAMP(3),
    "cancelAtPeriodEnd" BOOLEAN NOT NULL DEFAULT false,
    "cancelledAt" TIMESTAMP(3),
    "stripeSubscriptionId" TEXT,
    "stripeCustomerId" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "VipSubscription_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "VipPayment" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "subscriptionId" TEXT,
    "planId" TEXT NOT NULL,
    "planName" TEXT NOT NULL,
    "kind" TEXT NOT NULL DEFAULT 'NEW',
    "amountCents" INTEGER NOT NULL,
    "currency" TEXT NOT NULL DEFAULT 'USD',
    "provider" "PaymentProvider" NOT NULL DEFAULT 'WEB_GATEWAY',
    "status" "PaymentStatus" NOT NULL DEFAULT 'PENDING',
    "reference" TEXT NOT NULL,
    "providerRef" TEXT,
    "checkoutUrl" TEXT,
    "failureReason" TEXT,
    "periodStart" TIMESTAMP(3),
    "periodEnd" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "paidAt" TIMESTAMP(3),
    "refundedAt" TIMESTAMP(3),

    CONSTRAINT "VipPayment_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "VipSubscription_userId_key" ON "VipSubscription"("userId");

-- CreateIndex
CREATE UNIQUE INDEX "VipSubscription_stripeSubscriptionId_key" ON "VipSubscription"("stripeSubscriptionId");

-- CreateIndex
CREATE INDEX "VipSubscription_status_idx" ON "VipSubscription"("status");

-- CreateIndex
CREATE INDEX "VipSubscription_expiresAt_idx" ON "VipSubscription"("expiresAt");

-- CreateIndex
CREATE UNIQUE INDEX "VipPayment_reference_key" ON "VipPayment"("reference");

-- CreateIndex
CREATE UNIQUE INDEX "VipPayment_providerRef_key" ON "VipPayment"("providerRef");

-- CreateIndex
CREATE INDEX "VipPayment_userId_createdAt_idx" ON "VipPayment"("userId", "createdAt");

-- CreateIndex
CREATE INDEX "VipPayment_status_idx" ON "VipPayment"("status");

-- AddForeignKey
ALTER TABLE "VipSubscription" ADD CONSTRAINT "VipSubscription_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "VipPayment" ADD CONSTRAINT "VipPayment_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "VipPayment" ADD CONSTRAINT "VipPayment_subscriptionId_fkey" FOREIGN KEY ("subscriptionId") REFERENCES "VipSubscription"("id") ON DELETE SET NULL ON UPDATE CASCADE;
