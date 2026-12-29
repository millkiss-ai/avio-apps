import { Controller, Get, Param, Query, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { RankingsService } from './rankings.service';

@UseGuards(JwtAuthGuard)
@Controller('rankings')
export class RankingsController {
  constructor(private readonly rankings: RankingsService) {}

  /** Page 46: Top users, popular users, top gift receivers, most active users and VIP members. */
  @Get('dashboard')
  dashboard(@Req() req: any, @Query('limit') limit?: string) {
    const parsed = limit ? Number(limit) : 5;
    return this.rankings.getDashboard(
      req.user.userId,
      Number.isFinite(parsed) ? parsed : 5,
    );
  }

  /** Page 47: Signed-in user's rank, XP, history, badges and next rank requirements. */
  @Get('me')
  me(@Req() req: any) {
    return this.rankings.getMyRanking(req.user.userId);
  }

  /** Page 47: Another user's ranking details. */
  @Get('users/:username')
  userRanking(@Req() req: any, @Param('username') username: string) {
    return this.rankings.getUserRankingByUsername(req.user.userId, username);
  }

  /** Page 48: Daily, weekly, monthly, global and country leaderboards. */
  @Get('leaderboards')
  leaderboards(@Req() req: any, @Query() query: Record<string, string>) {
    return this.rankings.getLeaderboard(req.user.userId, query ?? {});
  }
}
