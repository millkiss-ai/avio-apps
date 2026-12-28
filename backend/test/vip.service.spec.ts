import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { createHmac } from 'crypto';
import {
  FREE_DAILY_MATCH_LIMIT,
  VIP_BENEFITS,
  VIP_PLANS,
  canUpgradeTo,
  computeEntitlements,
  findVipPlan,
} from '../src/vip/vip.constants';
import { VipService } from '../src/vip/vip.service';
import { PaymentGatewaysService } from '../src/wallet/payment-gateways.service';

const ENV_KEYS = ['STRIPE_SECRET_KEY', 'STRIPE_WEBHOOK_SECRET', 'WEB_APP_URL'] as const;

function createMemoryPrisma() {
  const state = {
    profiles: new Map<string, any>(),
    subscriptions: new Map<string, any>(),
    payments: new Map<string, any>(),
    seq: 1,
  };
  const nextId = (prefix: string) => `${prefix}_${state.seq++}`;

  const sortDesc = (rows: any[], key = 'createdAt') =>
    [...rows].sort((a, b) => new Date(b[key]).getTime() - new Date(a[key]).getTime());

  const prisma: any = {
    _state: state,
    $transaction: async (fn: any) => fn(prisma),
    profile: {
      findUnique: async ({ where }: any) => state.profiles.get(where.userId) ?? null,
      update: async ({ where, data }: any) => {
        const existing = state.profiles.get(where.userId) ?? { userId: where.userId };
        const updated = { ...existing, ...data };
        state.profiles.set(where.userId, updated);
        return updated;
      },
    },
    vipSubscription: {
      create: async ({ data }: any) => {
        const now = new Date();
        const row = {
          id: nextId('sub'),
          autoRenew: true,
          cancelAtPeriodEnd: false,
          startedAt: null,
          currentPeriodEnd: null,
          renewalDate: null,
          cancelledAt: null,
          expiresAt: null,
          checkoutUrl: null,
          providerRef: null,
          failureReason: null,
          ...data,
          createdAt: now,
          updatedAt: now,
        };
        state.subscriptions.set(row.id, row);
        return row;
      },
      findUnique: async ({ where }: any) => state.subscriptions.get(where.id) ?? null,
      findFirst: async ({ where }: any) => {
        const rows = [...state.subscriptions.values()].filter((row) =>
          Object.entries(where).every(([k, v]) => row[k] === v),
        );
        return sortDesc(rows)[0] ?? null;
      },
      findMany: async ({ where, take }: any = {}) => {
        const rows = [...state.subscriptions.values()].filter((row) => {
          if (!where) return true;
          return Object.entries(where).every(([k, v]: [string, any]) => {
            if (v && typeof v === 'object' && 'not' in v) return row[k] !== v.not;
            return row[k] === v;
          });
        });
        const sorted = sortDesc(rows);
        return take ? sorted.slice(0, take) : sorted;
      },
      update: async ({ where, data }: any) => {
        const existing = state.subscriptions.get(where.id);
        if (!existing) throw new Error(`Subscription ${where.id} not found`);
        const updated = { ...existing, ...data, updatedAt: new Date() };
        state.subscriptions.set(where.id, updated);
        return updated;
      },
    },
    vipPayment: {
      create: async ({ data }: any) => {
        const now = new Date();
        const row = {
          id: nextId('pay'),
          kind: 'SUBSCRIPTION',
          status: 'PENDING',
          providerRef: null,
          failureReason: null,
          periodStart: null,
          periodEnd: null,
          paidAt: null,
          ...data,
          createdAt: now,
          updatedAt: now,
        };
        state.payments.set(row.id, row);
        return row;
      },
      findUnique: async ({ where }: any) => state.payments.get(where.id) ?? null,
      findFirst: async ({ where }: any) => {
        const rows = [...state.payments.values()].filter((row) =>
          Object.entries(where).every(([k, v]) => row[k] === v),
        );
        return sortDesc(rows)[0] ?? null;
      },
      findMany: async ({ where, take, skip = 0 }: any = {}) => {
        const rows = [...state.payments.values()].filter((row) => {
          if (!where) return true;
          return Object.entries(where).every(([k, v]) => row[k] === v);
        });
        const sorted = sortDesc(rows);
        return take ? sorted.slice(skip, skip + take) : sorted.slice(skip);
      },
      count: async ({ where }: any = {}) => {
        return [...state.payments.values()].filter((row) => {
          if (!where) return true;
          return Object.entries(where).every(([k, v]) => row[k] === v);
        }).length;
      },
      update: async ({ where, data }: any) => {
        const existing = state.payments.get(where.id);
        if (!existing) throw new Error(`Payment ${where.id} not found`);
        const updated = { ...existing, ...data, updatedAt: new Date() };
        state.payments.set(where.id, updated);
        return updated;
      },
    },
  };
  return prisma;
}

