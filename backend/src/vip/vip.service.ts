import {
  BadRequestException,
  Injectable,
  NotFoundException,
  UnauthorizedException,
} from '@nestjs/common';
import { randomBytes } from 'crypto';
import {
  VIP_BENEFITS,
  VIP_CURRENCY,
  VIP_PLANS,
  VIP_PLANS_NOTE,
  VipPaymentKind,
  VipPlan,
  VipPlanId,
  addMonthsUtc,
  basicVipPlan,
  createVipReference,
  findVipPlan,
  publicVipPlan,
} from './vip.constants';
import { PaymentGatewaysService, StripeEvent } from '../wallet/payment-gateways.service';
import { formatUsdPrice } from '../wallet/wallet.constants';
import { PrismaService } from '../prisma/prisma.service';

type EffectiveStatus = 'ACTIVE' | 'CANCELLED';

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

function errorMessage(error: unknown): string {
  const anyError = error as any;
  const response = anyError?.getResponse?.();
  if (typeof response === 'string') return response;
  if (response && typeof response === 'object') {
    if (Array.isArray(response.message)) return response.message.join(', ');
    if (typeof response.message === 'string') return response.message;
  }
  if (typeof anyError?.message === 'string') return anyError.message;
  return 'Unknown error';
}

function isUniqueConstraintError(error: unknown): boolean {
  return !!error && typeof error === 'object' && (error as { code?: unknown }).code === 'P2002';
}

function toIso(value: Date | string | null | undefined): string | null {
  if (!value) return null;
  const date = value instanceof Date ? value : new Date(value);
  return Number.isNaN(date.getTime()) ? null : date.toISOString();
}

