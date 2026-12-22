import { Body, Controller, Delete, Get, Param, Post, Query, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { ChatService } from '../chat/chat.service';
import { ProfileService, ProfileUpdateBody } from '../profile/profile.service';
import { SocialService } from './social.service';

@UseGuards(JwtAuthGuard)
@Controller()
export class SocialController {
  constructor(
    private readonly social: SocialService,
    private readonly profiles: ProfileService,
    private readonly chat: ChatService,
  ) {}

  @Get('discover')
  discover(
    @Query('search') search?: string,
    @Query('take') take?: string,
    @Query('skip') skip?: string,
    @Query('sort') sort?: string,
    @Query('online') online?: string,
    @Query('country') country?: string,
    @Query('ageMin') ageMin?: string,
    @Query('ageMax') ageMax?: string,
  ) {
    return this.social.discover(
      search,
      take ? Math.min(Math.max(Number(take), 1), 500) : 50,
      skip ? Math.max(Number(skip), 0) : 0,
      sort,
      online,
      country,
      ageMin ? Number(ageMin) : undefined,
      ageMax ? Number(ageMax) : undefined,
    );
  }

  @Get('feed')
  feed() {
    return this.social.feed();
  }

  @Post('posts')
  createPost(@Req() req: any, @Body() body: { text: string; mediaUrls?: string[] }) {
    return this.social.createPost(req.user.userId, body);
  }

  @Post('posts/:postId/like')
  like(@Req() req: any, @Param('postId') postId: string) {
    return this.social.like(req.user.userId, postId);
  }

  @Post('posts/:postId/comments')
  comment(@Req() req: any, @Param('postId') postId: string, @Body() body: { text: string }) {
    return this.social.comment(req.user.userId, postId, body.text);
  }

  @Post('users/:userId/follow')
  follow(@Req() req: any, @Param('userId') userId: string) {
    return this.social.follow(req.user.userId, userId);
  }

  @Delete('users/:userId/follow')
  unfollow(@Req() req: any, @Param('userId') userId: string) {
    return this.social.unfollow(req.user.userId, userId);
  }

  /** Legacy conversation endpoints: delegate to the chat module. */
  @Get('conversations')
  async conversations(@Req() req: any) {
    const dashboard = await this.chat.getDashboard(req.user.userId);
    return dashboard.conversations;
  }

  @Post('conversations/with/:userId')
  startConversation(@Req() req: any, @Param('userId') userId: string) {
    return this.chat.startConversation(req.user.userId, userId);
  }

  @Get('conversations/:conversationId/messages')
  messages(@Req() req: any, @Param('conversationId') conversationId: string) {
    return this.chat.listMessages(req.user.userId, conversationId);
  }

  /**
   * Legacy profile update endpoint kept for older clients. Delegates to the
   * profile module so validation, canonical values and rank stay in one place.
   */
  @Post('users/me/profile')
  updateProfile(@Req() req: any, @Body() body: ProfileUpdateBody) {
    return this.profiles.updateMe(req.user.userId, body ?? {});
  }

  @Post('conversations/:conversationId/messages')
  sendMessage(@Req() req: any, @Param('conversationId') conversationId: string, @Body() body: any) {
    return this.chat.sendMessage(req.user.userId, conversationId, body ?? {});
  }
}
