import { Body, Controller, Get, Post, Query, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { GiftsService } from './gifts.service';

@UseGuards(JwtAuthGuard)
@Controller('gifts')
export class GiftsController {
  constructor(private readonly gifts: GiftsService) {}

  @Get('catalog')
  catalog(@Query('category') category?: string, @Query('q') search?: string) {
    return this.gifts.catalog(category, search);
  }

  @Get('balance')
  balance(@Req() req: any) {
    return this.gifts.balance(req.user.userId);
  }

  @Get('received')
  received(@Req() req: any, @Query() query: Record<string, string>) {
    return this.gifts.received(req.user.userId, query ?? {});
  }

  @Get('history')
  history(@Req() req: any, @Query() query: Record<string, string>) {
    return this.gifts.history(req.user.userId, query ?? {});
  }

  @Post('send')
  send(@Req() req: any, @Body() body: any) {
    return this.gifts.sendGift(req.user.userId, body ?? {});
  }
}
