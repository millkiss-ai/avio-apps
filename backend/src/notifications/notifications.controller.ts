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
import { NotificationsService } from './notifications.service';

@UseGuards(JwtAuthGuard)
@Controller('notifications')
export class NotificationsController {
  constructor(private readonly notifications: NotificationsService) {}

  @Get()
  list(
    @Req() req: any,
    @Query('take') take?: string,
    @Query('skip') skip?: string,
    @Query('unreadOnly') unreadOnly?: string,
  ) {
    return this.notifications.listNotifications(req.user.userId, {
      take,
      skip,
      unreadOnly,
    });
  }

  @Patch(':id/read')
  markRead(@Req() req: any, @Param('id') id: string) {
    return this.notifications.markRead(req.user.userId, id);
  }

  @Patch('read-all')
  markAllRead(@Req() req: any) {
    return this.notifications.markAllRead(req.user.userId);
  }

  @Delete(':id')
  delete(@Req() req: any, @Param('id') id: string) {
    return this.notifications.deleteNotification(req.user.userId, id);
  }

  @Get('settings')
  getSettings(@Req() req: any) {
    return this.notifications.getSettings(req.user.userId);
  }

  @Patch('settings')
  updateSettings(@Req() req: any, @Body() body: any) {
    return this.notifications.updateSettings(req.user.userId, body);
  }

  /** Test helper: create a notification for the signed-in user. */
  @Post('test')
  createTest(@Req() req: any, @Body() body: { type?: string; title?: string; body?: string }) {
    return this.notifications.createNotification({
      userId: req.user.userId,
      type: (body?.type ?? 'SYSTEM') as any,
      title: body?.title ?? 'Test notification',
      body: body?.body,
    });
  }
}
