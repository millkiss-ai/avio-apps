import { Body, Controller, Get, Post, Query, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { SettingsService } from './settings.service';

@UseGuards(JwtAuthGuard)
@Controller('settings')
export class SettingsController {
  constructor(private readonly settings: SettingsService) {}

  @Get('languages')
  languages() {
    return this.settings.getSupportedLanguages();
  }

  @Get('language')
  getLanguage(@Req() req: any) {
    return this.settings.getLanguage(req.user.userId);
  }

  @Post('language')
  setLanguage(@Req() req: any, @Body() body: { language: string }) {
    return this.settings.setLanguage(req.user.userId, body?.language);
  }

  @Post('support')
  createTicket(@Req() req: any, @Body() body: any) {
    return this.settings.createSupportTicket(req.user.userId, body);
  }

  @Get('support')
  listTickets(@Req() req: any) {
    return this.settings.listSupportTickets(req.user.userId);
  }

  @Get('app-info')
  appInfo() {
    return this.settings.getAppInfo();
  }
}
