import { ConflictException, Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import { createHash, randomBytes } from 'crypto';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class AuthService {
  constructor(private readonly prisma: PrismaService, private readonly jwt: JwtService) {}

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
    if (!body.email && !body.phone) throw new ConflictException('Email or phone is required');
    const existing = await this.prisma.user.findFirst({
      where: { OR: [{ email: body.email }, { phone: body.phone }, { username: body.username }] },
    });
    if (existing) throw new ConflictException('Account or username already exists');

    const dob = body.dateOfBirth ? new Date(body.dateOfBirth) : undefined;
    if (dob && this.isUnderage(dob)) throw new ConflictException('You must meet the minimum age requirement');

    const user = await this.prisma.user.create({
      data: {
        fullName: body.fullName,
        gender: body.gender,
        email: body.email,
        phone: body.phone,
        username: body.username,
        passwordHash: await bcrypt.hash(body.password, 12),
        dateOfBirth: dob,
        country: body.country,
        profile: { create: { displayName: body.fullName?.trim() || body.username } },
        wallet: { create: { balance: 0 } },
      },
      include: { profile: true },
    });
    return this.issueSession(user.id);
  }

  async login(body: { identifier: string; password: string }) {
    const user = await this.prisma.user.findFirst({
      where: { OR: [{ email: body.identifier }, { phone: body.identifier }, { username: body.identifier }] },
    });
    if (!user || !(await bcrypt.compare(body.password, user.passwordHash))) {
      throw new UnauthorizedException('Invalid credentials');
    }
    if (user.status !== 'ACTIVE') throw new UnauthorizedException('Account is not active');
    await this.prisma.user.update({ where: { id: user.id }, data: { lastActiveAt: new Date() } });
    return this.issueSession(user.id);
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
    const { passwordHash: _passwordHash, ...safeUser } = user;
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