function signStripe(rawBody: Buffer, secret: string, ts = Math.floor(Date.now() / 1000)) {
  const sig = createHmac('sha256', secret).update(`${ts}.${rawBody.toString('utf8')}`).digest('hex');
  return `t=${ts},v1=${sig}`;
}

describe('VipService (Module 11)', () => {
  const savedEnv: Record<string, string | undefined> = {};

  beforeEach(() => {
    for (const key of ENV_KEYS) {
      savedEnv[key] = process.env[key];
      delete process.env[key];
    }
  });

  afterEach(() => {
    for (const key of ENV_KEYS) {
      if (savedEnv[key] === undefined) delete process.env[key];
      else process.env[key] = savedEnv[key];
    }
    jest.restoreAllMocks();
  });

  it('defines the 4 required plans and 6 benefits', () => {
    expect(VIP_PLANS.map((p) => p.name)).toEqual(['Basic', 'Silver', 'Gold', 'Premium']);
    expect(VIP_BENEFITS.map((b) => b.title)).toEqual([
      'VIP badge',
      'Profile visibility boost',
      'Advanced discovery filters',
      'Additional profile customisation',
      'Exclusive gifts',
      'Additional daily matching opportunities',
    ]);
    expect(findVipPlan('gold')?.id).toBe('GOLD');
    expect(canUpgradeTo('BASIC', 'SILVER')).toBe(true);
    expect(canUpgradeTo('GOLD', 'SILVER')).toBe(false);
    expect(computeEntitlements(null).dailyMatchLimit).toBe(FREE_DAILY_MATCH_LIMIT);
    expect(computeEntitlements('PREMIUM').unlimitedDailyMatches).toBe(true);
  });

  it('returns 503 honestly when Stripe is unconfigured without creating rows', async () => {
    const prisma = createMemoryPrisma();
    const service = new VipService(prisma, new PaymentGatewaysService());

    await expect(service.subscribe('u1', { planId: 'GOLD' })).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
    expect(prisma._state.subscriptions.size).toBe(0);
    expect(prisma._state.payments.size).toBe(0);
  });

  it('creates pending Stripe Checkout order and activates via signed webhook', async () => {
    process.env.STRIPE_SECRET_KEY = 'sk_test_123';
    process.env.STRIPE_WEBHOOK_SECRET = 'whsec_test_123';
    process.env.WEB_APP_URL = 'https://pulse.example';

    jest.spyOn(global, 'fetch').mockResolvedValue({
      ok: true,
      status: 200,
      json: async () => ({ id: 'cs_test_vip_1', url: 'https://checkout.stripe.com/c/pay/cs_test_vip_1' }),
    } as any);

    const prisma = createMemoryPrisma();
    prisma._state.profiles.set('u1', { userId: 'u1', profileTheme: 'default', profileFrame: 'none' });
    const service = new VipService(prisma, new PaymentGatewaysService());

    const order = await service.subscribe('u1', { planId: 'SILVER' });
    expect(order.checkoutUrl).toContain('cs_test_vip_1');
    expect(order.subscription.status).toBe('PENDING');

    const payload = Buffer.from(
      JSON.stringify({
        type: 'checkout.session.completed',
        data: {
          object: {
            id: 'cs_test_vip_1',
            payment_status: 'paid',
            amount_total: order.payment.amountCents,
            currency: 'usd',
            metadata: {
              subscriptionId: order.subscription.id,
              paymentId: order.payment.id,
            },
          },
        },
      }),
      'utf8',
    );
    const sig = signStripe(payload, 'whsec_test_123');
    const webhookRes = await service.handleStripeWebhook(payload, sig);
    expect(webhookRes.handled).toBe(true);

    // Replaying webhook is idempotent.
    const replay = await service.handleStripeWebhook(payload, sig);
    expect(replay.alreadyProcessed).toBe(true);

    const subView = await service.getSubscription('u1');
    expect(subView.isVip).toBe(true);
    expect(subView.currentPlan.id).toBe('SILVER');
    expect(subView.renewalDate).toBeTruthy();
    expect(subView.expiryDate).toBeTruthy();
    expect(subView.paymentHistory[0].status).toBe('PAID');

    // Duplicate subscribe on same plan is rejected.
    await expect(service.subscribe('u1', { planId: 'SILVER' })).rejects.toBeInstanceOf(
      ConflictException,
    );
  });

  it('supports upgrade superseding old active subscription and cancel/resume', async () => {
    process.env.STRIPE_SECRET_KEY = 'sk_test_123';
    process.env.STRIPE_WEBHOOK_SECRET = 'whsec_test_123';

    const prisma = createMemoryPrisma();
    const service = new VipService(prisma, new PaymentGatewaysService());
    const futureEnd = new Date(Date.now() + 20 * 24 * 60 * 60 * 1000);
    const basic = await prisma.vipSubscription.create({
      data: {
        userId: 'u1',
        planId: 'BASIC',
        planName: 'Basic',
        priceCents: 499,
        currency: 'USD',
        billingCycleDays: 30,
        status: 'ACTIVE',
        provider: 'WEB_GATEWAY',
        reference: 'VIP-OLD',
        startedAt: new Date(),
        currentPeriodEnd: futureEnd,
        expiresAt: futureEnd,
        renewalDate: futureEnd,
        autoRenew: true,
        cancelAtPeriodEnd: false,
      },
    });

    await expect(service.upgradeSubscription('u1', { planId: 'BASIC' })).rejects.toBeInstanceOf(
      BadRequestException,
    );

    jest.spyOn(global, 'fetch').mockResolvedValue({
      ok: true,
      status: 200,
      json: async () => ({ id: 'cs_up_1', url: 'https://checkout.stripe.com/c/pay/cs_up_1' }),
    } as any);

    const upgrade = await service.upgradeSubscription('u1', { planId: 'GOLD' });
    expect(upgrade.payment.kind).toBe('UPGRADE');
    expect(upgrade.payment.amountCents).toBeLessThan(1999);

    const event = {
      type: 'checkout.session.completed',
      data: {
        object: {
          id: 'cs_up_1',
          payment_status: 'paid',
          amount_total: upgrade.payment.amountCents,
          currency: 'usd',
          metadata: {
            subscriptionId: upgrade.subscription.id,
            paymentId: upgrade.payment.id,
          },
        },
      },
    };
    await service.handleStripeVipEvent(event);

    const oldAfter = await prisma.vipSubscription.findUnique({ where: { id: basic.id } });
    expect(oldAfter.status).toBe('CANCELLED');

    // Cancel keeps benefits until period end and clears renewalDate.
    const cancelRes = await service.cancelSubscription('u1');
    expect(cancelRes.cancelled).toBe(true);
    expect(cancelRes.subscription.cancelAtPeriodEnd).toBe(true);
    expect(cancelRes.subscription.renewalDate).toBeNull();

    // Resume restores auto-renewal.
    const resumeRes = await service.resumeSubscription('u1');
    expect(resumeRes.resumed).toBe(true);
    expect(resumeRes.subscription.renewalDate).toBeTruthy();

    await expect(service.cancelSubscription('unknown-user')).rejects.toBeInstanceOf(
      NotFoundException,
    );
  });

  it('enforces tier gating for profile customisation', async () => {
    const prisma = createMemoryPrisma();
    prisma._state.profiles.set('u1', { userId: 'u1', profileTheme: 'default', profileFrame: 'none' });
    const service = new VipService(prisma, new PaymentGatewaysService());

    // Free user cannot use Silver theme.
    await expect(
      service.updateCustomisation('u1', { profileTheme: 'midnight' }),
    ).rejects.toBeInstanceOf(ForbiddenException);

    // Activate Silver plan.
    const end = new Date(Date.now() + 10 * 24 * 60 * 60 * 1000);
    await prisma.vipSubscription.create({
      data: {
        userId: 'u1',
        planId: 'SILVER',
        planName: 'Silver',
        priceCents: 999,
        currency: 'USD',
        billingCycleDays: 30,
        status: 'ACTIVE',
        provider: 'WEB_GATEWAY',
        reference: 'VIP-SILVER',
        startedAt: new Date(),
        currentPeriodEnd: end,
        expiresAt: end,
        renewalDate: end,
        autoRenew: true,
        cancelAtPeriodEnd: false,
      },
    });

    const saved = await service.updateCustomisation('u1', {
      profileTheme: 'midnight',
      profileFrame: 'silver_glow',
    });
    expect(saved.profileTheme).toBe('midnight');
    expect(saved.profileFrame).toBe('silver_glow');

    // Silver still cannot equip Gold-only frame.
    await expect(
      service.updateCustomisation('u1', { profileFrame: 'gold_crown' }),
    ).rejects.toBeInstanceOf(ForbiddenException);
  });
});
