import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { randomBytes } from 'crypto';
import { PrismaService } from '../prisma/prisma.service';
import { PaymentGatewaysService, StripeEvent } from '../wallet/payment-gateways.service';
import { formatUsdPrice } from '../wallet/wallet.constants';
import {
  VIP_BENEFITS,
  VIP_BILLING_CYCLE_DAYS,
  VIP_EXCLUSIVE_GIFT_HIGHLIGHTS,
  VIP_PLANS,
  VIP_PLANS_BY_ID,
  VIP_PROFILE_FRAMES,
  VIP_PROFILE_THEMES,
  VIP_STORE_NOTE,
  VipPlanDefinition,
  VipPlanIdValue,
  canUpgradeTo,
  computeEntitlements,
  findVipPlan,
  isSubscriptionActive,
  planTier,
  publicVipPlan,
} from './vip.constants';

const DAY_MS = 24 * 60 * 60 * 1000;
const PAYMENT_STATUSES = ['ALL', 'PENDING', 'PAID', 'FAILED', 'CANCELLED', 'REFUNDED'] as const;

function parseTake(value: unknown, fallback = 20): number {
  if (value === undefined || value === null || value === '') return fallback;
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(1, Math.min(Math.floor(n), 50));
}

function parseSkip(value: unknown): number {
  if (value === undefined || value === null || value === '') return 0;
  const n = typeof value === 'number' ? value : Number(value);
  if (!Number.isFinite(n)) return 0;
  return Math.max(0, Math.floor(n));
}

function createVipReference(prefix: 'VIP' | 'VIPP', now: Date = new Date()): string {
  const time = now.getTime().toString(36).toUpperCase();
  const rand = randomBytes(4).toString('hex').toUpperCase();
  return `${prefix}-${time}-${rand}`;
}

function webAppBaseUrl(): string {
  const configured = process.env.WEB_APP_URL?.trim();
  if (configured && /^https?:\/\//i.test(configured)) {
    return configured.replace(/\/+$/, '');
  }
  return 'http://localhost:3000';
}

function shapeVipPayment(payment: any) {
  return {
    id: payment.id,
    subscriptionId: payment.subscriptionId,
    planId: payment.planId,
    planName: payment.planName,
    kind: payment.kind,
    amountCents: payment.amountCents,
    amountLabel: formatUsdPrice(payment.amountCents),
    currency: payment.currency,
    provider: payment.provider,
    status: payment.status,
    reference: payment.reference,
    failureReason: payment.failureReason ?? null,
    periodStart: payment.periodStart ?? null,
    periodEnd: payment.periodEnd ?? null,
    paidAt: payment.paidAt ?? null,
    createdAt: payment.createdAt,
  };
}

function shapeVipSubscription(
  sub: any,
  options: { includeCheckoutUrl?: boolean; now?: Date } = {},
) {
  const now = options.now ?? new Date();
  const plan = VIP_PLANS_BY_ID.get(sub.planId as VipPlanIdValue) ?? null;
  const active = isSubscriptionActive(sub, now);
  const effectiveStatus =
    sub.status === 'ACTIVE' && !active ? 'EXPIRED' : sub.status;
  return {
    id: sub.id,
    planId: sub.planId,
    planName: sub.planName,
    tier: plan?.tier ?? 0,
    badgeLabel: plan?.badgeLabel ?? null,
    priceCents: sub.priceCents,
    priceLabel: formatUsdPrice(sub.priceCents),
    currency: sub.currency,
    billingCycleDays: sub.billingCycleDays ?? VIP_BILLING_CYCLE_DAYS,
    status: effectiveStatus,
    provider: sub.provider,
    reference: sub.reference,
    autoRenew: effectiveStatus === 'ACTIVE' && sub.autoRenew === true && !sub.cancelAtPeriodEnd,
    cancelAtPeriodEnd: sub.cancelAtPeriodEnd === true,
    startedAt: sub.startedAt ?? null,
    currentPeriodEnd: sub.currentPeriodEnd ?? null,
    expiresAt: sub.expiresAt ?? sub.currentPeriodEnd ?? null,
    renewalDate:
      effectiveStatus === 'ACTIVE' && sub.autoRenew !== false && !sub.cancelAtPeriodEnd
        ? sub.renewalDate ?? sub.currentPeriodEnd ?? null
        : null,
    cancelledAt: sub.cancelledAt ?? null,
    failureReason: sub.failureReason ?? null,
    createdAt: sub.createdAt,
    updatedAt: sub.updatedAt,
    ...(options.includeCheckoutUrl && effectiveStatus === 'PENDING' && sub.checkoutUrl
      ? { checkoutUrl: sub.checkoutUrl }
      : {}),
  };
}

