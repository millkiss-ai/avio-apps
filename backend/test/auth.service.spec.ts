import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { AuthService } from '../src/auth/auth.service';
import { hashVerificationCode } from '../src/auth/auth.utils';
import { EMAIL_NOT_CONFIGURED_MESSAGE } from '../src/auth/email.service';

type Row = Record<string, any>;

function matchesWhere(row: Row, where: Row = {}): boolean {
  for (const [key, value] of Object.entries(where)) {
    if (key === 'OR') {
      if (!value.some((sub: Row) => matchesWhere(row, sub))) return false;
    } else if (row[key] !== value) {
      return false;
    }
  }
  return true;
}

function createFakePrisma() {
  const users = new Map<string, Row>();
  const codes = new Map<string, Row>();
  const refreshTokens: Row[] = [];
  let userSeq = 0;
  let codeSeq = 0;

  const prisma = {
    users,
    codes,
    refreshTokens,
    user: {
      findFirst: jest.fn(async ({ where }: Row) => {
        for (const user of users.values()) {
          if (matchesWhere(user, where)) return { ...user };
        }
        return null;
      }),
      findUnique: jest.fn(async ({ where }: Row) => {
        for (const user of users.values()) {
          if (matchesWhere(user, where)) return { ...user };
        }
        return null;
      }),
      create: jest.fn(async ({ data }: Row) => {
        for (const user of users.values()) {
          if (user.email && user.email === data.email) throw { code: 'P2002' };
          if (user.username === data.username) throw { code: 'P2002' };
          if (data.phone && user.phone === data.phone) throw { code: 'P2002' };
        }
        const id = `u-${++userSeq}`;
        const user = {
          id,
          status: 'ACTIVE',
          emailVerified: data.emailVerified ?? false,
          createdAt: new Date(),
          ...data,
        };
        users.set(id, user);
        return { ...user };
      }),
      update: jest.fn(async ({ where, data }: Row) => {
        const user = users.get(where.id);
        if (!user) throw new Error('User not found');
        Object.assign(user, data);
        return { ...user };
      }),
      delete: jest.fn(async ({ where }: Row) => {
        const user = users.get(where.id);
        if (!user) throw new Error('User not found');
        users.delete(where.id);
        for (const [userId, code] of codes.entries()) {
          if (code.userId === where.id) codes.delete(userId);
        }
        return { ...user };
      }),
    },
    emailVerificationCode: {
      findUnique: jest.fn(async ({ where }: Row) => {
        const code = codes.get(where.userId);
        return code ? { ...code } : null;
      }),
      create: jest.fn(async ({ data }: Row) => {
        if (codes.has(data.userId)) throw { code: 'P2002' };
        const id = `c-${++codeSeq}`;
        const code = {
          id,
          attempts: 0,
          sentAt: new Date(),
          createdAt: new Date(),
          ...data,
        };
        codes.set(data.userId, code);
        return { ...code };
      }),
      update: jest.fn(async ({ where, data }: Row) => {
        for (const code of codes.values()) {
          if (code.id === where.id) {
            Object.assign(code, data);
            return { ...code };
          }
        }
        throw new Error('Code not found');
      }),
      upsert: jest.fn(async ({ where, create, update }: Row) => {
        const existing = codes.get(where.userId);
        if (existing) {
          Object.assign(existing, update);
          return { ...existing };
        }
        const id = `c-${++codeSeq}`;
        const code = {
          id,
          attempts: 0,
          createdAt: new Date(),
          ...create,
        };
        codes.set(where.userId, code);
        return { ...code };
      }),
      deleteMany: jest.fn(async ({ where }: Row) => {
        let count = 0;
        for (const [userId, code] of codes.entries()) {
          if (matchesWhere(code, where)) {
            codes.delete(userId);
            count += 1;
          }
        }
        return { count };
      }),
    },
    refreshToken: {
      create: jest.fn(async ({ data }: Row) => {
        const row = { id: `rt-${refreshTokens.length + 1}`, ...data };
        refreshTokens.push(row);
        return row;
      }),
      findUnique: jest.fn(async ({ where }: Row) => {
        return refreshTokens.find((row) => row.tokenHash === where.tokenHash) ?? null;
      }),
      update: jest.fn(async ({ where, data }: Row) => {
        const row = refreshTokens.find((item) => item.id === where.id);
        if (!row) throw new Error('Refresh token not found');
        Object.assign(row, data);
        return row;
      }),
    },
  };
  return prisma;
}

