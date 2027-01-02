import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import { createHash, randomBytes } from 'crypto';
import { PrismaService } from '../prisma/prisma.service';
import {
  codeHashesMatch,
  emailCodeTtlMinutes,
  emailCodeTtlMs,
  emailMaxAttempts,
  emailResendCooldownSeconds,
  generateVerificationCode,
  hashPasswordResetCode,
  hashVerificationCode,
  isValidEmail,
  newPasswordError,
  normalizeEmail,
  passwordResetCodeTtlMinutes,
  passwordResetCodeTtlMs,
  passwordResetMaxAttempts,
  passwordResetResendCooldownSeconds,
} from './auth.utils';
import { EMAIL_NOT_CONFIGURED_MESSAGE, EmailService } from './email.service';

@Injectable()
export class AuthService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly jwt: JwtService,
    private readonly emailService: EmailService,
  ) {}

  private assertEmailDeliveryConfigured() {
    if (!this.emailService.isConfigured()) {
      throw new ServiceUnavailableException(EMAIL_NOT_CONFIGURED_MESSAGE);
    }
  }

  async register(body: {
    fullName?: string;
    username: string;
    gender?: string;
    email?: string;
    phone?: string;
    password: string;
    dateOfBirth?: string;
    country?: string;
  }) {
    const email = normalizeEmail(body.email);
    if (!email || !isValidEmail(email)) {
      throw new BadRequestException('A valid email address is required');
    }
    const username = body.username?.trim();
    if (!username) throw new BadRequestException('Username is required');
    if (typeof body.password !== 'string' || body.password.length === 0) {
      throw new BadRequestException('Password is required');
    }
    const phone = body.phone?.trim() || null;

    const dob = body.dateOfBirth ? new Date(body.dateOfBirth) : undefined;
    if (dob && Number.isNaN(dob.getTime())) {
      throw new BadRequestException('Date of birth is invalid');
    }
    if (dob && this.isUnderage(dob)) {
      throw new ConflictException('You must meet the minimum age requirement');
    }

    this.assertEmailDeliveryConfigured();

    const existing = await this.prisma.user.findFirst({
      where: {
        OR: [
          { email },
          { username },
          ...(phone ? [{ phone }] : []),
        ],
      },
    });
    if (existing) {
      if (existing.email === email && !existing.emailVerified) {
        throw new ConflictException(
          'An unverified account already exists for this email. Request a new code from the verification screen or sign in to continue.',
        );
      }
      throw new ConflictException('Account or username already exists');
    }

    const now = Date.now();
    const ttlMs = emailCodeTtlMs();
    const code = generateVerificationCode();

    let user: { id: string };
    try {
      user = await this.prisma.user.create({
        data: {
          fullName: body.fullName,
          gender: body.gender,
          email,
          phone,
          username,
          passwordHash: await bcrypt.hash(body.password, 12),
          emailVerified: false,
          dateOfBirth: dob,
          country: body.country,
          profile: { create: { displayName: body.fullName?.trim() || username } },
          wallet: { create: { balance: 0 } },
        },
        select: { id: true },
      });
    } catch (error) {
      if (this.isUniqueConstraintError(error)) {
        throw new ConflictException('Account or username already exists');
      }
      throw error;
    }

    try {
      await this.prisma.emailVerificationCode.create({
        data: {
          userId: user.id,
          codeHash: hashVerificationCode(user.id, code),
          expiresAt: new Date(now + ttlMs),
          sentAt: new Date(now),
        },
      });
      await this.emailService.sendVerificationCode(email, code, emailCodeTtlMinutes());
    } catch (error) {
      await this.prisma.user.delete({ where: { id: user.id } }).catch(() => undefined);
      throw error;
    }

    return {
      requiresEmailVerification: true,
      email,
      expiresInSeconds: Math.floor(ttlMs / 1000),
      resendAfterSeconds: emailResendCooldownSeconds(),
    };
  }

  async login(body: { identifier: string; password: string }) {
    const identifier = body.identifier?.trim() ?? '';
    const emailCandidate = normalizeEmail(identifier);
    const user = await this.prisma.user.findFirst({
      where: {
        OR: [
          { email: identifier },
          ...(emailCandidate && emailCandidate !== identifier ? [{ email: emailCandidate }] : []),
          { phone: identifier },
          { username: identifier },
        ],
      },
    });
    if (!user || !(await bcrypt.compare(body.password, user.passwordHash))) {
      throw new UnauthorizedException('Invalid credentials');
    }
    if (!user.emailVerified) {
      const retryAfterSeconds = await this.verificationCooldownRemainingSeconds(user.id);
      throw new ForbiddenException({
        message:
          'Email address is not verified. Enter the code we emailed you or request a new one.',
        code: 'EMAIL_NOT_VERIFIED',
        email: user.email,
        retryAfterSeconds,
      });
    }
    if (user.status !== 'ACTIVE') throw new UnauthorizedException('Account is not active');
    await this.prisma.user.update({ where: { id: user.id }, data: { lastActiveAt: new Date() } });
    return this.issueSession(user.id);
  }

  async verifyEmail(body: { email: string; code: string }) {
    const email = normalizeEmail(body.email);
    if (!email || !isValidEmail(email)) {
      throw new BadRequestException('A valid email address is required');
    }
    const code = String(body.code ?? '').trim();
    if (!/^\d{6}$/.test(code)) {
      throw new BadRequestException('Enter the six-digit code');
    }

    const user = await this.prisma.user.findUnique({ where: { email } });
    if (!user) {
      throw new BadRequestException('Invalid or expired verification code');
    }
    if (user.emailVerified) {
      throw new ConflictException('This email address is already verified. Please sign in.');
    }

    const record = await this.prisma.emailVerificationCode.findUnique({
      where: { userId: user.id },
    });
    if (!record) {
      throw new BadRequestException('Verification code not found. Request a new code.');
    }
    if (record.expiresAt.getTime() <= Date.now()) {
      throw new BadRequestException('Verification code expired. Request a new code.');
    }
    const maxAttempts = emailMaxAttempts();
    if (record.attempts >= maxAttempts) {
      throw new BadRequestException('Too many incorrect attempts. Request a new code.');
    }

    const matches = codeHashesMatch(
      record.codeHash,
      hashVerificationCode(user.id, code),
    );
    if (!matches) {
      const attempts = record.attempts + 1;
      await this.prisma.emailVerificationCode.update({
        where: { id: record.id },
        data: { attempts },
      });
      const remaining = Math.max(0, maxAttempts - attempts);
      if (remaining === 0) {
        throw new BadRequestException('Too many incorrect attempts. Request a new code.');
      }
      throw new BadRequestException(
        `Incorrect code. ${remaining} attempt${remaining === 1 ? '' : 's'} remaining.`,
      );
    }

    await this.prisma.user.update({
      where: { id: user.id },
      data: { emailVerified: true, emailVerifiedAt: new Date(), lastActiveAt: new Date() },
    });
    await this.prisma.emailVerificationCode.deleteMany({ where: { userId: user.id } });
    const session = await this.issueSession(user.id);
    return { ...session, verified: true };
  }

  async resendVerification(body: { email: string }) {
    const email = normalizeEmail(body.email);
    if (!email || !isValidEmail(email)) {
      throw new BadRequestException('A valid email address is required');
    }
    this.assertEmailDeliveryConfigured();

    const user = await this.prisma.user.findUnique({ where: { email } });
    if (!user) throw new NotFoundException('No account uses that email address');
    if (user.emailVerified) {
      throw new BadRequestException('This email address is already verified. Please sign in.');
    }

    const existing = await this.prisma.emailVerificationCode.findUnique({
      where: { userId: user.id },
    });
    const now = Date.now();
    const cooldownMs = emailResendCooldownSeconds() * 1000;
    if (existing && now - existing.sentAt.getTime() < cooldownMs) {
      const retryAfterSeconds = Math.max(
        1,
        Math.ceil((cooldownMs - (now - existing.sentAt.getTime())) / 1000),
      );
      throw new HttpException(
        {
          statusCode: HttpStatus.TOO_MANY_REQUESTS,
          message: `Please wait ${retryAfterSeconds} seconds before requesting another code.`,
          error: 'Too Many Requests',
          retryAfterSeconds,
        },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }

    const ttlMs = emailCodeTtlMs();
    const code = generateVerificationCode();
    const data = {
      codeHash: hashVerificationCode(user.id, code),
      expiresAt: new Date(now + ttlMs),
      attempts: 0,
      sentAt: new Date(now),
    };
    await this.prisma.emailVerificationCode.upsert({
      where: { userId: user.id },
      create: { userId: user.id, ...data },
      update: data,
    });

    try {
      await this.emailService.sendVerificationCode(email, code, emailCodeTtlMinutes());
    } catch (error) {
      if (existing) {
        await this.prisma.emailVerificationCode
          .update({
            where: { id: existing.id },
            data: {
              codeHash: existing.codeHash,
              expiresAt: existing.expiresAt,
              attempts: existing.attempts,
              sentAt: existing.sentAt,
            },
          })
          .catch(() => undefined);
      } else {
        await this.prisma.emailVerificationCode
          .deleteMany({ where: { userId: user.id } })
          .catch(() => undefined);
      }
      throw error;
    }

    return {
      sent: true,
      email,
      expiresInSeconds: Math.floor(ttlMs / 1000),
      resendAfterSeconds: emailResendCooldownSeconds(),
    };
  }

  /**
   * Starts password recovery. The initial response is deliberately the same
   * whether or not an account uses the address; a code is only mailed when the
   * account exists. Resends inside the cooldown return an explicit 429.
   */
  async forgotPassword(body: { email?: string }) {
    const email = normalizeEmail(body?.email);
    if (!email || !isValidEmail(email)) {
      throw new BadRequestException('A valid email address is required');
    }
    this.assertEmailDeliveryConfigured();

    const ttlMs = passwordResetCodeTtlMs();
    const response = {
      sent: true,
      email,
      expiresInSeconds: Math.floor(ttlMs / 1000),
      resendAfterSeconds: passwordResetResendCooldownSeconds(),
    };

    const user = await this.prisma.user.findUnique({ where: { email } });
    if (!user) return response;

    const existing = await this.prisma.passwordResetCode.findUnique({
      where: { userId: user.id },
    });
    const now = Date.now();
    const cooldownMs = passwordResetResendCooldownSeconds() * 1000;
    if (existing && now - existing.sentAt.getTime() < cooldownMs) {
      const retryAfterSeconds = Math.max(
        1,
        Math.ceil((cooldownMs - (now - existing.sentAt.getTime())) / 1000),
      );
      throw new HttpException(
        {
          statusCode: HttpStatus.TOO_MANY_REQUESTS,
          message: `Please wait ${retryAfterSeconds} seconds before requesting another code.`,
          error: 'Too Many Requests',
          retryAfterSeconds,
        },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }

    const code = generateVerificationCode();
    const data = {
      codeHash: hashPasswordResetCode(user.id, code),
      expiresAt: new Date(now + ttlMs),
      attempts: 0,
      sentAt: new Date(now),
    };
    await this.prisma.passwordResetCode.upsert({
      where: { userId: user.id },
      create: { userId: user.id, ...data },
      update: data,
    });

    try {
      await this.emailService.sendPasswordResetCode(email, code, passwordResetCodeTtlMinutes());
    } catch (error) {
      if (existing) {
        await this.prisma.passwordResetCode
          .update({
            where: { id: existing.id },
            data: {
              codeHash: existing.codeHash,
              expiresAt: existing.expiresAt,
              attempts: existing.attempts,
              sentAt: existing.sentAt,
            },
          })
          .catch(() => undefined);
      } else {
        await this.prisma.passwordResetCode
          .deleteMany({ where: { userId: user.id } })
          .catch(() => undefined);
      }
      throw error;
    }

    return response;
  }

  async resetPassword(body: {
    email?: string;
    code?: string;
    newPassword?: string;
    confirmPassword?: string;
  }) {
    const email = normalizeEmail(body?.email);
    if (!email || !isValidEmail(email)) {
      throw new BadRequestException('A valid email address is required');
    }
    const code = String(body?.code ?? '').trim();
    if (!/^\d{6}$/.test(code)) {
      throw new BadRequestException('Enter the six-digit reset code');
    }
    const passwordError = newPasswordError(body?.newPassword);
    if (passwordError) throw new BadRequestException(passwordError);
    if (body?.confirmPassword !== undefined && body.confirmPassword !== body.newPassword) {
      throw new BadRequestException('Passwords do not match');
    }
    const newPassword = body.newPassword as string;

    const user = await this.prisma.user.findUnique({ where: { email } });
    if (!user) {
      throw new BadRequestException('Invalid or expired reset code');
    }
    const record = await this.prisma.passwordResetCode.findUnique({
      where: { userId: user.id },
    });
    if (!record) {
      throw new BadRequestException('Reset code not found. Request a new code.');
    }
    if (record.expiresAt.getTime() <= Date.now()) {
      throw new BadRequestException('Reset code expired. Request a new code.');
    }
    const maxAttempts = passwordResetMaxAttempts();
    if (record.attempts >= maxAttempts) {
      throw new BadRequestException('Too many incorrect attempts. Request a new code.');
    }

    const matches = codeHashesMatch(record.codeHash, hashPasswordResetCode(user.id, code));
    if (!matches) {
      const attempts = record.attempts + 1;
      await this.prisma.passwordResetCode.update({
        where: { id: record.id },
        data: { attempts },
      });
      const remaining = Math.max(0, maxAttempts - attempts);
      if (remaining === 0) {
        throw new BadRequestException('Too many incorrect attempts. Request a new code.');
      }
      throw new BadRequestException(
        `Incorrect code. ${remaining} attempt${remaining === 1 ? '' : 's'} remaining.`,
      );
    }

    // Consume the code before changing credentials so concurrent requests
    // cannot reuse the same code.
    const consumed = await this.prisma.passwordResetCode.deleteMany({
      where: { id: record.id, userId: user.id },
    });
    if (consumed.count !== 1) {
      throw new BadRequestException('Reset code not found. Request a new code.');
    }

    const passwordHash = await bcrypt.hash(newPassword, 12);
    const now = new Date();
    await this.prisma.$transaction([
      this.prisma.user.update({
        where: { id: user.id },
        data: {
          passwordHash,
          ...(user.emailVerified
            ? {}
            : { emailVerified: true, emailVerifiedAt: now }),
        },
      }),
      this.prisma.refreshToken.updateMany({
        where: { userId: user.id, revokedAt: null },
        data: { revokedAt: now },
      }),
      this.prisma.emailVerificationCode.deleteMany({ where: { userId: user.id } }),
    ]);

    return { reset: true };
  }

  async me(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { profile: true, wallet: true },
    });
    if (!user) throw new UnauthorizedException('Account not found');
    await this.prisma.user
      .update({ where: { id: userId }, data: { lastActiveAt: new Date() } })
      .catch(() => undefined);
    const {
      passwordHash: _passwordHash,
      emailVerificationCode: _emailVerificationCode,
      passwordResetCode: _passwordResetCode,
      ...safeUser
    } = user as typeof user & {
      emailVerificationCode?: unknown;
      passwordResetCode?: unknown;
    };
    return {
      ...safeUser,
      wallet: safeUser.wallet
        ? { ...safeUser.wallet, balance: safeUser.wallet.balance.toString() }
        : null,
    };
  }

  async refresh(refreshToken: string) {
    const tokenHash = createHash('sha256').update(refreshToken).digest('hex');
    const stored = await this.prisma.refreshToken.findUnique({ where: { tokenHash } });
    if (!stored || stored.revokedAt || stored.expiresAt < new Date()) {
      throw new UnauthorizedException('Refresh token is invalid');
    }
    await this.prisma.refreshToken.update({ where: { id: stored.id }, data: { revokedAt: new Date() } });
    return this.issueSession(stored.userId);
  }

  private async verificationCooldownRemainingSeconds(userId: string): Promise<number> {
    const record = await this.prisma.emailVerificationCode.findUnique({ where: { userId } });
    if (!record) return 0;
    const remainingMs = emailResendCooldownSeconds() * 1000 - (Date.now() - record.sentAt.getTime());
    return Math.max(0, Math.ceil(remainingMs / 1000));
  }

  private isUniqueConstraintError(error: unknown): boolean {
    return (
      typeof error === 'object' &&
      error !== null &&
      'code' in error &&
      (error as { code?: string }).code === 'P2002'
    );
  }

  private async issueSession(userId: string) {
    const accessToken = await this.jwt.signAsync(
      { sub: userId },
      { secret: process.env.JWT_ACCESS_SECRET ?? 'development-access-secret', expiresIn: '15m' },
    );
    const refreshToken = randomBytes(48).toString('hex');
    const tokenHash = createHash('sha256').update(refreshToken).digest('hex');
    await this.prisma.refreshToken.create({
      data: { userId, tokenHash, expiresAt: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000) },
    });
    return { accessToken, refreshToken };
  }

  private isUnderage(dateOfBirth: Date) {
    const cutoff = new Date();
    cutoff.setFullYear(cutoff.getFullYear() - 13);
    return dateOfBirth > cutoff;
  }
}
