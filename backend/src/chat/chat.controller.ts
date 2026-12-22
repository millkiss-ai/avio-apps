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
import { ChatService } from './chat.service';

@UseGuards(JwtAuthGuard)
@Controller('chat')
export class ChatController {
  constructor(private readonly chat: ChatService) {}

  @Get('options')
  options() {
    return this.chat.options();
  }

  /** Messages dashboard data (Page 19): conversations, requests, contacts, counts. */
  @Get('dashboard')
  dashboard(@Req() req: any, @Query('q') q?: string) {
    return this.chat.getDashboard(req.user.userId, q);
  }

  /** Incoming and outgoing message requests (Pages 19 & 21). */
  @Get('requests')
  requests(@Req() req: any) {
    return this.chat.getRequests(req.user.userId);
  }

  // --- Automatic translation settings (Page 23) -----------------------------

  @Get('translation/settings')
  translationSettings(@Req() req: any) {
    return this.chat.translationSettings(req.user.userId);
  }

  @Patch('translation/settings')
  updateTranslationSettings(@Req() req: any, @Body() body: any) {
    return this.chat.updateTranslationSettings(req.user.userId, body ?? {});
  }

  // --- Conversations ----------------------------------------------------------

  @Post('conversations/with/:userId')
  startConversation(@Req() req: any, @Param('userId') userId: string) {
    return this.chat.startConversation(req.user.userId, userId);
  }

  @Get('conversations/:conversationId/info')
  info(@Req() req: any, @Param('conversationId') conversationId: string) {
    return this.chat.conversationInfo(req.user.userId, conversationId);
  }

  @Get('conversations/:conversationId/messages/search')
  searchMessages(
    @Req() req: any,
    @Param('conversationId') conversationId: string,
    @Query('q') q?: string,
  ) {
    return this.chat.searchMessages(req.user.userId, conversationId, q);
  }

  @Get('conversations/:conversationId/media')
  media(@Req() req: any, @Param('conversationId') conversationId: string) {
    return this.chat.conversationMedia(req.user.userId, conversationId);
  }

  @Get('conversations/:conversationId/messages')
  messages(@Req() req: any, @Param('conversationId') conversationId: string) {
    return this.chat.listMessages(req.user.userId, conversationId);
  }

  @Post('conversations/:conversationId/messages')
  sendMessage(@Req() req: any, @Param('conversationId') conversationId: string, @Body() body: any) {
    return this.chat.sendMessage(req.user.userId, conversationId, body ?? {});
  }

  @Post('conversations/:conversationId/read')
  markRead(@Req() req: any, @Param('conversationId') conversationId: string) {
    return this.chat.markRead(req.user.userId, conversationId);
  }

  @Post('conversations/:conversationId/typing')
  typing(@Req() req: any, @Param('conversationId') conversationId: string, @Body() body: any) {
    return this.chat.typing(req.user.userId, conversationId, body?.typing);
  }

  @Patch('conversations/:conversationId/settings')
  settings(@Req() req: any, @Param('conversationId') conversationId: string, @Body() body: any) {
    return this.chat.updateConversationSettings(req.user.userId, conversationId, body ?? {});
  }

  @Delete('conversations/:conversationId')
  deleteConversation(@Req() req: any, @Param('conversationId') conversationId: string) {
    return this.chat.deleteConversation(req.user.userId, conversationId);
  }

  // --- Chat requests (Page 21) -----------------------------------------------

  @Post('conversations/:conversationId/request/accept')
  acceptRequest(@Req() req: any, @Param('conversationId') conversationId: string) {
    return this.chat.acceptRequest(req.user.userId, conversationId);
  }

  @Post('conversations/:conversationId/request/decline')
  declineRequest(@Req() req: any, @Param('conversationId') conversationId: string) {
    return this.chat.declineRequest(req.user.userId, conversationId);
  }

  // --- Block & report (Pages 21 & 22) ---------------------------------------

  @Post('conversations/:conversationId/block')
  blockInConversation(
    @Req() req: any,
    @Param('conversationId') conversationId: string,
    @Body() body: any,
  ) {
    return this.chat.blockInConversation(req.user.userId, conversationId, body ?? {});
  }

  @Post('conversations/:conversationId/report')
  reportInConversation(
    @Req() req: any,
    @Param('conversationId') conversationId: string,
    @Body() body: any,
  ) {
    return this.chat.reportInConversation(req.user.userId, conversationId, body ?? {});
  }

  @Post('users/:userId/block')
  blockUser(@Req() req: any, @Param('userId') userId: string) {
    return this.chat.blockUser(req.user.userId, userId);
  }

  @Delete('users/:userId/block')
  unblockUser(@Req() req: any, @Param('userId') userId: string) {
    return this.chat.unblockUser(req.user.userId, userId);
  }

  @Post('users/:userId/report')
  reportUser(@Req() req: any, @Param('userId') userId: string, @Body() body: any) {
    return this.chat.reportUser(req.user.userId, userId, body ?? {});
  }

  // --- Messages ---------------------------------------------------------------

  @Post('messages/:messageId/reactions')
  reaction(@Req() req: any, @Param('messageId') messageId: string, @Body() body: any) {
    return this.chat.toggleReaction(req.user.userId, messageId, body?.emoji);
  }

  @Post('messages/:messageId/translate')
  translate(@Req() req: any, @Param('messageId') messageId: string, @Body() body: any) {
    return this.chat.translateMessage(req.user.userId, messageId, body?.targetLanguage);
  }

  @Delete('messages/:messageId')
  deleteMessage(
    @Req() req: any,
    @Param('messageId') messageId: string,
    @Query('scope') scope?: string,
  ) {
    return this.chat.deleteMessage(req.user.userId, messageId, scope);
  }
}
