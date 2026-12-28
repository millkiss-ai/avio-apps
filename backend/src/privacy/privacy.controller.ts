import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { PrivacyService } from './privacy.service';

@UseGuards(JwtAuthGuard)
@Controller('privacy')
export class PrivacyController {
  constructor(private readonly privacy: PrivacyService) {}

  // Page 51
  @Get('settings')
  getSettings(@Req() req: any) {
    return this.privacy.getPrivacySettings(req.user.userId);
  }

  @Patch('settings')
  updateSettings(@Req() req: any, @Body() body: any) {
    return this.privacy.updatePrivacySettings(req.user.userId, body);
  }

  // Page 52
  @Get('blocked')
  listBlocked(@Req() req: any, @Query('take') take?: string, @Query('skip') skip?: string) {
    return this.privacy.listBlocked(req.user.userId, { take, skip });
  }

  @Post('block/:userId')
  block(@Req() req: any, @Param('userId') userId: string) {
    return this.privacy.block(req.user.userId, userId);
  }

  @Delete('block/:userId')
  unblock(@Req() req: any, @Param('userId') userId: string) {
    return this.privacy.unblock(req.user.userId, userId);
  }

  // Page 53
  @Post('report')
  report(@Req() req: any, @Body() body: any) {
    return this.privacy.createReport(req.user.userId, body);
  }

  // Page 54
  @Post('change-password')
  changePassword(@Req() req: any, @Body() body: any) {
    return this.privacy.changePassword(req.user.userId, body);
  }

  @Get('sessions')
  sessions(@Req() req: any) {
    return this.privacy.listSessions(req.user.userId);
  }

  @Delete('sessions/:id')
  revokeSession(@Req() req: any, @Param('id') id: string) {
    return this.privacy.revokeSession(req.user.userId, id);
  }

  @Post('sessions/revoke-others')
  revokeOthers(@Req() req: any, @Body() body: { currentSessionId?: string }) {
    return this.privacy.revokeOtherSessions(req.user.userId, body?.currentSessionId ?? '');
  }

  @Patch('two-factor')
  toggleTwoFactor(@Req() req: any, @Body() body: { enabled: boolean }) {
    return this.privacy.toggleTwoFactor(req.user.userId, body?.enabled === true);
  }

  @Post('verify-phone')
  verifyPhone(@Req() req: any, @Body() body: { phone: string; code: string }) {
    return this.privacy.verifyPhone(req.user.userId, body?.phone, body?.code);
  }
}
