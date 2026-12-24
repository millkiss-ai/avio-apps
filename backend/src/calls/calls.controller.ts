import {
  Body,
  Controller,
  Get,
  Param,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { CallsService } from './calls.service';

@UseGuards(JwtAuthGuard)
@Controller('calls')
export class CallsController {
  constructor(private readonly calls: CallsService) {}

  /** ICE servers, ring timeout and supported call statuses. */
  @Get('options')
  options() {
    return this.calls.options();
  }

  /** Call history (Page 26 & 29): `filter` = all/missed/incoming/outgoing, `kind` = all/voice/video. */
  @Get('history')
  history(
    @Req() req: any,
    @Query('filter') filter?: string,
    @Query('kind') kind?: string,
  ) {
    return this.calls.history(req.user.userId, filter, kind);
  }

  /** Page 24 & 27: place a voice or video call with an SDP offer (`body.kind`). */
  @Post()
  start(@Req() req: any, @Body() body: any) {
    return this.calls.startCall(req.user.userId, body ?? {});
  }

  /** Page 25 & 28: accept an incoming call with an SDP answer. */
  @Post(':callId/accept')
  accept(@Req() req: any, @Param('callId') callId: string, @Body() body: any) {
    return this.calls.acceptCall(callId, req.user.userId, body ?? {});
  }

  /** Page 25 & 28: reject an incoming call. */
  @Post(':callId/reject')
  reject(@Req() req: any, @Param('callId') callId: string) {
    return this.calls.rejectCall(callId, req.user.userId);
  }

  /** Page 24 & 27: cancel a ringing call or end an ongoing call. */
  @Post(':callId/end')
  end(@Req() req: any, @Param('callId') callId: string) {
    return this.calls.endCall(callId, req.user.userId);
  }

  /** Trickle ICE relay for the active call. */
  @Post(':callId/ice')
  ice(@Req() req: any, @Param('callId') callId: string, @Body() body: any) {
    return this.calls.sendIceCandidate(callId, req.user.userId, body ?? {});
  }
}