@Injectable()
export class VipService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly gateways: PaymentGatewaysService,
  ) {}

  // ---------------------------------------------------------------------------
  // Internal lookup helpers
  // ---------------------------------------------------------------------------

  private async expireStaleSubscriptions(userId: string, now: Date = new Date()) {
    const active = await this.prisma.vipSubscription.findMany({
      where: { userId, status: 'ACTIVE' },
      orderBy: { createdAt: 'desc' },
    });
    for (const sub of active) {
      if (!isSubscriptionActive(sub, now)) {
        await this.prisma.vipSubscription.update({
          where: { id: sub.id },
          data: { status: 'EXPIRED', autoRenew: false, renewalDate: null },
        });
      }
    }
  }

  private async getCurrentAndPending(userId: string, now: Date = new Date()) {
    await this.expireStaleSubscriptions(userId, now);
    const subscriptions = await this.prisma.vipSubscription.findMany({
      where: { userId },
      orderBy: { createdAt: 'desc' },
      take: 10,
    });
    const active =
      subscriptions.find((sub) => isSubscriptionActive(sub, now)) ?? null;
    const pending =
      subscriptions.find((sub) => sub.status === 'PENDING') ?? null;
    const latest = subscriptions[0] ?? null;
    return { active, pending, latest, subscriptions };
  }

  private async getProfileCustomisation(userId: string) {
    const profile = await this.prisma.profile.findUnique({
      where: { userId },
      select: { profileTheme: true, profileFrame: true },
    });
    return profile ?? null;
  }

  private computeUpgradePriceCents(
    currentActive: any | null,
    targetPlan: VipPlanDefinition,
    now: Date = new Date(),
  ): number {
    if (!currentActive || !isSubscriptionActive(currentActive, now)) {
      return targetPlan.priceCents;
    }
    const endRaw = currentActive.expiresAt ?? currentActive.currentPeriodEnd;
    if (!endRaw) return targetPlan.priceCents;
    const remainingMs = Math.max(0, new Date(endRaw).getTime() - now.getTime());
    const cycleMs = (currentActive.billingCycleDays || VIP_BILLING_CYCLE_DAYS) * DAY_MS;
    const ratio = Math.min(1, remainingMs / cycleMs);
    const unusedCredit = Math.round(currentActive.priceCents * ratio);
    // Charge at least $0.50 (Stripe minimum) for a verified upgrade checkout.
    return Math.max(50, targetPlan.priceCents - unusedCredit);
  }

  // ---------------------------------------------------------------------------
  // Page 43 — Plans
  // ---------------------------------------------------------------------------

  async getPlans(userId: string) {
    const now = new Date();
    const { active, pending } = await this.getCurrentAndPending(userId, now);
    const activePlanId = (active?.planId as VipPlanIdValue | undefined) ?? null;
    const methodsPayload = this.gateways.paymentMethods();

    return {
      currency: 'USD',
      billingCycleDays: VIP_BILLING_CYCLE_DAYS,
      note: VIP_STORE_NOTE,
      currentPlanId: activePlanId,
      currentSubscription: active ? shapeVipSubscription(active, { now }) : null,
      pendingSubscription: pending
        ? shapeVipSubscription(pending, { includeCheckoutUrl: true, now })
        : null,
      plans: VIP_PLANS.map((plan) => ({
        ...publicVipPlan(plan),
        isCurrent: plan.id === activePlanId,
        isUpgrade: activePlanId ? canUpgradeTo(activePlanId, plan.id) : false,
        isDowngrade: activePlanId ? plan.tier < planTier(activePlanId) : false,
      })),
      benefits: VIP_BENEFITS.map((b) => ({ ...b })),
      methods: methodsPayload.methods,
    };
  }

  // ---------------------------------------------------------------------------
  // Page 44 — Benefits
  // ---------------------------------------------------------------------------

  async getBenefits(userId: string) {
    const now = new Date();
    const [{ active }, customisation] = await Promise.all([
      this.getCurrentAndPending(userId, now),
      this.getProfileCustomisation(userId),
    ]);
    const activePlanId = (active?.planId as VipPlanIdValue | undefined) ?? null;
    const entitlements = computeEntitlements(activePlanId, customisation);

    return {
      currentPlanId: activePlanId,
      currentPlanName: entitlements.planName,
      badgeLabel: entitlements.badgeLabel,
      entitlements,
      benefits: VIP_BENEFITS.map((benefit) => ({
        ...benefit,
        unlocked: entitlements.unlockedBenefits.includes(benefit.id),
        availability: Object.fromEntries(
          VIP_PLANS.map((plan) => [plan.id, plan.benefits.includes(benefit.id)]),
        ),
        planDetails: {
          BASIC: this.benefitDetailForPlan(benefit.id, 'BASIC'),
          SILVER: this.benefitDetailForPlan(benefit.id, 'SILVER'),
          GOLD: this.benefitDetailForPlan(benefit.id, 'GOLD'),
          PREMIUM: this.benefitDetailForPlan(benefit.id, 'PREMIUM'),
        },
      })),
      customisation: {
        currentTheme: entitlements.profileTheme,
        currentFrame: entitlements.profileFrame,
        themes: VIP_PROFILE_THEMES.map((theme) => ({
          ...theme,
          unlocked: entitlements.allowedThemes.includes(theme.id),
        })),
        frames: VIP_PROFILE_FRAMES.map((frame) => ({
          ...frame,
          unlocked: entitlements.allowedFrames.includes(frame.id),
        })),
      },
      exclusiveGifts: VIP_EXCLUSIVE_GIFT_HIGHLIGHTS.map((gift) => ({
        ...gift,
        unlocked: planTier(activePlanId) >= planTier(gift.minimumPlanId),
      })),
    };
  }

  private benefitDetailForPlan(benefitId: string, planId: VipPlanIdValue): string {
    const plan = VIP_PLANS_BY_ID.get(planId)!;
    if (!plan.benefits.includes(benefitId as any)) return 'Not included';
    switch (benefitId) {
      case 'vip_badge':
        return plan.badgeLabel;
      case 'visibility_boost':
        return `${plan.visibilityBoostMultiplier}× boost`;
      case 'advanced_filters':
        return 'Included';
      case 'profile_customisation':
        return plan.id === 'SILVER'
          ? '2 themes + Silver frame'
          : plan.id === 'GOLD'
            ? 'All themes + Gold frame'
            : 'All themes + Aurora frame';
      case 'exclusive_gifts':
        return plan.id === 'GOLD' ? 'Gold VIP gifts' : 'All VIP gifts';
      case 'daily_matches':
        return plan.dailyMatchLimit === null ? 'Unlimited' : `${plan.dailyMatchLimit}/day`;
      default:
        return 'Included';
    }
  }

  // ---------------------------------------------------------------------------
  // Page 45 — Subscription Management
  // ---------------------------------------------------------------------------

  async getEntitlements(userId: string) {
    const [{ active }, customisation] = await Promise.all([
      this.getCurrentAndPending(userId),
      this.getProfileCustomisation(userId),
    ]);
    return computeEntitlements((active?.planId as VipPlanIdValue | undefined) ?? null, customisation);
  }

  async getSubscription(userId: string) {
    const now = new Date();
    const [{ active, pending, latest }, customisation, recentPayments, totalPayments] =
      await Promise.all([
        this.getCurrentAndPending(userId, now),
        this.getProfileCustomisation(userId),
        this.prisma.vipPayment.findMany({
          where: { userId },
          orderBy: { createdAt: 'desc' },
          take: 10,
        }),
        this.prisma.vipPayment.count({ where: { userId } }),
      ]);

    const current = active ?? pending ?? latest ?? null;
    const activePlanId = (active?.planId as VipPlanIdValue | undefined) ?? null;
    const entitlements = computeEntitlements(activePlanId, customisation);
    const upgradeOptions = VIP_PLANS.filter((plan) => canUpgradeTo(activePlanId, plan.id)).map(
      (plan) => {
        const upgradePriceCents = this.computeUpgradePriceCents(active, plan, now);
        return {
          ...publicVipPlan(plan),
          upgradePriceCents,
          upgradePriceLabel: formatUsdPrice(upgradePriceCents),
          prorated: active !== null && upgradePriceCents < plan.priceCents,
        };
      },
    );

    return {
      isVip: active !== null,
      currentPlan: {
        id: activePlanId ?? 'FREE',
        name: entitlements.planName,
        badgeLabel: entitlements.badgeLabel,
        tier: entitlements.tier,
      },
      subscription: current
        ? shapeVipSubscription(current, { includeCheckoutUrl: true, now })
        : null,
      activeSubscription: active ? shapeVipSubscription(active, { now }) : null,
      pendingSubscription: pending
        ? shapeVipSubscription(pending, { includeCheckoutUrl: true, now })
        : null,
      expiryDate: active ? active.expiresAt ?? active.currentPeriodEnd ?? null : null,
      renewalDate:
        active && active.autoRenew !== false && !active.cancelAtPeriodEnd
          ? active.renewalDate ?? active.currentPeriodEnd ?? null
          : null,
      canUpgrade: upgradeOptions.length > 0,
      canCancel: active !== null && !active.cancelAtPeriodEnd,
      canResume: active !== null && active.cancelAtPeriodEnd === true,
      upgradeOptions,
      entitlements,
      paymentHistory: recentPayments.map(shapeVipPayment),
      paymentHistoryTotal: totalPayments,
      methods: this.gateways.paymentMethods().methods,
    };
  }

  async getPaymentHistory(userId: string, query: Record<string, string>) {
    const take = parseTake(query.take, 20);
    const skip = parseSkip(query.skip);
    const rawStatus = (query.status ?? 'ALL').trim().toUpperCase();
    if (!(PAYMENT_STATUSES as readonly string[]).includes(rawStatus)) {
      throw new BadRequestException(`Status must be one of ${PAYMENT_STATUSES.join(', ')}`);
    }
    const where: any = { userId };
    if (rawStatus !== 'ALL') where.status = rawStatus;

    const [items, total] = await Promise.all([
      this.prisma.vipPayment.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        take,
        skip,
      }),
      this.prisma.vipPayment.count({ where }),
    ]);

    return {
      status: rawStatus,
      take,
      skip,
      total,
      hasMore: skip + items.length < total,
      items: items.map(shapeVipPayment),
    };
  }

  // ---------------------------------------------------------------------------
  // Subscribe & Upgrade
  // ---------------------------------------------------------------------------

  async subscribe(userId: string, body: { planId?: unknown; provider?: unknown }) {
    const plan = findVipPlan(body.planId);
    if (!plan) {
      throw new BadRequestException('Select a valid VIP plan: Basic, Silver, Gold or Premium.');
    }
    const provider = String(body.provider ?? 'WEB_GATEWAY').trim().toUpperCase();
    if (provider === 'GOOGLE_PLAY' || provider === 'APP_STORE') {
      throw new BadRequestException(
        'Store subscriptions must be verified via /api/vip/purchases/google-play or /api/vip/purchases/app-store.',
      );
    }
    if (provider !== 'WEB_GATEWAY') {
      throw new BadRequestException('Unsupported payment provider.');
    }

    const { active } = await this.getCurrentAndPending(userId);
    if (active) {
      if (active.planId === plan.id) {
        throw new ConflictException(`You are already subscribed to ${plan.name}.`);
      }
      if (canUpgradeTo(active.planId as VipPlanIdValue, plan.id)) {
        throw new BadRequestException(
          `Use upgrade to move from ${active.planName} to ${plan.name}.`,
        );
      }
      throw new BadRequestException(
        `You already have a higher active plan (${active.planName}). Cancel it before switching to ${plan.name}.`,
      );
    }

    return this.createStripeVipOrder(userId, plan, {
      kind: 'SUBSCRIPTION',
      amountCents: plan.priceCents,
    });
  }

  async upgradeSubscription(userId: string, body: { planId?: unknown; provider?: unknown }) {
    const plan = findVipPlan(body.planId);
    if (!plan) {
      throw new BadRequestException('Select a valid VIP plan to upgrade to.');
    }
    const provider = String(body.provider ?? 'WEB_GATEWAY').trim().toUpperCase();
    if (provider === 'GOOGLE_PLAY' || provider === 'APP_STORE') {
      throw new BadRequestException(
        'Store subscription upgrades must be verified via the store endpoints.',
      );
    }
    if (provider !== 'WEB_GATEWAY') {
      throw new BadRequestException('Unsupported payment provider.');
    }

    const now = new Date();
    const { active } = await this.getCurrentAndPending(userId, now);
    if (active && !canUpgradeTo(active.planId as VipPlanIdValue, plan.id)) {
      throw new BadRequestException(
        `You can only upgrade to a tier higher than ${active.planName}.`,
      );
    }

    const amountCents = this.computeUpgradePriceCents(active, plan, now);
    return this.createStripeVipOrder(userId, plan, {
      kind: active ? 'UPGRADE' : 'SUBSCRIPTION',
      amountCents,
      replacesSubscriptionId: active?.id ?? null,
    });
  }

  private async createStripeVipOrder(
    userId: string,
    plan: VipPlanDefinition,
    opts: { kind: 'SUBSCRIPTION' | 'UPGRADE'; amountCents: number; replacesSubscriptionId?: string | null },
  ) {
    // Fail honestly with 503 BEFORE persisting any pending rows.
    this.gateways.assertStripeReady();

    const now = new Date();
    const subRef = createVipReference('VIP', now);
    const payRef = createVipReference('VIPP', now);

    const created = await this.prisma.$transaction(async (tx) => {
      const subscription = await tx.vipSubscription.create({
        data: {
          userId,
          planId: plan.id,
          planName: plan.name,
          priceCents: plan.priceCents,
          currency: plan.currency,
          billingCycleDays: plan.billingCycleDays,
          status: 'PENDING',
          provider: 'WEB_GATEWAY',
          reference: subRef,
          autoRenew: true,
          cancelAtPeriodEnd: false,
        },
      });
      const payment = await tx.vipPayment.create({
        data: {
          userId,
          subscriptionId: subscription.id,
          planId: plan.id,
          planName: plan.name,
          kind: opts.kind,
          amountCents: opts.amountCents,
          currency: plan.currency,
          provider: 'WEB_GATEWAY',
          status: 'PENDING',
          reference: payRef,
        },
      });
      return { subscription, payment };
    });

    const baseUrl = webAppBaseUrl();
    let session: { id: string; url: string };
    try {
      session = await this.gateways.createStripeVipCheckoutSession(
        {
          subscriptionId: created.subscription.id,
          paymentId: created.payment.id,
          reference: subRef,
          planId: plan.id,
          planName: plan.name,
          kind: opts.kind,
          amountCents: opts.amountCents,
          currency: plan.currency,
          billingCycleDays: plan.billingCycleDays,
          replacesSubscriptionId: opts.replacesSubscriptionId ?? undefined,
        },
        {
          successUrl: `${baseUrl}/?vip=success&ref=${encodeURIComponent(subRef)}`,
          cancelUrl: `${baseUrl}/?vip=cancel&ref=${encodeURIComponent(subRef)}`,
        },
      );
    } catch (error: any) {
      await this.prisma.$transaction(async (tx) => {
        await tx.vipSubscription.update({
          where: { id: created.subscription.id },
          data: { status: 'FAILED', failureReason: error?.message ?? 'Stripe Checkout failed.' },
        });
        await tx.vipPayment.update({
          where: { id: created.payment.id },
          data: { status: 'FAILED', failureReason: error?.message ?? 'Stripe Checkout failed.' },
        });
      });
      throw error;
    }

    const updatedSub = await this.prisma.vipSubscription.update({
      where: { id: created.subscription.id },
      data: { providerRef: session.id, checkoutUrl: session.url },
    });
    const updatedPayment = await this.prisma.vipPayment.update({
      where: { id: created.payment.id },
      data: { providerRef: session.id },
    });

    return {
      subscription: shapeVipSubscription(updatedSub, { includeCheckoutUrl: true }),
      payment: shapeVipPayment(updatedPayment),
      checkoutUrl: session.url,
    };
  }

  async completeGooglePlaySubscription(userId: string, body: { planId?: unknown; purchaseToken?: unknown }) {
    const plan = findVipPlan(body.planId);
    if (!plan) throw new BadRequestException('Select a valid VIP plan.');
    this.gateways.assertGooglePlayReady();
    // Placeholder guard until Play subscriptionsv2 API verification is wired.
    throw new BadRequestException(
      'Google Play subscription receipt verification requires store console subscription setup.',
    );
  }

  async completeAppStoreSubscription(userId: string, body: { planId?: unknown; transactionId?: unknown }) {
    const plan = findVipPlan(body.planId);
    if (!plan) throw new BadRequestException('Select a valid VIP plan.');
    this.gateways.assertAppleReady();
    throw new BadRequestException(
      'App Store subscription verification requires store console auto-renewable product setup.',
    );
  }

  // ---------------------------------------------------------------------------
  // Cancel & Resume (Page 45)
  // ---------------------------------------------------------------------------

  async cancelSubscription(userId: string, body: { immediate?: unknown } = {}) {
    const now = new Date();
    const { active } = await this.getCurrentAndPending(userId, now);
    if (!active) {
      throw new NotFoundException('You do not have an active VIP subscription.');
    }

    const immediate = body?.immediate === true;
    if (!immediate && active.cancelAtPeriodEnd) {
      return {
        cancelled: true,
        alreadyScheduled: true,
        immediate: false,
        subscription: shapeVipSubscription(active, { now }),
      };
    }

    const updated = await this.prisma.vipSubscription.update({
      where: { id: active.id },
      data: immediate
        ? {
            status: 'CANCELLED',
            autoRenew: false,
            cancelAtPeriodEnd: true,
            renewalDate: null,
            cancelledAt: now,
            expiresAt: now,
          }
        : {
            autoRenew: false,
            cancelAtPeriodEnd: true,
            renewalDate: null,
            cancelledAt: now,
          },
    });

    return {
      cancelled: true,
      alreadyScheduled: false,
      immediate,
      subscription: shapeVipSubscription(updated, { now }),
    };
  }

  async resumeSubscription(userId: string) {
    const now = new Date();
    const { active } = await this.getCurrentAndPending(userId, now);
    if (!active) {
      throw new NotFoundException('You do not have an active VIP subscription to resume.');
    }
    if (!active.cancelAtPeriodEnd) {
      return {
        resumed: false,
        alreadyActive: true,
        subscription: shapeVipSubscription(active, { now }),
      };
    }
    const updated = await this.prisma.vipSubscription.update({
      where: { id: active.id },
      data: {
        autoRenew: true,
        cancelAtPeriodEnd: false,
        cancelledAt: null,
        renewalDate: active.currentPeriodEnd ?? active.expiresAt ?? null,
      },
    });
    return {
      resumed: true,
      alreadyActive: false,
      subscription: shapeVipSubscription(updated, { now }),
    };
  }

  // ---------------------------------------------------------------------------
  // Profile customisation (Page 44 benefit)
  // ---------------------------------------------------------------------------

  async updateCustomisation(
    userId: string,
    body: { profileTheme?: unknown; profileFrame?: unknown },
  ) {
    const { active } = await this.getCurrentAndPending(userId);
    const activePlanId = (active?.planId as VipPlanIdValue | undefined) ?? null;
    const entitlements = computeEntitlements(activePlanId);

    const data: { profileTheme?: string; profileFrame?: string } = {};

    if (body.profileTheme !== undefined) {
      const themeId = String(body.profileTheme).trim().toLowerCase();
      const theme = VIP_PROFILE_THEMES.find((t) => t.id === themeId);
      if (!theme) throw new BadRequestException('Selected profile theme does not exist.');
      if (!entitlements.allowedThemes.includes(theme.id)) {
        throw new ForbiddenException(
          `${theme.label} requires ${theme.minimumPlanId ?? 'VIP'} membership or higher.`,
        );
      }
      data.profileTheme = theme.id;
    }

    if (body.profileFrame !== undefined) {
      const frameId = String(body.profileFrame).trim().toLowerCase();
      const frame = VIP_PROFILE_FRAMES.find((f) => f.id === frameId);
      if (!frame) throw new BadRequestException('Selected profile frame does not exist.');
      if (!entitlements.allowedFrames.includes(frame.id)) {
        throw new ForbiddenException(
          `${frame.label} requires ${frame.minimumPlanId ?? 'VIP'} membership or higher.`,
        );
      }
      data.profileFrame = frame.id;
    }

    if (!Object.keys(data).length) {
      throw new BadRequestException('Provide a profile theme or profile frame to update.');
    }

    const updated = await this.prisma.profile.update({
      where: { userId },
      data,
      select: { profileTheme: true, profileFrame: true },
    });

    return {
      profileTheme: updated.profileTheme ?? 'default',
      profileFrame: updated.profileFrame ?? 'none',
      entitlements: computeEntitlements(activePlanId, updated),
    };
  }

  // ---------------------------------------------------------------------------
  // Signed Stripe webhook handler
  // ---------------------------------------------------------------------------

  async handleStripeWebhook(rawBody: Buffer, signatureHeader: string) {
    const event: StripeEvent = this.gateways.verifyStripeWebhook(rawBody, signatureHeader);
    return this.handleStripeVipEvent(event);
  }

  async handleStripeVipEvent(event: StripeEvent) {
    const obj = event.data.object ?? {};
    const metadata = (obj.metadata ?? {}) as Record<string, any>;
    const subscriptionId = typeof metadata.subscriptionId === 'string' ? metadata.subscriptionId : '';
    const paymentId = typeof metadata.paymentId === 'string' ? metadata.paymentId : '';
    const sessionId = typeof obj.id === 'string' ? obj.id : '';

    if (
      event.type === 'checkout.session.completed' ||
      event.type === 'checkout.session.async_payment_succeeded'
    ) {
      if (obj.payment_status !== 'paid') {
        return { received: true, handled: false, reason: 'Payment status is not paid yet.' };
      }
      const sub = subscriptionId
        ? await this.prisma.vipSubscription.findUnique({ where: { id: subscriptionId } })
        : sessionId
          ? await this.prisma.vipSubscription.findFirst({ where: { providerRef: sessionId } })
          : null;
      if (!sub) return { received: true, handled: false, reason: 'VIP subscription not found.' };
      if (sub.status === 'ACTIVE') {
        return { received: true, handled: true, alreadyProcessed: true, subscriptionId: sub.id };
      }
      const payment = paymentId
        ? await this.prisma.vipPayment.findUnique({ where: { id: paymentId } })
        : await this.prisma.vipPayment.findFirst({ where: { subscriptionId: sub.id } });
      if (
        payment &&
        typeof obj.amount_total === 'number' &&
        obj.amount_total !== payment.amountCents
      ) {
        throw new BadRequestException('Stripe amount does not match VIP payment amount.');
      }
      if (
        payment &&
        typeof obj.currency === 'string' &&
        obj.currency.toLowerCase() !== payment.currency.toLowerCase()
      ) {
        throw new BadRequestException('Stripe currency does not match VIP payment currency.');
      }

      const now = new Date();
      const periodEnd = new Date(now.getTime() + (sub.billingCycleDays || VIP_BILLING_CYCLE_DAYS) * DAY_MS);

      await this.prisma.$transaction(async (tx) => {
        // Supersede any existing active subscription for this user (upgrade flow).
        const existingActive = await tx.vipSubscription.findMany({
          where: { userId: sub.userId, status: 'ACTIVE', id: { not: sub.id } },
        });
        for (const old of existingActive) {
          await tx.vipSubscription.update({
            where: { id: old.id },
            data: {
              status: 'CANCELLED',
              autoRenew: false,
              cancelAtPeriodEnd: true,
              renewalDate: null,
              cancelledAt: now,
              expiresAt: now,
            },
          });
        }
        await tx.vipSubscription.update({
          where: { id: sub.id },
          data: {
            status: 'ACTIVE',
            startedAt: now,
            currentPeriodEnd: periodEnd,
            expiresAt: periodEnd,
            renewalDate: periodEnd,
            autoRenew: true,
            cancelAtPeriodEnd: false,
            failureReason: null,
          },
        });
        if (payment) {
          await tx.vipPayment.update({
            where: { id: payment.id },
            data: {
              status: 'PAID',
              paidAt: now,
              periodStart: now,
              periodEnd,
              failureReason: null,
            },
          });
        }
      });

      return { received: true, handled: true, subscriptionId: sub.id, status: 'ACTIVE' };
    }

    if (event.type === 'checkout.session.async_payment_failed') {
      const sub = subscriptionId
        ? await this.prisma.vipSubscription.findUnique({ where: { id: subscriptionId } })
        : await this.prisma.vipSubscription.findFirst({ where: { providerRef: sessionId } });
      if (!sub || sub.status === 'ACTIVE') {
        return { received: true, handled: false, reason: 'No pending subscription to fail.' };
      }
      await this.prisma.$transaction(async (tx) => {
        await tx.vipSubscription.update({
          where: { id: sub.id },
          data: { status: 'FAILED', failureReason: 'Payment failed at Stripe Checkout.' },
        });
        if (paymentId) {
          await tx.vipPayment.update({
            where: { id: paymentId },
            data: { status: 'FAILED', failureReason: 'Payment failed at Stripe Checkout.' },
          });
        }
      });
      return { received: true, handled: true, subscriptionId: sub.id, status: 'FAILED' };
    }

    if (event.type === 'checkout.session.expired') {
      const sub = subscriptionId
        ? await this.prisma.vipSubscription.findUnique({ where: { id: subscriptionId } })
        : await this.prisma.vipSubscription.findFirst({ where: { providerRef: sessionId } });
      if (!sub || sub.status !== 'PENDING') {
        return { received: true, handled: false, reason: 'No pending subscription to expire.' };
      }
      await this.prisma.$transaction(async (tx) => {
        await tx.vipSubscription.update({
          where: { id: sub.id },
          data: { status: 'CANCELLED', failureReason: 'Checkout session expired.' },
        });
        if (paymentId) {
          await tx.vipPayment.update({
            where: { id: paymentId },
            data: { status: 'CANCELLED', failureReason: 'Checkout session expired.' },
          });
        }
      });
      return { received: true, handled: true, subscriptionId: sub.id, status: 'CANCELLED' };
    }

    if (event.type === 'charge.refunded') {
      const payment = paymentId
        ? await this.prisma.vipPayment.findUnique({ where: { id: paymentId } })
        : subscriptionId
          ? await this.prisma.vipPayment.findFirst({ where: { subscriptionId } })
          : null;
      if (!payment || payment.status === 'REFUNDED') {
        return { received: true, handled: false, reason: 'No paid VIP payment to refund.' };
      }
      if (obj.refunded !== true) {
        return { received: true, handled: false, reason: 'Partial refund ignored.' };
      }
      const now = new Date();
      await this.prisma.$transaction(async (tx) => {
        await tx.vipPayment.update({
          where: { id: payment.id },
          data: { status: 'REFUNDED' },
        });
        await tx.vipSubscription.update({
          where: { id: payment.subscriptionId },
          data: {
            status: 'CANCELLED',
            autoRenew: false,
            cancelAtPeriodEnd: true,
            renewalDate: null,
            cancelledAt: now,
            expiresAt: now,
          },
        });
      });
      return { received: true, handled: true, subscriptionId: payment.subscriptionId, status: 'REFUNDED' };
    }

    return { received: true, handled: false, reason: `Ignored event type ${event.type}.` };
  }
}
