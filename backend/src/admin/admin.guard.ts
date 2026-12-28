import { CanActivate, ExecutionContext, Injectable, ForbiddenException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class AdminGuard implements CanActivate {
  constructor(private readonly prisma: PrismaService, private readonly jwt: JwtService) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest();
    const auth = request.headers?.authorization;
    if (!auth || !auth.startsWith('Bearer ')) throw new ForbiddenException('Admin access required');
    try {
      const payload = this.jwt.verify(auth.slice(7), {
        secret: process.env.JWT_ACCESS_SECRET ?? 'development-access-secret',
      });
      const userId = typeof payload?.sub === 'string' ? payload.sub : null;
      if (!userId) throw new ForbiddenException('Admin access required');
      const user = await this.prisma.user.findUnique({ where: { id: userId }, select: { isAdmin: true, status: true } });
      if (!user || !user.isAdmin || user.status !== 'ACTIVE') throw new ForbiddenException('Admin access required');
      request.user = { userId };
      return true;
    } catch {
      throw new ForbiddenException('Admin access required');
    }
  }
}
