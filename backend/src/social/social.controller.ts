import { Body, Controller, Delete, Get, Param, Post, Query, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { SocialService } from './social.service';

@UseGuards(JwtAuthGuard)
@Controller()
export class SocialController {
  constructor(private readonly social: SocialService) {}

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

  @Get('conversations')
  conversations(@Req() req: any) {
    return this.social.conversations(req.user.userId);
  }

  @Post('conversations/with/:userId')
  startConversation(@Req() req: any, @Param('userId') userId: string) {
    return this.social.startConversation(req.user.userId, userId);
  }

  @Get('conversations/:conversationId/messages')
  messages(@Req() req: any, @Param('conversationId') conversationId: string) {
    return this.social.messages(req.user.userId, conversationId);
  }

  @Post('users/me/profile')
  updateProfile(
    @Req() req: any,
    @Body() body: {
      displayName?: string;
      biography?: string;
      avatarUrl?: string;
      interests?: string[];
      age?: number;
      relationshipStatus?: string;
      relationshipIntent?: string;
      preferredLanguage?: string;
      location?: string;
      country?: string;
      isPrivate?: boolean;
    },
  ) {
    return this.social.updateProfile(req.user.userId, body);
  }

  @Post('conversations/:conversationId/messages')
  sendMessage(@Req() req: any, @Param('conversationId') conversationId: string, @Body() body: { text: string }) {
    return this.social.sendMessage(req.user.userId, conversationId, body.text);
  }
}
