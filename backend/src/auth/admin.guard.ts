import {
  CanActivate,
  ExecutionContext,
  ForbiddenException,
  Injectable,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

/**
 * Second guard after JwtAuthGuard: reads the user's current role from the
 * database so a role change (or account suspension) takes effect immediately
 * without waiting for the access token to expire.
 */
@Injectable()
export class AdminGuard implements CanActivate {
  constructor(private readonly prisma: PrismaService) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest();
    const userId = request?.user?.userId;
    if (typeof userId !== 'string' || !userId) {
      throw new ForbiddenException('Admin access required');
    }
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { role: true, status: true },
    });
    if (!user || (user as any).role !== 'ADMIN' || user.status !== 'ACTIVE') {
      throw new ForbiddenException('Admin access required');
    }
    return true;
  }
}