function setup() {
  jest.useFakeTimers();
  jest.setSystemTime(new Date('2026-12-24T10:00:00.000Z'));
  const prisma = createFakePrisma();
  const jwt = { signAsync: jest.fn(async () => 'access-token') } as any;
  const email = {
    isConfigured: jest.fn(() => true),
    sendVerificationCode: jest.fn(async () => undefined),
  } as any;
  const service = new AuthService(prisma as any, jwt, email);
  return { prisma, jwt, email, service };
}

const validRegistration = {
  fullName: 'New Person',
  username: 'newperson',
  email: 'New.Person@Example.com',
  password: 'Pulse!123',
  dateOfBirth: new Date('1995-05-05T00:00:00.000Z').toISOString(),
  country: 'US',
};

describe('AuthService email verification', () => {
  beforeEach(() => {
    delete process.env.EMAIL_VERIFICATION_TTL_MINUTES;
    delete process.env.EMAIL_VERIFICATION_RESEND_COOLDOWN_SECONDS;
    delete process.env.EMAIL_VERIFICATION_MAX_ATTEMPTS;
  });

  afterEach(() => {
    jest.useRealTimers();
  });

  it('requires a valid email address on registration', async () => {
    const { prisma, email, service } = setup();
    await expect(
      service.register({ ...validRegistration, email: '' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.register({ ...validRegistration, email: 'not-an-email' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    expect(prisma.user.create).not.toHaveBeenCalled();
    expect(email.sendVerificationCode).not.toHaveBeenCalled();
  });

  it('refuses registration when SMTP delivery is not configured', async () => {
    const { prisma, email, service } = setup();
    email.isConfigured.mockReturnValue(false);
    const error = await service.register(validRegistration).catch((e) => e);
    expect(error).toBeInstanceOf(ServiceUnavailableException);
    expect(error.message).toBe(EMAIL_NOT_CONFIGURED_MESSAGE);
    expect(prisma.user.create).not.toHaveBeenCalled();
  });

  it('creates an unverified account, stores a hashed expiring code and emails the code', async () => {
    const { prisma, email, service } = setup();
    const result = await service.register(validRegistration);

    expect(result).toEqual({
      requiresEmailVerification: true,
      email: 'new.person@example.com',
      expiresInSeconds: 600,
      resendAfterSeconds: 60,
    });
    expect(result).not.toHaveProperty('accessToken');
    expect(prisma.refreshTokens).toHaveLength(0);

    const user = [...prisma.users.values()][0];
    expect(user.email).toBe('new.person@example.com');
    expect(user.emailVerified).toBe(false);

    expect(email.sendVerificationCode).toHaveBeenCalledTimes(1);
    const [to, code, expiresMinutes] = email.sendVerificationCode.mock.calls[0];
    expect(to).toBe('new.person@example.com');
    expect(code).toMatch(/^\d{6}$/);
    expect(expiresMinutes).toBe(10);

    const stored = prisma.codes.get(user.id)!;
    expect(stored.codeHash).not.toBe(code);
    expect(stored.codeHash).toBe(hashVerificationCode(user.id, code));
    expect(stored.expiresAt.toISOString()).toBe('2026-12-24T10:10:00.000Z');
    expect(stored.attempts).toBe(0);
  });

  it('rolls back the new account when the verification email cannot be sent', async () => {
    const { prisma, email, service } = setup();
    email.sendVerificationCode.mockRejectedValue(
      new ServiceUnavailableException('Could not send the verification email.'),
    );
    await expect(service.register(validRegistration)).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
    expect(prisma.users.size).toBe(0);
    expect(prisma.codes.size).toBe(0);
  });

  it('blocks login for unverified accounts with the verification marker', async () => {
    const { prisma, email, service } = setup();
    await service.register(validRegistration);
    const user = [...prisma.users.values()][0];
    const error = await service
      .login({ identifier: 'new.person@example.com', password: 'Pulse!123' })
      .catch((e) => e);
    expect(error).toBeInstanceOf(ForbiddenException);
    expect(error.getResponse()).toMatchObject({
      code: 'EMAIL_NOT_VERIFIED',
      email: 'new.person@example.com',
      retryAfterSeconds: 60,
    });
    expect(prisma.refreshTokens).toHaveLength(0);
    expect(email.sendVerificationCode).toHaveBeenCalledTimes(1);
  });

  it('verifies the emailed code, marks the email verified and returns a session', async () => {
    const { prisma, email, jwt, service } = setup();
    await service.register(validRegistration);
    const user = [...prisma.users.values()][0];
    const code = email.sendVerificationCode.mock.calls[0][1];

    const result = await service.verifyEmail({ email: 'NEW.PERSON@example.com', code });
    expect(result).toEqual({
      accessToken: 'access-token',
      refreshToken: expect.any(String),
      verified: true,
    });
    expect(jwt.signAsync).toHaveBeenCalledWith(
      { sub: user.id },
      expect.objectContaining({ expiresIn: '15m' }),
    );
    expect(prisma.users.get(user.id)?.emailVerified).toBe(true);
    expect(prisma.users.get(user.id)?.emailVerifiedAt).toBeInstanceOf(Date);
    expect(prisma.codes.size).toBe(0);
    expect(prisma.refreshTokens).toHaveLength(1);

    const session = await service.login({
      identifier: user.email,
      password: 'Pulse!123',
    });
    expect(session.accessToken).toBe('access-token');
  });

  it('rejects wrong codes, increments attempts and locks out after five failures', async () => {
    const { prisma, email, service } = setup();
    await service.register(validRegistration);
    const user = [...prisma.users.values()][0];
    const code = email.sendVerificationCode.mock.calls[0][1];
    const wrongCode = code === '000000' ? '111111' : '000000';

    const first = await service
      .verifyEmail({ email: user.email, code: wrongCode })
      .catch((e) => e);
    expect(first).toBeInstanceOf(BadRequestException);
    expect(first.message).toBe('Incorrect code. 4 attempts remaining.');
    expect(prisma.codes.get(user.id)?.attempts).toBe(1);

    for (let i = 0; i < 4; i += 1) {
      const error = await service
        .verifyEmail({ email: user.email, code: wrongCode })
        .catch((e) => e);
      expect(error).toBeInstanceOf(BadRequestException);
      if (i === 3) {
        expect(error.message).toBe('Too many incorrect attempts. Request a new code.');
      }
    }
    expect(prisma.codes.get(user.id)?.attempts).toBe(5);
    expect(prisma.users.get(user.id)?.emailVerified).toBe(false);

    const correctAfterLockout = await service
      .verifyEmail({ email: user.email, code })
      .catch((e) => e);
    expect(correctAfterLockout).toBeInstanceOf(BadRequestException);
    expect(correctAfterLockout.message).toBe('Too many incorrect attempts. Request a new code.');
  });

  it('rejects expired verification codes', async () => {
    const { prisma, email, service } = setup();
    await service.register(validRegistration);
    const user = [...prisma.users.values()][0];
    const code = email.sendVerificationCode.mock.calls[0][1];

    jest.setSystemTime(new Date('2026-12-24T10:10:01.000Z'));
    const error = await service.verifyEmail({ email: user.email, code }).catch((e) => e);
    expect(error).toBeInstanceOf(BadRequestException);
    expect(error.message).toBe('Verification code expired. Request a new code.');
    expect(prisma.users.get(user.id)?.emailVerified).toBe(false);
  });

  it('enforces the resend cooldown and issues a fresh code once it elapses', async () => {
    const { prisma, email, service } = setup();
    await service.register(validRegistration);
    const user = [...prisma.users.values()][0];
    const firstCode = email.sendVerificationCode.mock.calls[0][1];

    const throttled = await service
      .resendVerification({ email: user.email })
      .catch((e) => e);
    expect(throttled).toBeInstanceOf(HttpException);
    expect(throttled.getStatus()).toBe(429);
    expect(throttled.getResponse()).toMatchObject({
      retryAfterSeconds: 60,
      message: 'Please wait 60 seconds before requesting another code.',
    });
    expect(email.sendVerificationCode).toHaveBeenCalledTimes(1);

    jest.setSystemTime(new Date('2026-12-24T10:01:01.000Z'));
    const result = await service.resendVerification({ email: user.email });
    expect(result).toEqual({
      sent: true,
      email: user.email,
      expiresInSeconds: 600,
      resendAfterSeconds: 60,
    });
    expect(email.sendVerificationCode).toHaveBeenCalledTimes(2);
    const secondCode = email.sendVerificationCode.mock.calls[1][1];
    expect(prisma.codes.get(user.id)?.attempts).toBe(0);
    expect(prisma.codes.get(user.id)?.codeHash).toBe(hashVerificationCode(user.id, secondCode));
    if (secondCode !== firstCode) {
      const oldCode = await service
        .verifyEmail({ email: user.email, code: firstCode })
        .catch((e) => e);
      expect(oldCode).toBeInstanceOf(BadRequestException);
    }
  });

  it('reports unknown and already verified addresses on resend', async () => {
    const { email, service } = setup();
    await expect(
      service.resendVerification({ email: 'nobody@example.com' }),
    ).rejects.toBeInstanceOf(NotFoundException);

    email.isConfigured.mockReturnValue(false);
    await expect(
      service.resendVerification({ email: 'nobody@example.com' }),
    ).rejects.toBeInstanceOf(ServiceUnavailableException);

    email.isConfigured.mockReturnValue(true);
    const passwordHash = await bcrypt.hash('Pulse!123', 4);
    const prisma = (service as any).prisma;
    prisma.users.set('u-verified', {
      id: 'u-verified',
      username: 'verified',
      email: 'verified@example.com',
      passwordHash,
      emailVerified: true,
      status: 'ACTIVE',
      createdAt: new Date(),
    });
    await expect(
      service.resendVerification({ email: 'verified@example.com' }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      service.verifyEmail({ email: 'verified@example.com', code: '123456' }),
    ).rejects.toBeInstanceOf(ConflictException);
  });

  it('respects configurable TTL, cooldown and attempt limits', async () => {
    process.env.EMAIL_VERIFICATION_TTL_MINUTES = '3';
    process.env.EMAIL_VERIFICATION_RESEND_COOLDOWN_SECONDS = '15';
    process.env.EMAIL_VERIFICATION_MAX_ATTEMPTS = '2';
    const { prisma, email, service } = setup();
    const result = await service.register(validRegistration);
    expect(result.expiresInSeconds).toBe(180);
    expect(result.resendAfterSeconds).toBe(15);
    const user = [...prisma.users.values()][0];
    expect(prisma.codes.get(user.id)?.expiresAt.toISOString()).toBe(
      '2026-12-24T10:03:00.000Z',
    );

    jest.setSystemTime(new Date('2026-12-24T10:00:16.000Z'));
    const resent = await service.resendVerification({ email: user.email });
    expect(resent.sent).toBe(true);
    expect(email.sendVerificationCode).toHaveBeenCalledTimes(2);
  });
});
