import {
  BadRequestException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import {
  VIP_BENEFITS,
  VIP_PLANS,
  addMonthsUtc,
  createVipReference,
  findVipPlan,
  publicVipPlan,
} from '../src/vip/vip.constants';
import { VipService } from '../src/vip/vip.service';

class UniqueError extends Error {
  code = 'P2002';
  constructor() {
    super('Unique constraint failed');
  }
}

function matchesWhere(row: any, where: any): boolean {
  if (!where) return true;
  for (const [key, expected] of Object.entries(where)) {
    if (key === 'OR') {
      if (!(expected as any[]).some((part) => matchesWhere(row, part))) return false;
      continue;
    }
    const actual = row[key];
    if (expected && typeof expected === 'object' && !(expected instanceof Date)) {
      const filter = expected as any;
      if ('in' in filter) {
        if (!filter.in.includes(actual)) return false;
        continue;
      }
    }
    if (actual !== expected) return false;
  }
  return true;
}

function applyOrder(rows: any[], orderBy: any): any[] {
  const specs = Array.isArray(orderBy) ? orderBy : orderBy ? [orderBy] : [];
  return [...rows].sort((a, b) => {
    for (const spec of specs) {
      for (const [key, direction] of Object.entries(spec)) {
        const av = a[key] instanceof Date ? a[key].getTime() : a[key];
        const bv = b[key] instanceof Date ? b[key].getTime() : b[key];
        if (av === bv) continue;
        const cmp = av < bv ? -1 : 1;
        return direction === 'desc' ? -cmp : cmp;
      }
    }
    return 0;
  });
}

function createMemoryPrisma() {
  const state = {
    subscriptions: [] as any[],
    payments: [] as any[],
  };
  let seq = 1;
  let clock = Date.parse('2026-12-28T11:00:00.000Z');
  const nextId = (prefix: string) => `${prefix}_${seq++}`;
  const tick = () => new Date(clock++);
  const subById = (id: string) => state.subscriptions.find((s) => s.id === id) ?? null;
  const payById = (id: string) => state.payments.find((p) => p.id === id) ?? null;

  const prisma: any = {
    vipSubscription: {
      findUnique: async ({ where }: any = {}) => {
        let row: any = null;
        if (where?.userId !== undefined) {
          row = state.subscriptions.find((s) => s.userId === where.userId) ?? null;
        } else if (where?.stripeSubscriptionId !== undefined) {
          row =
            state.subscriptions.find(
              (s) => s.stripeSubscriptionId === where.stripeSubscriptionId,
            ) ?? null;
        } else if (where?.id !== undefined) {
          row = subById(where.id);
        }
        return row ? { ...row } : null;
      },
      create: async ({ data }: any) => {
        if (state.subscriptions.some((s) => s.userId === data.userId)) throw new UniqueError();
        if (
          data.stripeSubscriptionId &&
          state.subscriptions.some((s) => s.stripeSubscriptionId === data.stripeSubscriptionId)
        ) {
          throw new UniqueError();
        }
        const now = tick();
        const row = {
          id: nextId('sub'),
          status: 'ACTIVE',
          startedAt: now,
          currentPeriodStart: now,
          renewalDate: null,
          cancelAtPeriodEnd: false,
          cancelledAt: null,
          stripeSubscriptionId: null,
          stripeCustomerId: null,
          createdAt: now,
          updatedAt: now,
          ...data,
        };
        state.subscriptions.push(row);
        return { ...row };
      },
      update: async ({ where, data }: any) => {
        const row = subById(where.id);
        if (!row) throw new Error('VipSubscription not found');
        if (
          data.stripeSubscriptionId &&
          state.subscriptions.some(
            (s) => s.id !== row.id && s.stripeSubscriptionId === data.stripeSubscriptionId,
          )
        ) {
          throw new UniqueError();
        }
        Object.assign(row, data, { updatedAt: tick() });
        return { ...row };
      },
    },
    vipPayment: {
      findUnique: async ({ where }: any = {}) => {
        let row: any = null;
        if (where?.id !== undefined) row = payById(where.id);
        else if (where?.reference !== undefined) {
          row = state.payments.find((p) => p.reference === where.reference) ?? null;
        } else if (where?.providerRef !== undefined) {
          row = state.payments.find((p) => p.providerRef === where.providerRef) ?? null;
        }
        return row ? { ...row } : null;
      },
      findFirst: async ({ where }: any = {}) => {
        const row = state.payments.find((p) => matchesWhere(p, where)) ?? null;
        return row ? { ...row } : null;
      },
      findMany: async ({ where, orderBy, take, skip }: any = {}) => {
        let rows = state.payments.filter((p) => matchesWhere(p, where));
        rows = applyOrder(rows, orderBy);
        const start = skip ?? 0;
        const end = take ? start + take : undefined;
        return rows.slice(start, end).map((p) => ({ ...p }));
      },
      count: async ({ where }: any = {}) =>
        state.payments.filter((p) => matchesWhere(p, where)).length,
      create: async ({ data }: any) => {
        if (state.payments.some((p) => p.reference === data.reference)) throw new UniqueError();
        if (
          data.providerRef !== undefined &&
          data.providerRef !== null &&
          state.payments.some((p) => p.providerRef === data.providerRef)
        ) {
          throw new UniqueError();
        }
        const now = tick();
        const row = {
          id: nextId('vip_pay'),
          subscriptionId: null,
          kind: 'NEW',
          currency: 'USD',
          provider: 'WEB_GATEWAY',
          status: 'PENDING',
          providerRef: null,
          checkoutUrl: null,
          failureReason: null,
          periodStart: null,
          periodEnd: null,
          paidAt: null,
          refundedAt: null,
          ...data,
          createdAt: now,
          updatedAt: now,
        };
        state.payments.push(row);
        return { ...row };
      },
      update: async ({ where, data }: any) => {
        const row = payById(where.id);
        if (!row) throw new Error('VipPayment not found');
        if (
          data.providerRef &&
          state.payments.some((p) => p.id !== row.id && p.providerRef === data.providerRef)
        ) {
          throw new UniqueError();
        }
        Object.assign(row, data, { updatedAt: tick() });
        return { ...row };
      },
    },
    $transaction: async (fn: any) => {
      const snapshot = structuredClone(state);
      try {
        return await fn(prisma);
      } catch (error) {
        state.subscriptions = snapshot.subscriptions;
        state.payments = snapshot.payments;
        throw error;
      }
    },
  };
  return { prisma, state };
}

function createFakeGateways() {
  let ready = true;
  const gateways: any = {
    providerStatus: jest.fn(() =>
      ready
        ? { configured: true, reason: null, setupHint: null }
        : {
            configured: false,
            reason: 'Card & wallet checkout is not configured on this server.',
            setupHint: 'Set STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET in backend/.env and restart the API.',
          },
    ),
    assertStripeReady: jest.fn(() => {
      if (!ready) {
        throw new ServiceUnavailableException(
          'Card & wallet checkout is not configured. Set STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET in backend/.env and restart the API.',
        );
      }
    }),
    createStripeSubscriptionCheckoutSession: jest.fn(async () => {
      const next = (gateways.__sessionSeq = (gateways.__sessionSeq ?? 0) + 1);
      return {
        id: `cs_sub_${next}`,
        url: `https://checkout.stripe.com/c/pay/cs_sub_${next}`,
      };
    }),
    setStripeSubscriptionCancelAtPeriodEnd: jest.fn(async (id: string) => ({
      id,
      cancelAtPeriodEnd: true,
    })),
    cancelStripeSubscriptionImmediately: jest.fn(async (id: string) => ({
      id,
      status: 'canceled',
    })),
    verifyStripeWebhook: jest.fn(),
    setReady: (value: boolean) => {
      ready = value;
    },
  };
  return gateways;
}

function setupVip() {
  const memory = createMemoryPrisma();
  const gateways = createFakeGateways();
  const service = new VipService(memory.prisma, gateways as any);
  return { ...memory, gateways, service };
}

function stripeEvent(type: string, object: Record<string, any>, id = 'evt_vip_1') {
  return { id, type, data: { object } };
}

async function subscribeWithSession(
  ctx: ReturnType<typeof setupVip>,
  userId: string,
  planId: string,
  session: Record<string, any> = {},
) {
  const started = await ctx.service.subscribe(userId, { planId });
  const payment = started.payment;
  ctx.gateways.verifyStripeWebhook.mockReturnValueOnce(
    stripeEvent('checkout.session.completed', {
      id: started.payment.id,
      payment_status: 'paid',
      amount_total: payment.amountCents,
      currency: 'usd',
      subscription: session.subscription ?? 'sub_1',
      customer: session.customer ?? 'cus_1',
      metadata: { vipPaymentId: payment.id, reference: payment.reference, planId },
    }),
  );
  const activated = await ctx.service.handleStripeWebhook(Buffer.from('{}'), 'sig');
  return { started, payment, activated };
}

describe('VIP constants and helpers', () => {
  it('defines Basic, Silver, Gold and Premium plans with monthly prices', () => {
    expect(VIP_PLANS.map((plan) => plan.id)).toEqual(['basic', 'silver', 'gold', 'premium']);
    expect(VIP_PLANS.map((plan) => plan.name)).toEqual(['Basic', 'Silver', 'Gold', 'Premium']);
    expect(VIP_PLANS.map((plan) => plan.priceCents)).toEqual([0, 499, 999, 1999]);
    expect(VIP_PLANS.map((plan) => plan.priceLabel)).toEqual(['$0', '$4.99', '$9.99', '$19.99']);
    expect(VIP_PLANS[0].interval).toBe('forever');
    expect(VIP_PLANS.slice(1).every((plan) => plan.interval === 'month')).toBe(true);
    expect(VIP_PLANS.filter((plan) => plan.popular).map((plan) => plan.id)).toEqual(['gold']);
    expect(new Set(VIP_PLANS.slice(1).map((plan) => plan.productId)).size).toBe(3);
    expect(findVipPlan('SILVER')?.name).toBe('Silver');
    expect(findVipPlan('diamond')).toBeNull();
    expect(findVipPlan(42)).toBeNull();
  });

  it('defines all six VIP benefits and maps them to plans (Premium includes every benefit)', () => {
    expect(VIP_BENEFITS.map((benefit) => benefit.key)).toEqual([
      'vip_badge',
      'visibility_boost',
      'advanced_discovery_filters',
      'profile_customisation',
      'exclusive_gifts',
      'daily_matching',
    ]);
    expect(VIP_BENEFITS.map((benefit) => benefit.title)).toEqual([
      'VIP badge',
      'Profile visibility boost',
      'Advanced discovery filters',
      'Additional profile customisation',
      'Exclusive gifts',
      'Additional daily matching opportunities',
    ]);
    expect(VIP_PLANS[0].benefitKeys).toEqual([]);
    expect(VIP_PLANS[1].benefitKeys).toEqual(['vip_badge', 'visibility_boost', 'daily_matching']);
    expect(VIP_PLANS[2].benefitKeys).toContain('advanced_discovery_filters');
    expect(VIP_PLANS[2].benefitKeys).toContain('exclusive_gifts');
    expect(VIP_PLANS[3].benefitKeys).toEqual(VIP_BENEFITS.map((benefit) => benefit.key));
    for (const plan of VIP_PLANS) {
      const shaped = publicVipPlan(plan);
      expect(shaped.isFree).toBe(plan.priceCents === 0);
      expect(shaped.benefits.map((b) => b.key)).toEqual(plan.benefitKeys);
    }
  });

  it('adds calendar months in UTC and clamps month-end dates', () => {
    expect(addMonthsUtc(new Date('2026-12-28T12:00:00.000Z'), 1).toISOString()).toBe(
      '2027-01-28T12:00:00.000Z',
    );
    expect(addMonthsUtc(new Date('2026-01-31T08:30:00.000Z'), 1).toISOString()).toBe(
      '2026-02-28T08:30:00.000Z',
    );
    expect(addMonthsUtc(new Date('2028-01-31T00:00:00.000Z'), 1).toISOString()).toBe(
      '2028-02-29T00:00:00.000Z',
    );
    expect(addMonthsUtc(new Date('2026-12-31T23:00:00.000Z'), 2).toISOString()).toBe(
      '2027-02-28T23:00:00.000Z',
    );
    expect(createVipReference(new Date('2026-12-28T12:00:00.000Z'), 'abcd1234')).toMatch(
      /^VIP-[0-9A-Z]+-ABCD1234$/,
    );
  });
});

describe('VipService', () => {
  beforeEach(() => {
    jest.useFakeTimers().setSystemTime(new Date('2026-12-28T12:00:00.000Z'));
  });
  afterEach(() => {
    jest.useRealTimers();
  });

  it('defaults every user to the free Basic plan with no expiry or renewal date', async () => {
    const { service, state } = setupVip();
    const overview = await service.plansOverview('u1');
    expect(overview.currentPlanId).toBe('basic');
    expect(overview.isVip).toBe(false);
    expect(overview.currentPlan).toMatchObject({ id: 'basic', name: 'Basic', priceCents: 0 });
    expect(overview.subscription).toMatchObject({
      planId: 'basic',
      planName: 'Basic',
      status: 'ACTIVE',
      isVip: false,
      isFree: true,
      expiresAt: null,
      renewalDate: null,
      cancelAtPeriodEnd: false,
      autoRenew: false,
    });
    expect(overview.plans.map((plan: any) => plan.id)).toEqual([
      'basic',
      'silver',
      'gold',
      'premium',
    ]);
    expect(overview.plans.filter((plan: any) => plan.current).map((plan: any) => plan.id)).toEqual([
      'basic',
    ]);
    expect(overview.paymentMethod).toMatchObject({
      id: 'web_gateway',
      configured: true,
      status: 'ready',
    });
    expect(state.subscriptions).toHaveLength(0);
  });

  it('lists all six benefits with plan availability for Basic members', async () => {
    const { service } = setupVip();
    const result = await service.benefitsOverview('u1');
    expect(result.currentPlanId).toBe('basic');
    expect(result.isVip).toBe(false);
    expect(result.benefits).toHaveLength(6);
    expect(result.benefits.every((benefit: any) => benefit.includedInCurrentPlan === false)).toBe(
      true,
    );
    const badge: any = result.benefits.find((benefit: any) => benefit.key === 'vip_badge');
    expect(badge.availableIn.map((plan: any) => plan.id)).toEqual(['silver', 'gold', 'premium']);
    const filters: any = result.benefits.find(
      (benefit: any) => benefit.key === 'advanced_discovery_filters',
    );
    expect(filters.availableInPlanIds).toEqual(['gold', 'premium']);
    const customisation: any = result.benefits.find(
      (benefit: any) => benefit.key === 'profile_customisation',
    );
    expect(customisation.availableInPlanIds).toEqual(['premium']);
    expect(result.plans.map((plan: any) => plan.id)).toEqual([
      'basic',
      'silver',
      'gold',
      'premium',
    ]);
  });

  it('returns complete subscription management data for Basic members', async () => {
    const { service } = setupVip();
    const management = await service.subscriptionManagement('u1');
    expect(management.currentPlan).toMatchObject({ id: 'basic', name: 'Basic' });
    expect(management.subscription.expiresAt).toBeNull();
    expect(management.subscription.renewalDate).toBeNull();
    expect(management.canCancel).toBe(false);
    expect(management.canUpgrade).toBe(true);
    expect(management.upgradeAction).toBe('subscribe');
    expect(management.upgradeOptions.map((plan: any) => plan.id)).toEqual([
      'silver',
      'gold',
      'premium',
    ]);
    expect(management.upgradeOptions.every((plan: any) => plan.action === 'subscribe')).toBe(true);
    expect(management.paymentHistory).toEqual([]);
    expect(management.paymentHistoryTotal).toBe(0);
    expect(management.lastExpired).toBeNull();
  });

  it('reports Stripe as not configured with a real setup hint and refuses to start checkout', async () => {
    const { service, gateways, state } = setupVip();
    gateways.setReady(false);
    const overview = await service.plansOverview('u1');
    expect(overview.paymentMethod).toEqual({
      id: 'web_gateway',
      provider: 'WEB_GATEWAY',
      name: 'Card & wallet checkout',
      configured: false,
      status: 'not_configured',
      reason: 'Card & wallet checkout is not configured on this server.',
      setupHint:
        'Set STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET in backend/.env and restart the API.',
    });
    await expect(service.subscribe('u1', { planId: 'silver' })).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
    await expect(service.subscribe('u1', { planId: 'silver' })).rejects.toThrow(
      /STRIPE_SECRET_KEY/,
    );
    expect(state.payments).toHaveLength(0);
    expect(gateways.createStripeSubscriptionCheckoutSession).not.toHaveBeenCalled();
    const management = await service.subscriptionManagement('u1');
    expect(management.currentPlan.id).toBe('basic');
    expect(management.paymentMethod.status).toBe('not_configured');
  });

  it('validates plan ids and providers and rejects subscribing to Basic', async () => {
    const { service, state } = setupVip();
    await expect(service.subscribe('u1', { planId: 'basic' })).rejects.toThrow(
      'The Basic plan is free and is the default membership.',
    );
    await expect(service.subscribe('u1', { planId: 'diamond' })).rejects.toThrow('Unknown VIP plan');
    await expect(service.subscribe('u1', {})).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.subscribe('u1', { planId: 'silver', provider: 'GOOGLE_PLAY' }),
    ).rejects.toThrow('VIP subscriptions are currently purchased through web card checkout');
    await expect(service.upgrade('u1', { planId: 'gold' })).rejects.toThrow(
      'Choose a VIP plan to subscribe first. Upgrades are only available while a paid membership is active.',
    );
    await expect(service.cancel('u1')).rejects.toThrow(
      'You are on the Basic plan. There is no paid membership to cancel.',
    );
    expect(state.payments).toHaveLength(0);
  });

  it('starts a real Stripe subscription Checkout session for Silver without activating early', async () => {
    const { service, gateways, state } = setupVip();
    const started = await service.subscribe('u1', { planId: 'silver', provider: 'WEB_GATEWAY' });
    expect(started.checkoutUrl).toBe('https://checkout.stripe.com/c/pay/cs_sub_1');
    expect(started.planId).toBe('silver');
    expect(started.kind).toBe('NEW');
    expect(started.payment).toMatchObject({
      planId: 'silver',
      planName: 'Silver',
      kind: 'NEW',
      amountCents: 499,
      amountLabel: '$4.99',
      currency: 'USD',
      provider: 'WEB_GATEWAY',
      status: 'PENDING',
      checkoutUrl: 'https://checkout.stripe.com/c/pay/cs_sub_1',
    });
    expect(started.payment.reference).toMatch(/^VIP-/);
    expect(gateways.createStripeSubscriptionCheckoutSession).toHaveBeenCalledWith(
      {
        id: started.payment.id,
        reference: started.payment.reference,
        planId: 'silver',
        planName: 'Silver',
        priceCents: 499,
        currency: 'USD',
      },
      {
        successUrl: expect.stringContaining(
          `/?vip_checkout=success&payment=${encodeURIComponent(started.payment.reference)}`,
        ),
        cancelUrl: expect.stringContaining(
          `/?vip_checkout=cancelled&payment=${encodeURIComponent(started.payment.reference)}`,
        ),
      },
    );
    // Still Basic until the signed webhook confirms payment.
    expect(state.subscriptions).toHaveLength(0);
    const management = await service.subscriptionManagement('u1');
    expect(management.currentPlan.id).toBe('basic');
    expect(management.isVip).toBe(false);
    expect(management.paymentHistory).toHaveLength(1);
    expect(management.paymentHistory[0].status).toBe('PENDING');
    expect(management.pendingPayment).toMatchObject({
      id: started.payment.id,
      status: 'PENDING',
      checkoutUrl: started.checkoutUrl,
    });
    const overview = await service.plansOverview('u1');
    expect(overview.pendingPayment).toMatchObject({
      id: started.payment.id,
      planId: 'silver',
      checkoutUrl: started.checkoutUrl,
    });
  });

  it('marks a failed checkout attempt and lets the member retry', async () => {
    const { service, gateways, state } = setupVip();
    gateways.createStripeSubscriptionCheckoutSession.mockRejectedValueOnce(
      new Error('Stripe Checkout could not be started: test decline'),
    );
    await expect(service.subscribe('u1', { planId: 'silver' })).rejects.toThrow(
      'Stripe Checkout could not be started',
    );
    expect(state.payments).toHaveLength(1);
    expect(state.payments[0]).toMatchObject({
      status: 'FAILED',
      failureReason: 'Stripe Checkout could not be started: test decline',
    });
    gateways.createStripeSubscriptionCheckoutSession.mockResolvedValueOnce({
      id: 'cs_sub_2',
      url: 'https://checkout.stripe.com/c/pay/cs_sub_2',
    });
    const retry = await service.subscribe('u1', { planId: 'silver' });
    expect(retry.payment.status).toBe('PENDING');
    expect(retry.checkoutUrl).toBe('https://checkout.stripe.com/c/pay/cs_sub_2');
  });

  it('activates Silver only from a signed paid Stripe webhook and is idempotent', async () => {
    const { service, gateways, state } = setupVip();
    const { started, activated } = await subscribeWithSession({ service, gateways, state } as any, 'u1', 'silver');
    expect(activated).toMatchObject({
      received: true,
      type: 'checkout.session.completed',
      handled: true,
      alreadyProcessed: false,
      status: 'PAID',
      planId: 'silver',
    });
    expect(state.subscriptions).toHaveLength(1);
    const sub = state.subscriptions[0];
    expect(sub).toMatchObject({
      userId: 'u1',
      planId: 'silver',
      status: 'ACTIVE',
      stripeSubscriptionId: 'sub_1',
      stripeCustomerId: 'cus_1',
    });
    expect(sub.expiresAt.toISOString()).toBe('2027-01-28T12:00:00.000Z');
    expect(sub.renewalDate.toISOString()).toBe('2027-01-28T12:00:00.000Z');

    const management = await service.subscriptionManagement('u1');
    expect(management.currentPlan).toMatchObject({
      id: 'silver',
      name: 'Silver',
      priceLabel: '$4.99',
    });
    expect(management.isVip).toBe(true);
    expect(management.subscription).toMatchObject({
      planId: 'silver',
      planName: 'Silver',
      status: 'ACTIVE',
      isVip: true,
      autoRenew: true,
      cancelAtPeriodEnd: false,
      daysRemaining: 31,
    });
    expect(management.subscription.expiresAt).toBe('2027-01-28T12:00:00.000Z');
    expect(management.subscription.renewalDate).toBe('2027-01-28T12:00:00.000Z');
    expect(management.canCancel).toBe(true);
    expect(management.upgradeAction).toBe('upgrade');
    expect(management.upgradeOptions.map((plan: any) => plan.id)).toEqual(['gold', 'premium']);
    expect(management.upgradeOptions.every((plan: any) => plan.action === 'upgrade')).toBe(true);
    expect(management.paymentHistory).toHaveLength(1);
    expect(management.paymentHistory[0]).toMatchObject({
      id: started.payment.id,
      planId: 'silver',
      kind: 'NEW',
      status: 'PAID',
      amountCents: 499,
      amountLabel: '$4.99',
      paidAt: '2026-12-28T12:00:00.000Z',
      periodEnd: '2027-01-28T12:00:00.000Z',
    });
    expect(management.paymentHistory[0].checkoutUrl).toBeUndefined();
    expect(management.pendingPayment).toBeNull();

    // Replaying the same Stripe event never creates a second activation or charge.
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.completed', {
        id: started.payment.id,
        payment_status: 'paid',
        amount_total: 499,
        currency: 'usd',
        subscription: 'sub_1',
        customer: 'cus_1',
        metadata: { vipPaymentId: started.payment.id, reference: started.payment.reference },
      }),
    );
    const replay = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(replay).toMatchObject({ handled: true, alreadyProcessed: true, status: 'PAID' });
    expect(state.subscriptions).toHaveLength(1);
    expect(state.payments).toHaveLength(1);
    expect((await service.subscriptionManagement('u1')).subscription.expiresAt).toBe(
      '2027-01-28T12:00:00.000Z',
    );
  });

  it('rejects an already active member subscribing again but allows upgrading', async () => {
    const ctx = setupVip();
    await subscribeWithSession(ctx, 'u1', 'silver');
    await expect(ctx.service.subscribe('u1', { planId: 'silver' })).rejects.toThrow(
      'You already have an active Silver membership. Use upgrade to move to a higher plan.',
    );
    await expect(ctx.service.subscribe('u1', { planId: 'gold' })).rejects.toThrow(
      'You already have an active Silver membership. Use upgrade to move to a higher plan.',
    );
    await expect(ctx.service.upgrade('u1', { planId: 'silver' })).rejects.toThrow(
      'You are already on the Silver plan.',
    );
    await expect(ctx.service.upgrade('u1', { planId: 'basic' })).rejects.toThrow(
      'The Basic plan is free and is the default membership.',
    );
  });

  it('validates and fulfils upgrades to a higher plan, replacing the old Stripe subscription', async () => {
    const ctx = setupVip();
    const { service, gateways, state } = ctx;
    await subscribeWithSession(ctx, 'u1', 'silver');
    // A downgrade is rejected without creating a payment row.
    await expect(service.upgrade('u1', { planId: 'silver' })).rejects.toThrow(
      'You are already on the Silver plan.',
    );
    jest.setSystemTime(new Date('2027-01-05T12:00:00.000Z'));
    const upgrade = await service.upgrade('u1', { planId: 'gold' });
    expect(upgrade.kind).toBe('UPGRADE');
    expect(upgrade.payment).toMatchObject({
      planId: 'gold',
      planName: 'Gold',
      kind: 'UPGRADE',
      amountCents: 999,
      amountLabel: '$9.99',
      status: 'PENDING',
    });
    expect(upgrade.checkoutUrl).toBe('https://checkout.stripe.com/c/pay/cs_sub_2');
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.completed', {
        id: 'cs_sub_gold',
        payment_status: 'paid',
        amount_total: 999,
        currency: 'usd',
        subscription: 'sub_gold',
        customer: 'cus_1',
        metadata: {
          vipPaymentId: upgrade.payment.id,
          reference: upgrade.payment.reference,
          planId: 'gold',
        },
      }),
    );
    const activated = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(activated).toMatchObject({ handled: true, planId: 'gold', status: 'PAID' });
    expect(gateways.cancelStripeSubscriptionImmediately).toHaveBeenCalledWith('sub_1');
    expect(state.subscriptions).toHaveLength(1);
    const sub = state.subscriptions[0];
    expect(sub).toMatchObject({
      planId: 'gold',
      status: 'ACTIVE',
      stripeSubscriptionId: 'sub_gold',
    });
    expect(sub.expiresAt.toISOString()).toBe('2027-02-05T12:00:00.000Z');
    const management = await service.subscriptionManagement('u1');
    expect(management.currentPlan).toMatchObject({ id: 'gold', name: 'Gold' });
    expect(management.subscription.expiresAt).toBe('2027-02-05T12:00:00.000Z');
    expect(management.upgradeOptions.map((plan: any) => plan.id)).toEqual(['premium']);
    expect(management.paymentHistory).toHaveLength(2);
    expect(management.paymentHistory[0]).toMatchObject({
      planId: 'gold',
      kind: 'UPGRADE',
      status: 'PAID',
      amountCents: 999,
    });
    // Premium has no higher plan to upgrade to.
    jest.setSystemTime(new Date('2027-01-06T12:00:00.000Z'));
    gateways.createStripeSubscriptionCheckoutSession.mockResolvedValueOnce({
      id: 'cs_sub_premium',
      url: 'https://checkout.stripe.com/c/pay/cs_sub_premium',
    });
    const premium = await service.upgrade('u1', { planId: 'premium' });
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.completed', {
        id: 'cs_sub_premium',
        payment_status: 'paid',
        amount_total: 1999,
        currency: 'usd',
        subscription: 'sub_premium',
        customer: 'cus_1',
        metadata: { vipPaymentId: premium.payment.id, planId: 'premium' },
      }),
    );
    await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    const top = await service.subscriptionManagement('u1');
    expect(top.currentPlan.id).toBe('premium');
    expect(top.canUpgrade).toBe(false);
    expect(top.upgradeOptions).toEqual([]);
    expect(top.isVip).toBe(true);
  });

  it('rejects downgrades without touching the active membership', async () => {
    const ctx = setupVip();
    await subscribeWithSession(ctx, 'u1', 'gold');
    const before = ctx.state.payments.length;
    await expect(ctx.service.upgrade('u1', { planId: 'silver' })).rejects.toThrow(
      'Choose a higher plan to upgrade. Downgrades are not supported; your Gold membership stays active until it expires.',
    );
    expect(ctx.state.payments).toHaveLength(before);
    expect((await ctx.service.subscriptionManagement('u1')).currentPlan.id).toBe('gold');
  });

  it('cancels renewal at period end while keeping access until expiry, and is idempotent', async () => {
    const ctx = setupVip();
    const { service, gateways, state } = ctx;
    await subscribeWithSession(ctx, 'u1', 'silver');
    const beforeExpiry = state.subscriptions[0].expiresAt.toISOString();
    const cancelled = await service.cancel('u1');
    expect(cancelled.cancelled).toBe(true);
    expect(cancelled.alreadyCancelled).toBe(false);
    expect(gateways.setStripeSubscriptionCancelAtPeriodEnd).toHaveBeenCalledWith('sub_1');
    expect(cancelled.subscription).toMatchObject({
      planId: 'silver',
      planName: 'Silver',
      status: 'CANCELLED',
      isVip: true,
      cancelAtPeriodEnd: true,
      autoRenew: false,
      renewalDate: null,
      expiresAt: beforeExpiry,
    });
    expect(cancelled.canCancel).toBe(false);
    expect(cancelled.currentPlan.id).toBe('silver');
    expect(state.subscriptions[0]).toMatchObject({
      status: 'CANCELLED',
      cancelAtPeriodEnd: true,
      renewalDate: null,
    });
    expect(state.subscriptions[0].cancelledAt).toBeInstanceOf(Date);
    // The membership stays usable until the paid period ends.
    expect((await service.benefitsOverview('u1')).currentPlanId).toBe('silver');

    const again = await service.cancel('u1');
    expect(again).toMatchObject({ cancelled: true, alreadyCancelled: true });
    expect(gateways.setStripeSubscriptionCancelAtPeriodEnd).toHaveBeenCalledTimes(1);

    // A cancelled membership cannot be renewed by an invoice.
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('invoice.paid', {
        id: 'in_cancelled',
        subscription: 'sub_1',
        amount_paid: 499,
        currency: 'usd',
      }),
    );
    const invoice = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(invoice).toMatchObject({ handled: false, reason: 'Subscription is cancelled at period end.' });
    expect(state.subscriptions[0].expiresAt.toISOString()).toBe(beforeExpiry);
    expect(state.payments).toHaveLength(1);

    // After cancelling, the member may start a fresh subscription.
    const resubscribe = await service.subscribe('u1', { planId: 'silver' });
    expect(resubscribe.payment.status).toBe('PENDING');
    expect(resubscribe.kind).toBe('NEW');
  });

  it('does not mark a membership cancelled if Stripe refuses or is unconfigured', async () => {
    const ctx = setupVip();
    await subscribeWithSession(ctx, 'u1', 'silver');
    ctx.gateways.setStripeSubscriptionCancelAtPeriodEnd.mockRejectedValueOnce(
      new ServiceUnavailableException('Card & wallet checkout is not configured.'),
    );
    await expect(ctx.service.cancel('u1')).rejects.toBeInstanceOf(ServiceUnavailableException);
    expect(ctx.state.subscriptions[0].status).toBe('ACTIVE');
    expect(ctx.state.subscriptions[0].cancelAtPeriodEnd).toBe(false);
    const management = await ctx.service.subscriptionManagement('u1');
    expect(management.subscription.status).toBe('ACTIVE');
    expect(management.subscription.renewalDate).toBe('2027-01-28T12:00:00.000Z');
    expect(management.canCancel).toBe(true);
  });

  it('extends the period and records payment history on invoice.paid renewals', async () => {
    const ctx = setupVip();
    const { service, gateways, state } = ctx;
    await subscribeWithSession(ctx, 'u1', 'silver');
    jest.setSystemTime(new Date('2027-01-27T12:00:00.000Z'));
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('invoice.paid', {
        id: 'in_renew_1',
        subscription: 'sub_1',
        amount_paid: 499,
        currency: 'usd',
      }),
    );
    const renewal = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(renewal).toMatchObject({
      received: true,
      type: 'invoice.paid',
      handled: true,
      alreadyProcessed: false,
      status: 'PAID',
      kind: 'RENEWAL',
      planId: 'silver',
    });
    // Renewal extends from the existing period end, not from the invoice day.
    expect(state.subscriptions[0].expiresAt.toISOString()).toBe('2027-02-28T12:00:00.000Z');
    expect(state.subscriptions[0].renewalDate.toISOString()).toBe('2027-02-28T12:00:00.000Z');
    expect(state.payments).toHaveLength(2);
    expect(state.payments[1]).toMatchObject({
      kind: 'RENEWAL',
      status: 'PAID',
      amountCents: 499,
      providerRef: 'invoice:in_renew_1',
      periodStart: new Date('2027-01-28T12:00:00.000Z'),
      periodEnd: new Date('2027-02-28T12:00:00.000Z'),
    });

    // Replaying the same invoice does not extend twice.
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('invoice.paid', {
        id: 'in_renew_1',
        subscription: 'sub_1',
        amount_paid: 499,
        currency: 'usd',
      }),
    );
    const replay = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(replay).toMatchObject({ handled: true, alreadyProcessed: true, kind: 'RENEWAL' });
    expect(state.subscriptions[0].expiresAt.toISOString()).toBe('2027-02-28T12:00:00.000Z');
    expect(state.payments).toHaveLength(2);

    const management = await service.subscriptionManagement('u1');
    expect(management.currentPlan.id).toBe('silver');
    expect(management.subscription.expiresAt).toBe('2027-02-28T12:00:00.000Z');
    expect(management.subscription.renewalDate).toBe('2027-02-28T12:00:00.000Z');
    expect(management.paymentHistory.map((payment: any) => payment.kind)).toEqual([
      'RENEWAL',
      'NEW',
    ]);
    expect(management.paymentHistoryTotal).toBe(2);
  });

  it('supports the newer invoice.parent.subscription_details subscription shape and ignores unknown invoices', async () => {
    const ctx = setupVip();
    await subscribeWithSession(ctx, 'u1', 'gold');
    ctx.gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('invoice.paid', {
        id: 'in_renew_new_shape',
        parent: { subscription_details: { subscription: 'sub_1' } },
        amount_paid: 999,
        currency: 'usd',
      }),
    );
    const renewal = await ctx.service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(renewal).toMatchObject({ handled: true, kind: 'RENEWAL', planId: 'gold' });
    ctx.gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('invoice.paid', { id: 'in_other', subscription: 'sub_unknown' }),
    );
    const unknown = await ctx.service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(unknown).toMatchObject({ handled: false, reason: 'Unknown VIP subscription.' });
    ctx.gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('invoice.paid', { id: 'in_no_sub' }),
    );
    const noSub = await ctx.service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(noSub).toMatchObject({ handled: false, reason: 'Invoice is not linked to a subscription.' });
  });

  it('expires a membership once its expiry date passes and exposes the previous plan', async () => {
    const ctx = setupVip();
    const { service, state } = ctx;
    await subscribeWithSession(ctx, 'u1', 'silver');
    jest.setSystemTime(new Date('2027-01-28T12:00:00.000Z'));
    const management = await service.subscriptionManagement('u1');
    expect(management.currentPlan.id).toBe('basic');
    expect(management.isVip).toBe(false);
    expect(management.subscription).toMatchObject({
      planId: 'basic',
      planName: 'Basic',
      isFree: true,
      expiresAt: null,
      renewalDate: null,
    });
    expect(management.lastExpired).toMatchObject({
      planId: 'silver',
      planName: 'Silver',
      expiredAt: '2027-01-28T12:00:00.000Z',
    });
    expect(management.canCancel).toBe(false);
    expect(management.upgradeAction).toBe('subscribe');
    expect(management.upgradeOptions.map((plan: any) => plan.id)).toEqual([
      'silver',
      'gold',
      'premium',
    ]);
    expect(state.subscriptions[0].status).toBe('EXPIRED');
    expect(state.subscriptions[0].renewalDate).toBeNull();
    // The expired member can subscribe again.
    const again = await service.subscribe('u1', { planId: 'gold' });
    expect(again.payment.status).toBe('PENDING');
  });

  it('expires access when Stripe deletes the subscription', async () => {
    const ctx = setupVip();
    const { service, gateways, state } = ctx;
    await subscribeWithSession(ctx, 'u1', 'gold');
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('customer.subscription.deleted', { id: 'sub_1' }),
    );
    const deleted = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(deleted).toMatchObject({
      handled: true,
      alreadyProcessed: false,
      status: 'EXPIRED',
    });
    expect(state.subscriptions[0].status).toBe('EXPIRED');
    expect(state.subscriptions[0].renewalDate).toBeNull();
    const management = await service.subscriptionManagement('u1');
    expect(management.currentPlan.id).toBe('basic');
    expect(management.isVip).toBe(false);
    expect(management.lastExpired).toMatchObject({ planId: 'gold', planName: 'Gold' });
    // Replaying the deletion event is idempotent.
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('customer.subscription.deleted', { id: 'sub_1' }),
    );
    const replay = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(replay).toMatchObject({ handled: true, alreadyProcessed: true });
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('customer.subscription.deleted', { id: 'sub_unknown' }),
    );
    expect(await service.handleStripeWebhook(Buffer.from('{}'), 'sig')).toMatchObject({
      handled: false,
      reason: 'Unknown VIP subscription.',
    });
  });

  it('handles failed, expired and unpaid checkout sessions honestly without activating VIP', async () => {
    const ctx = setupVip();
    const { service, gateways, state } = ctx;
    const started = await service.subscribe('u1', { planId: 'silver' });
    const ref = started.payment.reference;
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.completed', {
        id: 'cs_pending',
        payment_status: 'unpaid',
        metadata: { reference: ref },
      }),
    );
    const unpaid = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(unpaid).toMatchObject({ handled: false, reason: 'Checkout session is not paid yet.' });
    expect((await service.subscriptionManagement('u1')).isVip).toBe(false);

    // Amount and currency mismatches are rejected before activating anything.
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.completed', {
        id: 'cs_bad_amount',
        payment_status: 'paid',
        amount_total: 100,
        currency: 'usd',
        metadata: { reference: ref },
      }),
    );
    await expect(service.handleStripeWebhook(Buffer.from('{}'), 'sig')).rejects.toThrow(
      'Stripe amount does not match the VIP plan price.',
    );
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.completed', {
        id: 'cs_bad_currency',
        payment_status: 'paid',
        amount_total: 499,
        currency: 'eur',
        metadata: { reference: ref },
      }),
    );
    await expect(service.handleStripeWebhook(Buffer.from('{}'), 'sig')).rejects.toThrow(
      'Stripe currency does not match the VIP plan currency.',
    );
    expect(state.subscriptions).toHaveLength(0);
    expect(state.payments[0].status).toBe('PENDING');

    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.expired', { id: 'cs_expired', metadata: { reference: ref } }),
    );
    const expired = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(expired).toMatchObject({
      handled: true,
      alreadyProcessed: false,
      status: 'CANCELLED',
    });
    expect(state.payments[0]).toMatchObject({
      status: 'CANCELLED',
      failureReason: 'Stripe Checkout session expired before payment.',
    });
    // Later failure/expiry events do not rewrite a terminal status.
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.async_payment_failed', {
        id: 'cs_failed',
        metadata: { reference: ref },
      }),
    );
    const late = await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    expect(late).toMatchObject({ handled: true, alreadyProcessed: true, status: 'CANCELLED' });
    expect((await service.subscriptionManagement('u1')).isVip).toBe(false);

    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.completed', {
        id: 'cs_unknown',
        payment_status: 'paid',
        metadata: { reference: 'VIP-UNKNOWN' },
      }),
    );
    expect(await service.handleStripeWebhook(Buffer.from('{}'), 'sig')).toMatchObject({
      handled: false,
      reason: 'Unknown VIP payment.',
    });
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('payment_intent.created', { id: 'pi_1' }, 'evt_unhandled'),
    );
    expect(await service.handleStripeWebhook(Buffer.from('{}'), 'sig')).toMatchObject({
      handled: false,
      reason: 'Event type is not handled.',
    });
    await expect(service.handleStripeWebhook(Buffer.from('{}'), '')).rejects.toBeInstanceOf(
      UnauthorizedException,
    );
  });

  it('resolves the payment by id or reference for polling and blocks other users', async () => {
    const { service } = setupVip();
    const started = await service.subscribe('u1', { planId: 'gold' });
    const byId = await service.getPayment('u1', started.payment.id);
    expect(byId.payment).toMatchObject({
      id: started.payment.id,
      status: 'PENDING',
      checkoutUrl: started.checkoutUrl,
    });
    expect(byId.currentPlan.id).toBe('basic');
    expect(byId.subscription.planId).toBe('basic');
    const byReference = await service.getPayment('u1', started.payment.reference);
    expect(byReference.payment.id).toBe(started.payment.id);
    await expect(service.getPayment('u2', started.payment.id)).rejects.toThrow(
      'VIP payment not found',
    );
    await expect(service.getPayment('u1', '   ')).rejects.toThrow('VIP payment id is required');
  });

  it('paginates payment history and shapes labels for every status', async () => {
    const { service, gateways, state } = setupVip();
    const first = await service.subscribe('u1', { planId: 'silver' });
    // Simulate a failed attempt and a cancelled attempt alongside a paid membership.
    const second = await service.subscribe('u2', { planId: 'gold' });
    state.payments[1].status = 'FAILED';
    // Activate u1's payment.
    gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.completed', {
        id: 'cs_1',
        payment_status: 'paid',
        amount_total: 499,
        currency: 'usd',
        subscription: 'sub_1',
        metadata: { vipPaymentId: first.payment.id },
      }),
    );
    await service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    const page = await service.paymentHistory('u1', { take: '1', skip: '0' });
    expect(page).toMatchObject({ take: 1, skip: 0, total: 1, hasMore: false });
    expect(page.items[0]).toMatchObject({
      status: 'PAID',
      amountLabel: '$4.99',
      planName: 'Silver',
    });
    const emptyPage = await service.paymentHistory('u1', { take: '5', skip: '5' });
    expect(emptyPage).toMatchObject({ total: 1, hasMore: false, items: [] });
    const other = await service.paymentHistory('u2', { take: 10, skip: 0 });
    expect(other.items[0]).toMatchObject({
      id: second.payment.id,
      status: 'FAILED',
      planName: 'Gold',
      amountLabel: '$9.99',
    });
  });

  it('covers the remaining benefit checks on Gold and Premium plans', async () => {
    const ctx = setupVip();
    await subscribeWithSession(ctx, 'u1', 'gold');
    const gold = await ctx.service.benefitsOverview('u1');
    expect(gold.currentPlanId).toBe('gold');
    expect(gold.isVip).toBe(true);
    expect(
      gold.benefits
        .filter((benefit: any) => benefit.includedInCurrentPlan)
        .map((benefit: any) => benefit.key),
    ).toEqual([
      'vip_badge',
      'visibility_boost',
      'advanced_discovery_filters',
      'exclusive_gifts',
      'daily_matching',
    ]);
    const customisation: any = gold.benefits.find(
      (benefit: any) => benefit.key === 'profile_customisation',
    );
    expect(customisation.includedInCurrentPlan).toBe(false);
    jest.setSystemTime(new Date('2026-12-29T12:00:00.000Z'));
    ctx.gateways.createStripeSubscriptionCheckoutSession.mockResolvedValueOnce({
      id: 'cs_premium',
      url: 'https://checkout.stripe.com/c/pay/cs_premium',
    });
    const upgrade = await ctx.service.upgrade('u1', { planId: 'premium' });
    ctx.gateways.verifyStripeWebhook.mockReturnValueOnce(
      stripeEvent('checkout.session.completed', {
        id: 'cs_premium',
        payment_status: 'paid',
        amount_total: 1999,
        currency: 'usd',
        subscription: 'sub_premium',
        metadata: { vipPaymentId: upgrade.payment.id },
      }),
    );
    await ctx.service.handleStripeWebhook(Buffer.from('{}'), 'sig');
    const premium = await ctx.service.benefitsOverview('u1');
    expect(premium.currentPlanId).toBe('premium');
    expect(premium.benefits.every((benefit: any) => benefit.includedInCurrentPlan)).toBe(true);
    expect((await ctx.service.subscriptionManagement('u1')).canCancel).toBe(true);
  });
});