function shapeVipPayment(payment: any, options: { includeCheckoutUrl?: boolean } = {}) {
  return {
    id: payment.id,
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
    createdAt: toIso(payment.createdAt),
    updatedAt: toIso(payment.updatedAt),
    paidAt: toIso(payment.paidAt),
    periodStart: toIso(payment.periodStart),
    periodEnd: toIso(payment.periodEnd),
    ...(options.includeCheckoutUrl && payment.status === 'PENDING' && payment.checkoutUrl
      ? { checkoutUrl: payment.checkoutUrl }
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
  // Shared context: current plan, effective subscription and expiry handling
  // ---------------------------------------------------------------------------

  private vipPaymentMethod() {
    const status = this.gateways.providerStatus('WEB_GATEWAY');
    return {
      id: 'web_gateway',
      provider: 'WEB_GATEWAY',
      name: 'Card & wallet checkout',
      configured: status.configured,
      status: status.configured ? 'ready' : 'not_configured',
      reason: status.reason,
      setupHint: status.setupHint,
    };
  }

  private async currentContext(userId: string) {
    const now = new Date();
    let row = await this.prisma.vipSubscription.findUnique({ where: { userId } });

    // Lazily expire a paid membership whose period has ended.
    if (row && row.status !== 'EXPIRED' && new Date(row.expiresAt).getTime() <= now.getTime()) {
      row = await this.prisma.vipSubscription.update({
        where: { id: row.id },
        data: { status: 'EXPIRED', renewalDate: null, cancelAtPeriodEnd: false },
      });
    }

    const storedPlan = row ? findVipPlan(row.planId) : null;
    const paidRow =
      row && row.status !== 'EXPIRED' && new Date(row.expiresAt).getTime() > now.getTime() && storedPlan && storedPlan.priceCents > 0
        ? row
        : null;
    const plan: VipPlan = paidRow ? (storedPlan as VipPlan) : basicVipPlan();
    const isVip = !!paidRow;
    const status: EffectiveStatus =
      paidRow && (paidRow.status === 'CANCELLED' || paidRow.cancelAtPeriodEnd) ? 'CANCELLED' : 'ACTIVE';

    const subscription = paidRow
      ? {
          planId: plan.id,
          planName: plan.name,
          status,
          isVip: true,
          isFree: false,
          startedAt: toIso(paidRow.startedAt),
          expiresAt: toIso(paidRow.expiresAt),
          renewalDate:
            status === 'CANCELLED' ? null : toIso(paidRow.renewalDate ?? paidRow.expiresAt),
          cancelAtPeriodEnd: status === 'CANCELLED',
          cancelledAt: toIso(paidRow.cancelledAt),
          autoRenew: status !== 'CANCELLED',
          daysRemaining: Math.max(
            0,
            Math.ceil((new Date(paidRow.expiresAt).getTime() - now.getTime()) / 86_400_000),
          ),
        }
      : {
          planId: 'basic' as VipPlanId,
          planName: 'Basic',
          status: 'ACTIVE' as EffectiveStatus,
          isVip: false,
          isFree: true,
          startedAt: null as Date | null,
          expiresAt: null as Date | null,
          renewalDate: null as Date | null,
          cancelAtPeriodEnd: false,
          cancelledAt: null as Date | null,
          autoRenew: false,
          daysRemaining: null as number | null,
        };

    const lastExpired =
      row && row.status === 'EXPIRED'
        ? {
            planId: row.planId,
            planName: findVipPlan(row.planId)?.name ?? row.planId,
            expiredAt: toIso(row.expiresAt),
          }
        : null;

    return { row, plan, status, isVip, subscription, lastExpired };
  }

  private async latestPendingPayment(userId: string) {
    const pending = await this.prisma.vipPayment.findFirst({
      where: { userId, status: 'PENDING' },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
    });
    return pending ? shapeVipPayment(pending, { includeCheckoutUrl: true }) : null;
  }

  private subscriptionPayload(ctx: Awaited<ReturnType<VipService['currentContext']>>) {
    return {
      currentPlan: publicVipPlan(ctx.plan),
      subscription: ctx.subscription,
      isVip: ctx.isVip,
      lastExpired: ctx.lastExpired,
    };
  }

  // ---------------------------------------------------------------------------
  // Page 43: VIP Membership plans
  // ---------------------------------------------------------------------------

  async plansOverview(userId: string) {
    const ctx = await this.currentContext(userId);
    return {
      plans: VIP_PLANS.map((plan) => ({
        ...publicVipPlan(plan),
        current: plan.id === ctx.plan.id,
      })),
      benefits: VIP_BENEFITS.map((benefit) => ({
        ...benefit,
        availableInPlanIds: VIP_PLANS.filter((plan) => plan.benefitKeys.includes(benefit.key)).map(
          (plan) => plan.id,
        ),
      })),
      currentPlanId: ctx.plan.id,
      currency: VIP_CURRENCY,
      note: VIP_PLANS_NOTE,
      paymentMethod: this.vipPaymentMethod(),
      pendingPayment: await this.latestPendingPayment(userId),
      ...this.subscriptionPayload(ctx),
    };
  }

  // ---------------------------------------------------------------------------
  // Page 44: VIP Benefits
  // ---------------------------------------------------------------------------

  async benefitsOverview(userId: string) {
    const ctx = await this.currentContext(userId);
    const pendingPayment = await this.latestPendingPayment(userId);
    return {
      benefits: VIP_BENEFITS.map((benefit) => {
        const availableIn = VIP_PLANS.filter((plan) => plan.benefitKeys.includes(benefit.key));
        return {
          ...benefit,
          availableIn: availableIn.map((plan) => ({ id: plan.id, name: plan.name })),
          availableInPlanIds: availableIn.map((plan) => plan.id),
          includedInCurrentPlan: ctx.plan.benefitKeys.includes(benefit.key),
        };
      }),
      plans: VIP_PLANS.map((plan) => ({
        id: plan.id,
        name: plan.name,
        priceLabel: plan.priceLabel,
        priceCaption: plan.priceCaption,
        benefitKeys: [...plan.benefitKeys],
        current: plan.id === ctx.plan.id,
      })),
      currentPlanId: ctx.plan.id,
      note: VIP_PLANS_NOTE,
      pendingPayment,
      ...this.subscriptionPayload(ctx),
    };
  }

  // ---------------------------------------------------------------------------
  // Page 45: Subscription Management
  // ---------------------------------------------------------------------------

  async subscriptionManagement(userId: string) {
    const ctx = await this.currentContext(userId);
    const payments = await this.prisma.vipPayment.findMany({
      where: { userId },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 20,
    });
    const total = await this.prisma.vipPayment.count({ where: { userId } });
    const upgradeOptions = VIP_PLANS.filter((plan) => plan.rank > ctx.plan.rank).map((plan) => ({
      ...publicVipPlan(plan),
      action: ctx.plan.id === 'basic' ? 'subscribe' : 'upgrade',
    }));
    const pendingRow = payments.find((payment) => payment.status === 'PENDING');
    return {
      ...this.subscriptionPayload(ctx),
      pendingPayment: pendingRow
        ? shapeVipPayment(pendingRow, { includeCheckoutUrl: true })
        : null,
      canUpgrade: upgradeOptions.length > 0,
      upgradeAction: ctx.plan.id === 'basic' ? 'subscribe' : 'upgrade',
      upgradeOptions,
      canCancel: ctx.isVip && ctx.status === 'ACTIVE',
      paymentMethod: this.vipPaymentMethod(),
      paymentHistory: payments.map((payment) =>
        shapeVipPayment(payment, { includeCheckoutUrl: true }),
      ),
      paymentHistoryTotal: total,
      note: VIP_PLANS_NOTE,
    };
  }

  async paymentHistory(userId: string, query: { take?: unknown; skip?: unknown }) {
    const take = parseTake(query?.take);
    const skip = parseSkip(query?.skip);
    const [rows, total] = await Promise.all([
      this.prisma.vipPayment.findMany({
        where: { userId },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take,
        skip,
      }),
      this.prisma.vipPayment.count({ where: { userId } }),
    ]);
    return {
      items: rows.map((payment) => shapeVipPayment(payment, { includeCheckoutUrl: true })),
      total,
      take,
      skip,
      hasMore: skip + rows.length < total,
    };
  }

  async getPayment(userId: string, idOrReference: string) {
    const key = typeof idOrReference === 'string' ? idOrReference.trim() : '';
    if (!key) throw new BadRequestException('VIP payment id is required');
    const payment = await this.prisma.vipPayment.findFirst({
      where: { userId, OR: [{ id: key }, { reference: key }] },
    });
    if (!payment) throw new NotFoundException('VIP payment not found');
    const ctx = await this.currentContext(userId);
    return {
      payment: shapeVipPayment(payment, { includeCheckoutUrl: true }),
      ...this.subscriptionPayload(ctx),
    };
  }

  // ---------------------------------------------------------------------------
  // Subscribe / upgrade / cancel (real Stripe Checkout, never fake)
  // ---------------------------------------------------------------------------

  private requirePaidPlan(planId: unknown): VipPlan {
    const plan = findVipPlan(planId);
    if (!plan) throw new BadRequestException('Unknown VIP plan');
    if (plan.priceCents <= 0) {
      throw new BadRequestException('The Basic plan is free and is the default membership.');
    }
    return plan;
  }

  private requireWebProvider(provider: unknown) {
    const normalized = typeof provider === 'string' ? provider.trim().toUpperCase() : '';
    if (normalized && normalized !== 'WEB_GATEWAY') {
      throw new BadRequestException(
        'VIP subscriptions are currently purchased through web card checkout (WEB_GATEWAY).',
      );
    }
  }

  private async startCheckout(
    userId: string,
    plan: VipPlan,
    kind: VipPaymentKind,
    existingSubscriptionId: string | null,
  ) {
    // Fail fast with a real 503 before creating a payment row when Stripe is unconfigured.
    this.gateways.assertStripeReady();
    const now = new Date();
    const reference = createVipReference(now, randomBytes(4).toString('hex'));
    let payment = await this.prisma.vipPayment.create({
      data: {
        userId,
        subscriptionId: existingSubscriptionId,
        planId: plan.id,
        planName: plan.name,
        kind,
        amountCents: plan.priceCents,
        currency: plan.currency,
        provider: 'WEB_GATEWAY',
        status: 'PENDING',
        reference,
      },
    });
    try {
      const webBase = (process.env.WEB_APP_URL?.trim() || 'http://localhost:8080').replace(/\/+$/, '');
      const session = await this.gateways.createStripeSubscriptionCheckoutSession(
        {
          id: payment.id,
          reference,
          planId: plan.id,
          planName: plan.name,
          priceCents: plan.priceCents,
          currency: plan.currency,
        },
        {
          successUrl: `${webBase}/?vip_checkout=success&payment=${encodeURIComponent(reference)}`,
          cancelUrl: `${webBase}/?vip_checkout=cancelled&payment=${encodeURIComponent(reference)}`,
        },
      );
      payment = await this.prisma.vipPayment.update({
        where: { id: payment.id },
        data: { providerRef: session.id, checkoutUrl: session.url },
      });
      return {
        payment: shapeVipPayment(payment, { includeCheckoutUrl: true }),
        checkoutUrl: session.url,
        planId: plan.id,
        kind,
      };
    } catch (error) {
      await this.prisma.vipPayment
        .update({
          where: { id: payment.id },
          data: { status: 'FAILED', failureReason: errorMessage(error).slice(0, 500) },
        })
        .catch(() => undefined);
      throw error;
    }
  }

  async subscribe(userId: string, body: any) {
    const plan = this.requirePaidPlan(body?.planId);
    this.requireWebProvider(body?.provider);
    const ctx = await this.currentContext(userId);
    // A cancelled membership keeps its benefits until expiry; once cancelled,
    // the member may start a fresh subscription at any paid plan.
    if (ctx.isVip && ctx.status === 'ACTIVE') {
      throw new BadRequestException(
        `You already have an active ${ctx.plan.name} membership. Use upgrade to move to a higher plan.`,
      );
    }
    return this.startCheckout(userId, plan, 'NEW', ctx.row?.id ?? null);
  }

  async upgrade(userId: string, body: any) {
    const plan = this.requirePaidPlan(body?.planId);
    this.requireWebProvider(body?.provider);
    const ctx = await this.currentContext(userId);
    if (!ctx.isVip || !ctx.row) {
      throw new BadRequestException(
        'Choose a VIP plan to subscribe first. Upgrades are only available while a paid membership is active.',
      );
    }
    if (plan.rank === ctx.plan.rank) {
      throw new BadRequestException(`You are already on the ${ctx.plan.name} plan.`);
    }
    if (plan.rank < ctx.plan.rank) {
      throw new BadRequestException(
        `Choose a higher plan to upgrade. Downgrades are not supported; your ${ctx.plan.name} membership stays active until it expires.`,
      );
    }
    return this.startCheckout(userId, plan, 'UPGRADE', ctx.row.id);
  }

  async cancel(userId: string) {
    const ctx = await this.currentContext(userId);
    if (!ctx.isVip || !ctx.row) {
      throw new BadRequestException(
        'You are on the Basic plan. There is no paid membership to cancel.',
      );
    }
    if (ctx.status === 'CANCELLED') {
      const management = await this.subscriptionManagement(userId);
      return { cancelled: true, alreadyCancelled: true, ...management };
    }
    // Stop billing at Stripe first so the local state never claims a cancelled
    // renewal while Stripe would still charge the member.
    if (ctx.row.stripeSubscriptionId) {
      await this.gateways.setStripeSubscriptionCancelAtPeriodEnd(ctx.row.stripeSubscriptionId);
    }
    const now = new Date();
    await this.prisma.vipSubscription.update({
      where: { id: ctx.row.id },
      data: {
        status: 'CANCELLED',
        cancelAtPeriodEnd: true,
        cancelledAt: now,
        renewalDate: null,
      },
    });
    const management = await this.subscriptionManagement(userId);
    return { cancelled: true, alreadyCancelled: false, ...management };
  }

  // ---------------------------------------------------------------------------
  // Stripe webhook fulfillment (signed; the only path that activates a plan)
  // ---------------------------------------------------------------------------

  private async findStripePayment(object: Record<string, any>): Promise<any | null> {
    const paymentId =
      typeof object?.metadata?.vipPaymentId === 'string'
        ? object.metadata.vipPaymentId.trim()
        : '';
    if (paymentId) {
      const byId = await this.prisma.vipPayment.findUnique({ where: { id: paymentId } });
      if (byId) return byId;
    }
    const reference =
      typeof object?.metadata?.reference === 'string'
        ? object.metadata.reference.trim()
        : typeof object?.client_reference_id === 'string'
          ? object.client_reference_id.trim()
          : '';
    if (reference) {
      const byReference = await this.prisma.vipPayment.findFirst({ where: { reference } });
      if (byReference) return byReference;
    }
    if (typeof object?.id === 'string' && object.id.startsWith('cs_')) {
      return this.prisma.vipPayment.findUnique({ where: { providerRef: object.id } });
    }
    return null;
  }

  private async markVipPaymentPaid(paymentId: string, session: Record<string, any>) {
    let cancelOldStripeSubscriptionId = '';
    try {
      const result = await this.prisma.$transaction(async (tx: any) => {
        const payment = await tx.vipPayment.findUnique({ where: { id: paymentId } });
        if (!payment) throw new NotFoundException('VIP payment not found');
        if (payment.status === 'PAID') {
          return {
            alreadyProcessed: true,
            paymentId: payment.id,
            reference: payment.reference,
            status: payment.status,
            planId: payment.planId,
            subscription: null as any,
            cancelOldStripeSubscriptionId: '',
          };
        }
        const plan = findVipPlan(payment.planId);
        if (!plan || plan.priceCents <= 0) {
          throw new BadRequestException('VIP payment references an unknown plan.');
        }
        const now = new Date();
        const periodStart = now;
        const periodEnd = addMonthsUtc(now, 1);
        const existing = await tx.vipSubscription.findUnique({
          where: { userId: payment.userId },
        });
        const incomingStripeSubscriptionId =
          typeof session?.subscription === 'string' && session.subscription.trim()
            ? session.subscription.trim()
            : existing?.stripeSubscriptionId ?? null;
        const incomingCustomerId =
          typeof session?.customer === 'string' && session.customer.trim()
            ? session.customer.trim()
            : existing?.stripeCustomerId ?? null;
        const cancelOld =
          existing?.stripeSubscriptionId &&
          incomingStripeSubscriptionId &&
          existing.stripeSubscriptionId !== incomingStripeSubscriptionId
            ? existing.stripeSubscriptionId
            : '';
        const subscription = existing
          ? await tx.vipSubscription.update({
              where: { id: existing.id },
              data: {
                planId: plan.id,
                status: 'ACTIVE',
                startedAt:
                  existing.status === 'EXPIRED' || existing.planId !== plan.id
                    ? now
                    : existing.startedAt,
                currentPeriodStart: periodStart,
                expiresAt: periodEnd,
                renewalDate: periodEnd,
                cancelAtPeriodEnd: false,
                cancelledAt: null,
                stripeSubscriptionId: incomingStripeSubscriptionId,
                stripeCustomerId: incomingCustomerId,
              },
            })
          : await tx.vipSubscription.create({
              data: {
                userId: payment.userId,
                planId: plan.id,
                status: 'ACTIVE',
                startedAt: now,
                currentPeriodStart: periodStart,
                expiresAt: periodEnd,
                renewalDate: periodEnd,
                cancelAtPeriodEnd: false,
                stripeSubscriptionId: incomingStripeSubscriptionId,
                stripeCustomerId: incomingCustomerId,
              },
            });
        const updated = await tx.vipPayment.update({
          where: { id: payment.id },
          data: {
            status: 'PAID',
            paidAt: now,
            failureReason: null,
            subscriptionId: subscription.id,
            periodStart,
            periodEnd,
          },
        });
        return {
          alreadyProcessed: false,
          paymentId: updated.id,
          reference: updated.reference,
          status: updated.status,
          planId: plan.id,
          subscription,
          cancelOldStripeSubscriptionId: cancelOld,
        };
      });
      cancelOldStripeSubscriptionId = result.cancelOldStripeSubscriptionId;
      const { cancelOldStripeSubscriptionId: _ignored, ...publicResult } = result;
      if (cancelOldStripeSubscriptionId) {
        // The new plan is already active; cancelling the replaced subscription
        // is best-effort and must not roll back a verified payment.
        await this.gateways
          .cancelStripeSubscriptionImmediately(cancelOldStripeSubscriptionId)
          .catch(() => undefined);
      }
      return publicResult;
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        const payment = await this.prisma.vipPayment.findUnique({ where: { id: paymentId } });
        return {
          alreadyProcessed: true,
          paymentId,
          reference: payment?.reference ?? null,
          status: payment?.status ?? 'PAID',
          planId: payment?.planId ?? null,
          subscription: null,
        };
      }
      throw error;
    }
  }

  private async deactivateVipPayment(
    payment: any,
    status: 'FAILED' | 'CANCELLED',
    reason: string,
  ) {
    if (payment.status !== 'PENDING') {
      return {
        handled: true,
        alreadyProcessed: true,
        paymentId: payment.id,
        reference: payment.reference,
        status: payment.status,
      };
    }
    const updated = await this.prisma.vipPayment.update({
      where: { id: payment.id },
      data: { status, failureReason: reason },
    });
    return {
      handled: true,
      alreadyProcessed: false,
      paymentId: updated.id,
      reference: updated.reference,
      status: updated.status,
    };
  }

  private invoiceSubscriptionId(object: Record<string, any>): string {
    if (typeof object?.subscription === 'string' && object.subscription.trim()) {
      return object.subscription.trim();
    }
    const parentSub = object?.parent?.subscription_details?.subscription;
    if (typeof parentSub === 'string' && parentSub.trim()) return parentSub.trim();
    const legacySub = object?.subscription_details?.subscription;
    if (typeof legacySub === 'string' && legacySub.trim()) return legacySub.trim();
    return '';
  }

  private async handleInvoicePaid(event: StripeEvent) {
    const object = event.data?.object ?? {};
    const base = { received: true, eventId: event.id ?? null, type: event.type };
    const stripeSubscriptionId = this.invoiceSubscriptionId(object);
    const invoiceId =
      typeof object?.id === 'string' && object.id.trim()
        ? object.id.trim()
        : typeof event.id === 'string'
          ? event.id.trim()
          : '';
    if (!stripeSubscriptionId) {
      return { ...base, handled: false, reason: 'Invoice is not linked to a subscription.' };
    }
    const subscription = await this.prisma.vipSubscription.findUnique({
      where: { stripeSubscriptionId },
    });
    if (!subscription) {
      return { ...base, handled: false, reason: 'Unknown VIP subscription.' };
    }
    if (subscription.status === 'CANCELLED' || subscription.cancelAtPeriodEnd) {
      return { ...base, handled: false, reason: 'Subscription is cancelled at period end.' };
    }
    const providerRef = `invoice:${invoiceId || `${subscription.id}:${Date.now()}`}`;
    const existing = await this.prisma.vipPayment.findUnique({ where: { providerRef } });
    if (existing) {
      return {
        ...base,
        handled: true,
        alreadyProcessed: true,
        paymentId: existing.id,
        reference: existing.reference,
        status: existing.status,
        kind: 'RENEWAL',
      };
    }
    const plan = findVipPlan(subscription.planId);
    if (!plan || plan.priceCents <= 0) {
      return { ...base, handled: false, reason: 'Subscription references an unknown plan.' };
    }
    try {
      const result = await this.prisma.$transaction(async (tx: any) => {
        const fresh = await tx.vipSubscription.findUnique({ where: { id: subscription.id } });
        if (!fresh) throw new NotFoundException('VIP subscription not found');
        if (fresh.status === 'CANCELLED' || fresh.cancelAtPeriodEnd) return null;
        const now = new Date();
        const baseDate = new Date(fresh.expiresAt).getTime() > now.getTime() ? new Date(fresh.expiresAt) : now;
        const periodStart = baseDate;
        const periodEnd = addMonthsUtc(baseDate, 1);
        const amountCents =
          typeof object?.amount_paid === 'number' && object.amount_paid > 0
            ? Math.round(object.amount_paid)
            : plan.priceCents;
        const currency =
          typeof object?.currency === 'string' && object.currency.trim()
            ? object.currency.trim().toUpperCase()
            : plan.currency;
        const payment = await tx.vipPayment.create({
          data: {
            userId: fresh.userId,
            subscriptionId: fresh.id,
            planId: plan.id,
            planName: plan.name,
            kind: 'RENEWAL',
            amountCents,
            currency,
            provider: 'WEB_GATEWAY',
            status: 'PAID',
            reference: createVipReference(now, randomBytes(4).toString('hex')),
            providerRef,
            periodStart,
            periodEnd,
            paidAt: now,
          },
        });
        await tx.vipSubscription.update({
          where: { id: fresh.id },
          data: {
            status: 'ACTIVE',
            currentPeriodStart: periodStart,
            expiresAt: periodEnd,
            renewalDate: periodEnd,
            cancelAtPeriodEnd: false,
            cancelledAt: null,
          },
        });
        return {
          alreadyProcessed: false,
          paymentId: payment.id,
          reference: payment.reference,
          status: payment.status,
          kind: 'RENEWAL',
          planId: plan.id,
          periodStart,
          periodEnd,
        };
      });
      if (!result) {
        return { ...base, handled: false, reason: 'Subscription is cancelled at period end.' };
      }
      return { ...base, handled: true, ...result };
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        const duplicate = await this.prisma.vipPayment.findUnique({ where: { providerRef } });
        return {
          ...base,
          handled: true,
          alreadyProcessed: true,
          paymentId: duplicate?.id ?? null,
          reference: duplicate?.reference ?? null,
          status: duplicate?.status ?? 'PAID',
          kind: 'RENEWAL',
        };
      }
      throw error;
    }
  }

  private async handleSubscriptionDeleted(event: StripeEvent) {
    const object = event.data?.object ?? {};
    const base = { received: true, eventId: event.id ?? null, type: event.type };
    const stripeSubscriptionId =
      typeof object?.id === 'string' && object.id.trim() ? object.id.trim() : '';
    if (!stripeSubscriptionId) {
      return { ...base, handled: false, reason: 'Subscription id is missing.' };
    }
    const subscription = await this.prisma.vipSubscription.findUnique({
      where: { stripeSubscriptionId },
    });
    if (!subscription) {
      return { ...base, handled: false, reason: 'Unknown VIP subscription.' };
    }
    if (subscription.status === 'EXPIRED') {
      return {
        ...base,
        handled: true,
        alreadyProcessed: true,
        subscriptionId: subscription.id,
        status: 'EXPIRED',
      };
    }
    const now = new Date();
    await this.prisma.vipSubscription.update({
      where: { id: subscription.id },
      data: {
        status: 'EXPIRED',
        expiresAt: new Date(subscription.expiresAt) > now ? now : subscription.expiresAt,
        renewalDate: null,
        cancelAtPeriodEnd: false,
      },
    });
    return {
      ...base,
      handled: true,
      alreadyProcessed: false,
      subscriptionId: subscription.id,
      status: 'EXPIRED',
    };
  }

  async handleStripeWebhook(rawBody: Buffer, signature: string) {
    if (!signature || !signature.trim()) {
      throw new UnauthorizedException('Missing Stripe-Signature header');
    }
    const event: StripeEvent = this.gateways.verifyStripeWebhook(rawBody, signature);
    const base = { received: true, eventId: event.id ?? null, type: event.type };
    const object = event.data?.object ?? {};

    if (
      event.type === 'checkout.session.completed' ||
      event.type === 'checkout.session.async_payment_succeeded'
    ) {
      if (object.payment_status !== 'paid') {
        return { ...base, handled: false, reason: 'Checkout session is not paid yet.' };
      }
      const payment = await this.findStripePayment(object);
      if (!payment) return { ...base, handled: false, reason: 'Unknown VIP payment.' };
      if (payment.provider !== 'WEB_GATEWAY') {
        throw new BadRequestException('Stripe session does not belong to a web VIP payment.');
      }
      if (typeof object.amount_total === 'number' && object.amount_total !== payment.amountCents) {
        throw new BadRequestException('Stripe amount does not match the VIP plan price.');
      }
      if (
        typeof object.currency === 'string' &&
        object.currency.toLowerCase() !== String(payment.currency).toLowerCase()
      ) {
        throw new BadRequestException('Stripe currency does not match the VIP plan currency.');
      }
      const result = await this.markVipPaymentPaid(payment.id, object);
      return { ...base, handled: true, ...result };
    }

    if (event.type === 'checkout.session.async_payment_failed') {
      const payment = await this.findStripePayment(object);
      if (!payment) return { ...base, handled: false, reason: 'Unknown VIP payment.' };
      const result = await this.deactivateVipPayment(
        payment,
        'FAILED',
        'Stripe reported that the payment failed.',
      );
      return { ...base, ...result };
    }

    if (event.type === 'checkout.session.expired') {
      const payment = await this.findStripePayment(object);
      if (!payment) return { ...base, handled: false, reason: 'Unknown VIP payment.' };
      const result = await this.deactivateVipPayment(
        payment,
        'CANCELLED',
        'Stripe Checkout session expired before payment.',
      );
      return { ...base, ...result };
    }

    if (event.type === 'invoice.paid') {
      return this.handleInvoicePaid(event);
    }

    if (event.type === 'customer.subscription.deleted') {
      return this.handleSubscriptionDeleted(event);
    }

    return { ...base, handled: false, reason: 'Event type is not handled.' };
  }
}
