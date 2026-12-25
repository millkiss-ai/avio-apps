import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { SocialService } from './social.service';

/**
 * Social Community (Module 8, Pages 30-34): feed scopes, posts, comments,
 * saves, shares, reports and follower/following lists.
 */
@UseGuards(JwtAuthGuard)
@Controller('social')
export class SocialCommunityController {
  constructor(private readonly social: SocialService) {}

  @Get('options')
  options() {
    return this.social.options();
  }

  /** Page 30 feed: `scope` = recommended | following | new | trending, optional `tag`. */
  @Get('feed')
  feed(@Req() req: any, @Query() query: Record<string, string>) {
    return this.social.getFeed(req.user.userId, query ?? {});
  }

  /** Saved posts, newest save first. Declared before `posts/:postId`. */
  @Get('posts/saved')
  saved(@Req() req: any, @Query() query: Record<string, string>) {
    return this.social.savedPosts(req.user.userId, query ?? {});
  }

  /** Page 31 publish a post with text, photos/videos, captions, hashtags and audience. */
  @Post('posts')
  createPost(@Req() req: any, @Body() body: any) {
    return this.social.createPost(req.user.userId, body ?? {});
  }

  /** Page 32 post details. */
  @Get('posts/:postId')
  getPost(@Req() req: any, @Param('postId') postId: string) {
    return this.social.getPost(req.user.userId, postId);
  }

  @Post('posts/:postId/like')
  likePost(@Req() req: any, @Param('postId') postId: string) {
    return this.social.likePost(req.user.userId, postId);
  }

  @Delete('posts/:postId/like')
  unlikePost(@Req() req: any, @Param('postId') postId: string) {
    return this.social.unlikePost(req.user.userId, postId);
  }

  @Post('posts/:postId/save')
  savePost(@Req() req: any, @Param('postId') postId: string) {
    return this.social.savePost(req.user.userId, postId);
  }

  @Delete('posts/:postId/save')
  unsavePost(@Req() req: any, @Param('postId') postId: string) {
    return this.social.unsavePost(req.user.userId, postId);
  }

  @Post('posts/:postId/share')
  sharePost(@Req() req: any, @Param('postId') postId: string) {
    return this.social.sharePost(req.user.userId, postId);
  }

  @Post('posts/:postId/report')
  reportPost(@Req() req: any, @Param('postId') postId: string, @Body() body: any) {
    return this.social.reportPost(req.user.userId, postId, body ?? {});
  }

  /** Page 33 comments for a post (threads with nested replies). */
  @Get('posts/:postId/comments')
  listComments(
    @Req() req: any,
    @Param('postId') postId: string,
    @Query() query: Record<string, string>,
  ) {
    return this.social.listComments(req.user.userId, postId, query ?? {});
  }

  /** Add a comment, or a reply when `parentId` is supplied. */
  @Post('posts/:postId/comments')
  addComment(@Req() req: any, @Param('postId') postId: string, @Body() body: any) {
    return this.social.addComment(req.user.userId, postId, body ?? {});
  }

  @Post('comments/:commentId/like')
  likeComment(@Req() req: any, @Param('commentId') commentId: string) {
    return this.social.likeComment(req.user.userId, commentId);
  }

  @Delete('comments/:commentId/like')
  unlikeComment(@Req() req: any, @Param('commentId') commentId: string) {
    return this.social.unlikeComment(req.user.userId, commentId);
  }

  /** Delete your own comment (kept as a tombstone so replies stay readable). */
  @Delete('comments/:commentId')
  deleteComment(@Req() req: any, @Param('commentId') commentId: string) {
    return this.social.deleteComment(req.user.userId, commentId);
  }

  /** Page 34: `:userId` accepts a user id or `me`. */
  @Get('users/:userId/followers')
  followers(
    @Req() req: any,
    @Param('userId') userId: string,
    @Query() query: Record<string, string>,
  ) {
    return this.social.followers(req.user.userId, userId, query ?? {});
  }

  @Get('users/:userId/following')
  following(
    @Req() req: any,
    @Param('userId') userId: string,
    @Query() query: Record<string, string>,
  ) {
    return this.social.following(req.user.userId, userId, query ?? {});
  }

  @Post('users/:userId/follow')
  followUser(@Req() req: any, @Param('userId') userId: string) {
    return this.social.followUser(req.user.userId, userId);
  }

  @Delete('users/:userId/follow')
  unfollowUser(@Req() req: any, @Param('userId') userId: string) {
    return this.social.unfollowUser(req.user.userId, userId);
  }

  /** Remove someone from your own followers list. */
  @Delete('users/:userId/followers/:followerId')
  removeFollower(
    @Req() req: any,
    @Param('userId') userId: string,
    @Param('followerId') followerId: string,
  ) {
    return this.social.removeFollower(req.user.userId, userId, followerId);
  }
}
