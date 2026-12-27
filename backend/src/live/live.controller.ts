import { Body, Controller, Get, Param, Post, Query, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { LiveService } from './live.service';

@UseGuards(JwtAuthGuard)
@Controller('live')
export class LiveController {
  constructor(private readonly live: LiveService) {}

  @Get('rooms')
  listRooms(@Query('status') status?: string) {
    return this.live.listRooms(status);
  }

  @Post('rooms')
  createRoom(@Req() req: any, @Body() body: any) {
    return this.live.createRoom(req.user.userId, body ?? {});
  }

  @Get('rooms/:id')
  getRoom(@Param('id') id: string) {
    return this.live.getRoom(id);
  }

  @Post('rooms/:id/end')
  endRoom(@Req() req: any, @Param('id') id: string) {
    return this.live.endRoom(req.user.userId, id);
  }
}
