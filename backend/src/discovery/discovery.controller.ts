import { Controller, Get, Post, Query, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { DiscoveryQuery, DiscoveryService } from './discovery.service';

type RawQuery = Record<string, string | string[] | undefined>;

@UseGuards(JwtAuthGuard)
@Controller('discovery')
export class DiscoveryController {
  constructor(private readonly discovery: DiscoveryService) {}

  @Get('options')
  options() {
    return this.discovery.options();
  }

  @Get('people')
  people(@Req() req: any, @Query() query: RawQuery) {
    return this.discovery.people(req.user.userId, this.parse(query));
  }

  @Get('quick-match')
  quickMatch(@Req() req: any, @Query() query: RawQuery) {
    return this.discovery.quickMatch(req.user.userId, this.parse(query));
  }

  @Get('search')
  search(@Req() req: any, @Query() query: RawQuery) {
    return this.discovery.search(req.user.userId, this.parse(query));
  }

  @Post('activity')
  async activity(@Req() req: any) {
    await this.discovery.touchActivity(req.user.userId);
    return { ok: true };
  }

  private parse(query: RawQuery): DiscoveryQuery {
    const str = (value: string | string[] | undefined) => {
      const raw = Array.isArray(value) ? value[0] : value;
      return raw && raw.trim() !== '' ? raw.trim() : undefined;
    };
    const num = (value: string | string[] | undefined) => {
      const raw = str(value);
      if (raw === undefined) return undefined;
      const parsed = Number(raw);
      return Number.isFinite(parsed) ? parsed : undefined;
    };
    const list = (value: string | string[] | undefined) => {
      if (value === undefined) return undefined;
      const raw = Array.isArray(value) ? value : [value];
      const items = raw
        .flatMap((entry) => entry.split(','))
        .map((entry) => entry.trim())
        .filter(Boolean);
      return items.length ? items : undefined;
    };
    const onlineOnly = str(query.onlineOnly);
    return {
      scope: str(query.scope),
      search: str(query.search),
      username: str(query.username),
      gender: str(query.gender),
      age: num(query.age),
      ageMin: num(query.ageMin),
      ageMax: num(query.ageMax),
      country: str(query.country),
      city: str(query.city),
      interests: list(query.interests),
      minRank: num(query.minRank),
      maxDistanceKm: num(query.maxDistanceKm),
      onlineOnly: onlineOnly === 'true' || onlineOnly === '1',
      intent: str(query.intent),
      take: num(query.take),
      skip: num(query.skip),
      exclude: list(query.exclude),
    };
  }
}
