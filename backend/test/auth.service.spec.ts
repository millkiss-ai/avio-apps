import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  NotFoundException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { AuthService } from '../src/auth/auth.service';
import {
  hashPasswordResetCode,
  hashVerificationCode,
} from '../src/auth/auth.utils';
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
  const resetCodes = new Map<string, Row>();
  const refreshTokens: Row[] = [];
  let userSeq = 0;
  let codeSeq = 0;
  let resetCodeSeq = 0;

  const prisma = {
    users,
    codes,
    resetCodes,
    refreshTokens,
    $transaction: jest.fn(async (operations: Promise<unknown>[]) =>
      Promise.all(operations),
    ),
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
    passwordResetCode: {
      findUnique: jest.fn(async ({ where }: Row) => {
        const code = resetCodes.get(where.userId);
        return code ? { ...code } : null;
      }),
      create: jest.fn(async ({ data }: Row) => {
        if (resetCodes.has(data.userId)) throw { code: 'P2002' };
        const id = `prc-${++resetCodeSeq}`;
        const code = {
          id,
          attempts: 0,
          sentAt: new Date(),
          createdAt: new Date(),
          ...data,
        };
        resetCodes.set(data.userId, code);
        return { ...code };
      }),
      update: jest.fn(async ({ where, data }: Row) => {
        for (const code of resetCodes.values()) {
          if (code.id === where.id) {
            Object.assign(code, data);
            return { ...code };
          }
        }
        throw new Error('Reset code not found');
      }),
      upsert: jest.fn(async ({ where, create, update }: Row) => {
        const existing = resetCodes.get(where.userId);
        if (existing) {
          Object.assign(existing, update);
          return { ...existing };
        }
        const id = `prc-${++resetCodeSeq}`;
        const code = {
          id,
          attempts: 0,
          createdAt: new Date(),
          ...create,
        };
        resetCodes.set(where.userId, code);
        return { ...code };
      }),
      deleteMany: jest.fn(async ({ where }: Row) => {
        let count = 0;
        for (const [userId, code] of resetCodes.entries()) {
          if (matchesWhere(code, where)) {
            resetCodes.delete(userId);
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
      updateMany: jest.fn(async ({ where, data }: Row) => {
        let count = 0;
        for (const row of refreshTokens) {
          if (matchesWhere(row, where)) {
            Object.assign(row, data);
            count += 1;
          }
        }
        return { count };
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
    sendPasswordResetCode: jest.fn(async () => undefined),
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

describe('AuthService password recovery', () => {
  beforeEach(() => {
    delete process.env.PASSWORD_RESET_TTL_MINUTES;
    delete process.env.PASSWORD_RESET_RESEND_COOLDOWN_SECONDS;
    delete process.env.PASSWORD_RESET_MAX_ATTEMPTS;
    delete process.env.EMAIL_VERIFICATION_TTL_MINUTES;
    delete process.env.EMAIL_VERIFICATION_RESEND_COOLDOWN_SECONDS;
    delete process.env.EMAIL_VERIFICATION_MAX_ATTEMPTS;
  });

  afterEach(() => {
    jest.useRealTimers();
  });

  async function addUser(
    prisma: ReturnType<typeof createFakePrisma>,
    options: {
      id?: string;
      username?: string;
      email?: string;
      password?: string;
      emailVerified?: boolean;
    } = {},
  ) {
    const id = options.id ?? 'u-reset';
    const username = options.username ?? 'resetuser';
    const email = options.email ?? `${username}@example.com`;
    const password = options.password ?? 'Pulse!123';
    const user = {
      id,
      username,
      email,
      passwordHash: await bcrypt.hash(password, 4),
      emailVerified: options.emailVerified ?? true,
      emailVerifiedAt: (options.emailVerified ?? true) ? new Date() : null,
      status: 'ACTIVE',
      createdAt: new Date(),
    };
    prisma.users.set(id, user);
    return user;
  }

  function wrongCodeFor(code: string): string {
    return code === '000000' ? '111111' : '000000';
  }

  it('validates the email and refuses honestly when SMTP is not configured', async () => {
    const { email, service } = setup();
    await expect(
      service.forgotPassword({ email: 'not-an-email' }),
    ).rejects.toBeInstanceOf(BadRequestException);

    email.isConfigured.mockReturnValue(false);
    const error = await service
      .forgotPassword({ email: 'nova@example.com' })
      .catch((e) => e);
    expect(error).toBeInstanceOf(ServiceUnavailableException);
    expect(error.message).toBe(EMAIL_NOT_CONFIGURED_MESSAGE);
    expect(email.sendPasswordResetCode).not.toHaveBeenCalled();
  });

  it('returns the same generic response for unknown emails without sending mail', async () => {
    const { prisma, email, service } = setup();
    const result = await service.forgotPassword({ email: 'Nobody@Example.com' });

    expect(result).toEqual({
      sent: true,
      email: 'nobody@example.com',
      expiresInSeconds: 600,
      resendAfterSeconds: 60,
    });
    expect(email.sendPasswordResetCode).not.toHaveBeenCalled();
    expect(prisma.resetCodes.size).toBe(0);
  });

  it('stores a hashed expiring reset code and emails the six-digit code', async () => {
    const { prisma, email, service } = setup();
    const user = await addUser(prisma, { email: 'nova@example.com' });

    const result = await service.forgotPassword({ email: 'NOVA@EXAMPLE.COM' });

    expect(result).toEqual({
      sent: true,
      email: 'nova@example.com',
      expiresInSeconds: 600,
      resendAfterSeconds: 60,
    });
    expect(email.sendPasswordResetCode).toHaveBeenCalledTimes(1);
    const [to, code, expiresMinutes] = email.sendPasswordResetCode.mock.calls[0];
    expect(to).toBe('nova@example.com');
    expect(code).toMatch(/^\d{6}$/);
    expect(expiresMinutes).toBe(10);

    const stored = prisma.resetCodes.get(user.id)!;
    expect(stored.codeHash).not.toBe(code);
    expect(stored.codeHash).toBe(hashPasswordResetCode(user.id, code));
    expect(stored.codeHash).not.toBe(hashVerificationCode(user.id, code));
    expect(stored.expiresAt.toISOString()).toBe('2026-12-24T10:10:00.000Z');
    expect(stored.attempts).toBe(0);
    expect(prisma.users.get(user.id)?.passwordHash).toBe(user.passwordHash);
  });

  it('enforces the resend cooldown and replaces the code after it elapses', async () => {
    const { prisma, email, service } = setup();
    const user = await addUser(prisma);

    await service.forgotPassword({ email: user.email });
    const firstCode = email.sendPasswordResetCode.mock.calls[0][1];

    const throttled = await service
      .forgotPassword({ email: user.email })
      .catch((e) => e);
    expect(throttled).toBeInstanceOf(HttpException);
    expect(throttled.getStatus()).toBe(429);
    expect(throttled.getResponse()).toMatchObject({
      retryAfterSeconds: 60,
      message: 'Please wait 60 seconds before requesting another code.',
    });
    expect(email.sendPasswordResetCode).toHaveBeenCalledTimes(1);

    jest.setSystemTime(new Date('2026-12-24T10:01:01.000Z'));
    await service.forgotPassword({ email: user.email });
    expect(email.sendPasswordResetCode).toHaveBeenCalledTimes(2);
    const secondCode = email.sendPasswordResetCode.mock.calls[1][1];
    expect(prisma.resetCodes.get(user.id)?.attempts).toBe(0);
    expect(prisma.resetCodes.get(user.id)?.codeHash).toBe(
      hashPasswordResetCode(user.id, secondCode),
    );
    expect(prisma.resetCodes.get(user.id)?.sentAt.toISOString()).toBe(
      '2026-12-24T10:01:01.000Z',
    );
    if (secondCode !== firstCode) {
      const oldCode = await service
        .resetPassword({
          email: user.email,
          code: firstCode,
          newPassword: 'NewPulse!456',
        })
        .catch((e) => e);
      expect(oldCode).toBeInstanceOf(BadRequestException);
    }
  });

  it('keeps the previous reset code when the replacement email cannot be sent', async () => {
    const { prisma, email, service } = setup();
    const user = await addUser(prisma);
    await service.forgotPassword({ email: user.email });
    const original = { ...prisma.resetCodes.get(user.id)! };

    jest.setSystemTime(new Date('2026-12-24T10:01:01.000Z'));
    email.sendPasswordResetCode.mockRejectedValueOnce(
      new ServiceUnavailableException('Could not send the password reset email.'),
    );
    await expect(service.forgotPassword({ email: user.email })).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );

    const stored = prisma.resetCodes.get(user.id)!;
    expect(stored.codeHash).toBe(original.codeHash);
    expect(stored.expiresAt.toISOString()).toBe(original.expiresAt.toISOString());
    expect(stored.sentAt.toISOString()).toBe(original.sentAt.toISOString());
  });

  it('removes a first-time reset code when the email cannot be sent', async () => {
    const { prisma, email, service } = setup();
    const user = await addUser(prisma);
    email.sendPasswordResetCode.mockRejectedValueOnce(
      new ServiceUnavailableException('Could not send the password reset email.'),
    );
    await expect(service.forgotPassword({ email: user.email })).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
    expect(prisma.resetCodes.has(user.id)).toBe(false);
  });

  it('validates reset input before looking up the account', async () => {
    const { service } = setup();
    await expect(
      service.resetPassword({ email: 'bad', code: '123456', newPassword: 'NewPulse!456' }),
    ).rejects.toThrow('A valid email address is required');
    await expect(
      service.resetPassword({ email: 'nova@example.com', code: '12345', newPassword: 'NewPulse!456' }),
    ).rejects.toThrow('Enter the six-digit reset code');
    await expect(
      service.resetPassword({ email: 'nova@example.com', code: '123456', newPassword: 'short' }),
    ).rejects.toThrow('New password must be at least 8 characters');
    await expect(
      service.resetPassword({
        email: 'nova@example.com',
        code: '123456',
        newPassword: 'NewPulse!456',
        confirmPassword: 'Different!456',
      }),
    ).rejects.toThrow('Passwords do not match');
  });

  it('rejects unknown emails and missing reset codes with safe errors', async () => {
    const { service } = setup();
    const unknown = await service
      .resetPassword({
        email: 'nobody@example.com',
        code: '123456',
        newPassword: 'NewPulse!456',
      })
      .catch((e) => e);
    expect(unknown).toBeInstanceOf(BadRequestException);
    expect(unknown.message).toBe('Invalid or expired reset code');

    const { prisma } = setup();
    const fresh = new AuthService(prisma as any, { signAsync: jest.fn() } as any, {
      isConfigured: () => true,
      sendPasswordResetCode: jest.fn(),
    } as any);
    const user = await addUser(prisma);
    const missing = await fresh
      .resetPassword({
        email: user.email,
        code: '123456',
        newPassword: 'NewPulse!456',
      })
      .catch((e) => e);
    expect(missing).toBeInstanceOf(BadRequestException);
    expect(missing.message).toBe('Reset code not found. Request a new code.');
  });

  it('rejects expired reset codes', async () => {
    const { prisma, email, service } = setup();
    const user = await addUser(prisma);
    await service.forgotPassword({ email: user.email });
    const code = email.sendPasswordResetCode.mock.calls[0][1];

    jest.setSystemTime(new Date('2026-12-24T10:10:01.000Z'));
    const error = await service
      .resetPassword({ email: user.email, code, newPassword: 'NewPulse!456' })
      .catch((e) => e);
    expect(error).toBeInstanceOf(BadRequestException);
    expect(error.message).toBe('Reset code expired. Request a new code.');
    expect(prisma.resetCodes.get(user.id)?.attempts).toBe(0);
  });

  it('counts wrong attempts, locks after five failures and rejects the right code afterwards', async () => {
    const { prisma, email, service } = setup();
    const user = await addUser(prisma);
    await service.forgotPassword({ email: user.email });
    const code = email.sendPasswordResetCode.mock.calls[0][1];
    const wrongCode = wrongCodeFor(code);

    const first = await service
      .resetPassword({ email: user.email, code: wrongCode, newPassword: 'NewPulse!456' })
      .catch((e) => e);
    expect(first).toBeInstanceOf(BadRequestException);
    expect(first.message).toBe('Incorrect code. 4 attempts remaining.');
    expect(prisma.resetCodes.get(user.id)?.attempts).toBe(1);

    for (let i = 0; i < 4; i += 1) {
      const error = await service
        .resetPassword({ email: user.email, code: wrongCode, newPassword: 'NewPulse!456' })
        .catch((e) => e);
      expect(error).toBeInstanceOf(BadRequestException);
      if (i === 3) {
        expect(error.message).toBe('Too many incorrect attempts. Request a new code.');
      }
    }
    expect(prisma.resetCodes.get(user.id)?.attempts).toBe(5);

    const correctAfterLockout = await service
      .resetPassword({ email: user.email, code, newPassword: 'NewPulse!456' })
      .catch((e) => e);
    expect(correctAfterLockout).toBeInstanceOf(BadRequestException);
    expect(correctAfterLockout.message).toBe(
      'Too many incorrect attempts. Request a new code.',
    );
    expect(await bcrypt.compare('Pulse!123', prisma.users.get(user.id)!.passwordHash)).toBe(true);
  });

  it('resets the password once, verifies the email, revokes sessions and allows login with the new password', async () => {
    const { prisma, email, jwt, service } = setup();
    const user = await addUser(prisma, {
      id: 'u-recover',
      username: 'recover',
      email: 'recover@example.com',
      emailVerified: false,
    });
    const oldPasswordHash = user.passwordHash;
    prisma.codes.set(user.id, {
      id: 'c-existing',
      userId: user.id,
      codeHash: 'old-verification-hash',
      expiresAt: new Date('2026-12-24T10:10:00.000Z'),
      attempts: 0,
      sentAt: new Date('2026-12-24T10:00:00.000Z'),
      createdAt: new Date('2026-12-24T10:00:00.000Z'),
    });
    prisma.refreshTokens.push({
      id: 'rt-active',
      userId: user.id,
      tokenHash: 'hash-active',
      expiresAt: new Date('2027-01-23T10:00:00.000Z'),
      revokedAt: null,
    });
    await service.forgotPassword({ email: user.email });
    const code = email.sendPasswordResetCode.mock.calls[0][1];

    const result = await service.resetPassword({
      email: user.email,
      code,
      newPassword: 'NewPulse!456',
      confirmPassword: 'NewPulse!456',
    });
    expect(result).toEqual({ reset: true });

    const updated = prisma.users.get(user.id)!;
    expect(updated.passwordHash).not.toBe(oldPasswordHash);
    expect(await bcrypt.compare('NewPulse!456', updated.passwordHash)).toBe(true);
    expect(await bcrypt.compare('Pulse!123', updated.passwordHash)).toBe(false);
    expect(updated.emailVerified).toBe(true);
    expect(updated.emailVerifiedAt).toBeInstanceOf(Date);
    expect(prisma.resetCodes.has(user.id)).toBe(false);
    expect(prisma.codes.has(user.id)).toBe(false);
    expect(prisma.refreshTokens.find((row) => row.id === 'rt-active')?.revokedAt).toBeInstanceOf(
      Date,
    );

    const oldLogin = await service
      .login({ identifier: user.email, password: 'Pulse!123' })
      .catch((e) => e);
    expect(oldLogin).toBeInstanceOf(UnauthorizedException);

    const newLogin = await service.login({
      identifier: user.email,
      password: 'NewPulse!456',
    });
    expect(newLogin).toEqual({
      accessToken: 'access-token',
      refreshToken: expect.any(String),
    });
    expect(jwt.signAsync).toHaveBeenCalled();

    const reused = await service
      .resetPassword({ email: user.email, code, newPassword: 'Another!789' })
      .catch((e) => e);
    expect(reused).toBeInstanceOf(BadRequestException);
    expect(reused.message).toBe('Reset code not found. Request a new code.');
  });

  it('respects configurable reset TTL, cooldown and attempt limits', async () => {
    process.env.PASSWORD_RESET_TTL_MINUTES = '3';
    process.env.PASSWORD_RESET_RESEND_COOLDOWN_SECONDS = '15';
    process.env.PASSWORD_RESET_MAX_ATTEMPTS = '2';
    const { prisma, email, service } = setup();
    const user = await addUser(prisma);

    const result = await service.forgotPassword({ email: user.email });
    expect(result.expiresInSeconds).toBe(180);
    expect(result.resendAfterSeconds).toBe(15);
    expect(prisma.resetCodes.get(user.id)?.expiresAt.toISOString()).toBe(
      '2026-12-24T10:03:00.000Z',
    );
    const code = email.sendPasswordResetCode.mock.calls[0][1];

    const first = await service
      .resetPassword({
        email: user.email,
        code: wrongCodeFor(code),
        newPassword: 'NewPulse!456',
      })
      .catch((e) => e);
    expect(first.message).toBe('Incorrect code. 1 attempt remaining.');
    const second = await service
      .resetPassword({
        email: user.email,
        code: wrongCodeFor(code),
        newPassword: 'NewPulse!456',
      })
      .catch((e) => e);
    expect(second.message).toBe('Too many incorrect attempts. Request a new code.');

    jest.setSystemTime(new Date('2026-12-24T10:00:16.000Z'));
    const resent = await service.forgotPassword({ email: user.email });
    expect(resent.sent).toBe(true);
    expect(email.sendPasswordResetCode).toHaveBeenCalledTimes(2);
    expect(prisma.resetCodes.get(user.id)?.attempts).toBe(0);
  });
});
