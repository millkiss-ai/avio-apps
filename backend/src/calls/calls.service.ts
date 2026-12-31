import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  Injectable,
  Logger,
  NotFoundException,
  OnModuleDestroy,
  OnModuleInit,
  Optional,
} from '@nestjs/common';
import { EconomyService } from '../economy/economy.service';
import { PrismaService } from '../prisma/prisma.service';
import { RealtimeGateway } from '../realtime/realtime.gateway';
import { ONLINE_WINDOW_MS } from '../discovery/discovery.service';
import { isOnlineAt } from '../profile/profile.utils';
import {
  ACTIVE_CALL_STATUSES,
  CALL_FILTERS,
  CALL_KINDS,
  CALL_KIND_FILTERS,
  CALL_STATUSES,
  MISSED_CALL_STATUSES,
  assertSdpMatchesKind,
  callDirection,
  callDurationSeconds,
  callKindOf,
  isMissedCall,
  isTerminalCallStatus,
  normalizeCallFilter,
  normalizeCallKindFilter,
  normalizeIceCandidate,
  normalizeSdp,
  parseCallKind,
  parseIceServers,
  ringTimeoutMsFromEnv,
  signalingSdp,
} from './call.utils';

const CALL_USER_SELECT = {
  id: true,
  username: true,
  fullName: true,
  country: true,
  gender: true,
  lastActiveAt: true,
  profile: {
    select: {
      displayName: true,
      avatarUrl: true,
      isVerified: true,
      rank: true,
      location: true,
      age: true,
    },
  },
} as const;

const CALL_USER_WITH_STATUS_SELECT = {
  ...CALL_USER_SELECT,
  status: true,
} as const;

const CALL_INCLUDE = {
  caller: { select: CALL_USER_SELECT },
  callee: { select: CALL_USER_SELECT },
} as const;

@Injectable()
export class CallsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(CallsService.name);
  private readonly ringTimers = new Map<string, NodeJS.Timeout>();
  private unsubscribeOffline?: () => void;
  private billingTimer?: NodeJS.Timeout;

  constructor(
    private readonly prisma: PrismaService,
    private readonly realtime: RealtimeGateway,
    @Optional() private readonly economy?: EconomyService,
  ) {}

  onModuleInit() {
    // If someone closes the tab or loses their connection mid-call, end their
    // active call so neither participant is left busy forever.
    this.unsubscribeOffline = this.realtime.onUserOffline((userId) => {
      this.handleUserOffline(userId).catch((error) =>
        this.logger.warn(`Could not finalize calls for offline user ${userId}: ${error}`),
      );
    });
    // Per-minute call billing: bills each started minute while a call is live
    // and ends the call if the male caller runs out of coins.
    if (this.economy) {
      this.billingTimer = setInterval(() => {
        this.billActiveCalls().catch((error) =>
          this.logger.warn(`Call billing tick failed: ${error}`),
        );
      }, 15_000);
      this.billingTimer.unref?.();
    }
  }

  onModuleDestroy() {
    this.unsubscribeOffline?.();
    this.unsubscribeOffline = undefined;
    if (this.billingTimer) {
      clearInterval(this.billingTimer);
      this.billingTimer = undefined;
    }
    for (const timer of this.ringTimers.values()) clearTimeout(timer);
    this.ringTimers.clear();
  }

  /** Bills every started minute for ongoing calls; ends calls whose caller cannot pay. */
  async billActiveCalls(now: Date = new Date()) {
    if (!this.economy) return;
    const active = await this.prisma.call.findMany({
      where: { status: 'ONGOING' },
      include: CALL_INCLUDE,
      take: 100,
    });
    for (const call of active as any[]) {
      try {
        const elapsed = callDurationSeconds(call.answeredAt, now);
        const minutes = Math.max(1, Math.ceil(elapsed / 60));
        const summary = await this.economy.billCallUpTo(call, minutes);
        if (summary.billable && summary.insufficient) {
          await this.finishCall(call, 'ENDED', null, 'insufficient_balance', { skipBilling: true });
        }
      } catch (error) {
        this.logger.warn(`Could not bill active call ${call.id}: ${error}`);
      }
    }
  }

  /** Ends any ringing or ongoing call involving a user who just went offline. */
  async handleUserOffline(userId: string) {
    const active = await this.prisma.call.findMany({
      where: {
        status: { in: [...ACTIVE_CALL_STATUSES] },
        OR: [{ callerId: userId }, { calleeId: userId }],
      },
      include: CALL_INCLUDE,
      take: 20,
    });
    for (const call of active) {
      try {
        if (call.status === 'ONGOING') {
          await this.finishCall(call, 'ENDED', null, 'disconnected');
        } else if (call.status === 'RINGING') {
          // Caller dropped while ringing => cancelled for the callee (missed);
          // callee dropped while ringing => missed/no answer for the caller.
          const status = call.callerId === userId ? 'CANCELLED' : 'MISSED';
          await this.finishCall(call, status, null, 'disconnected');
        }
      } catch (error) {
        this.logger.warn(`Could not end call ${call.id} after disconnect: ${error}`);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Options
  // ---------------------------------------------------------------------------

  ringTimeoutMs(): number {
    return ringTimeoutMsFromEnv(process.env.CALL_RING_TIMEOUT_MS);
  }

  iceServers(): Array<Record<string, unknown>> {
    return parseIceServers(process.env.CALL_ICE_SERVERS);
  }

  options() {
    return {
      iceServers: this.iceServers(),
      ringTimeoutMs: this.ringTimeoutMs(),
      statuses: [...CALL_STATUSES],
      filters: [...CALL_FILTERS],
      kinds: [...CALL_KINDS],
      kindFilters: [...CALL_KIND_FILTERS],
    };
  }

  // ---------------------------------------------------------------------------
  // Shape helpers
  // ---------------------------------------------------------------------------

  private isUserOnline(user: any): boolean {
    if (!user) return false;
    return this.realtime.isOnline(user.id) || isOnlineAt(user.lastActiveAt, ONLINE_WINDOW_MS);
  }

  private userShape(user: any) {
    const profile = user?.profile ?? {};
    return {
      id: user.id,
      username: user.username,
      country: user.country ?? null,
      isOnline: this.isUserOnline(user),
      lastSeenAt: user.lastActiveAt ?? null,
      profile: {
        displayName: profile.displayName ?? user.fullName ?? user.username,
        avatarUrl: profile.avatarUrl ?? null,
        isVerified: profile.isVerified === true,
        rank: profile.rank ?? 0,
        location: profile.location ?? null,
        age: profile.age ?? null,
      },
    };
  }

  private otherUserOf(call: any, viewerId: string): any {
    return call.callerId === viewerId ? call.callee : call.caller;
  }

  /** A call serialized from the viewer's perspective (direction and otherUser). */
  private shapeCall(call: any, viewerId: string) {
    const other = this.otherUserOf(call, viewerId);
    return {
      id: call.id,
      callerId: call.callerId,
      calleeId: call.calleeId,
      kind: callKindOf(call),
      status: call.status,
      direction: callDirection(call, viewerId),
      isMissed: isMissedCall(call, viewerId),
      durationSeconds: call.durationSeconds ?? 0,
      startedAt: call.createdAt,
      answeredAt: call.answeredAt ?? null,
      endedAt: call.endedAt ?? null,
      createdAt: call.createdAt,
      endedById: call.endedById ?? null,
      otherUser: other ? this.userShape(other) : null,
    };
  }

  private async requireCall(callId: string): Promise<any> {
    if (!callId) throw new BadRequestException('Call id is required');
    const call = await this.prisma.call.findUnique({
      where: { id: callId },
      include: CALL_INCLUDE,
    });
    if (!call) throw new NotFoundException('Call not found');
    return call;
  }

  private requireParticipant(call: any, userId: string) {
    if (call.callerId !== userId && call.calleeId !== userId) {
      throw new ForbiddenException('You are not part of this call');
    }
  }

  private clearRingTimer(callId: string) {
    const timer = this.ringTimers.get(callId);
    if (timer) {
      clearTimeout(timer);
      this.ringTimers.delete(callId);
    }
  }

  private scheduleRingTimeout(callId: string) {
    this.clearRingTimer(callId);
    const timer = setTimeout(() => {
      this.ringTimers.delete(callId);
      this.expireCallIfRinging(callId).catch((error) =>
        this.logger.warn(`Could not expire ringing call ${callId}: ${error}`),
      );
    }, this.ringTimeoutMs());
    timer.unref?.();
    this.ringTimers.set(callId, timer);
  }

  private async expireCallIfRinging(callId: string): Promise<boolean> {
    const call = await this.prisma.call.findUnique({
      where: { id: callId },
      include: CALL_INCLUDE,
    }).catch(() => null);
    if (!call || call.status !== 'RINGING') return false;
    await this.finishCall(call, 'MISSED', null, 'timeout');
    return true;
  }

  /** Lazily finalizes ringing calls whose ring timer was lost (e.g. server restart). */
  private async expireStaleCalls() {
    const cutoff = new Date(Date.now() - this.ringTimeoutMs());
    const stale = await this.prisma.call.findMany({
      where: { status: 'RINGING', createdAt: { lte: cutoff } },
      include: CALL_INCLUDE,
      take: 100,
    });
    for (const call of stale) {
      await this.finishCall(call, 'MISSED', null, 'timeout');
    }
  }

  /**
   * Moves a call into a terminal state, clears its SDP, and notifies both
   * participants with a payload shaped for each recipient.
   */
  private async finishCall(
    call: any,
    status: string,
    endedById: string | null,
    reason: string,
    options: { skipBilling?: boolean } = {},
  ): Promise<any> {
    const now = new Date();
    this.clearRingTimer(call.id);
    const durationSeconds =
      status === 'ENDED' || call.status === 'ONGOING'
        ? callDurationSeconds(call.answeredAt, now)
        : 0;
    let finalReason = reason;
    let billingSummary: any = null;
    // Bill every started minute of an answered call exactly once. Minute 1 is
    // normally already billed on accept; this catches the final partial minute
    // and any minutes missed while the ticker was busy.
    if (
      this.economy &&
      !options.skipBilling &&
      (status === 'ENDED' || call.status === 'ONGOING') &&
      call.answeredAt
    ) {
      try {
        const target = Math.max(1, Math.ceil(durationSeconds / 60));
        billingSummary = await this.economy.billCallUpTo(call, target);
        if (billingSummary.billable && billingSummary.insufficient) {
          finalReason = 'insufficient_balance';
        }
      } catch (error) {
        this.logger.warn(`Could not bill call ${call.id} on finish: ${error}`);
      }
    }
    const data = {
      status,
      endedAt: now,
      endedById,
      durationSeconds,
      offerSdp: null,
      answerSdp: null,
    };
    const updated = await this.prisma.call.update({
      where: { id: call.id },
      data,
      include: CALL_INCLUDE,
    });
    const merged = { ...call, ...updated };
    for (const participantId of [call.callerId, call.calleeId]) {
      this.realtime.emitToUser(participantId, 'call:ended', {
        call: this.shapeCall(merged, participantId),
        reason: finalReason,
        status,
        ...(billingSummary ? { billing: billingSummary } : {}),
      });
    }
    return merged;
  }

  private async hasBlockBetween(a: string, b: string): Promise<boolean> {
    const row = await this.prisma.block.findFirst({
      where: {
        OR: [
          { blockerId: a, blockedId: b },
          { blockerId: b, blockedId: a },
        ],
      },
      select: { id: true },
    });
    return !!row;
  }

  private async findActiveCallFor(userId: string): Promise<any | null> {
    return this.prisma.call.findFirst({
      where: {
        status: { in: [...ACTIVE_CALL_STATUSES] },
        OR: [{ callerId: userId }, { calleeId: userId }],
      },
      select: { id: true, callerId: true, calleeId: true, status: true },
    });
  }

  private displayName(user: any): string {
    return user?.profile?.displayName ?? user?.fullName ?? user?.username ?? 'This user';
  }

  // ---------------------------------------------------------------------------
  // Call lifecycle
  // ---------------------------------------------------------------------------

  /** Places a voice or video call: stores the offer and rings the callee live. */
  async startCall(userId: string, body: any) {
    await this.expireStaleCalls();
    const input = body ?? {};
    const calleeId = typeof input.calleeId === 'string' ? input.calleeId.trim() : '';
    if (!calleeId) throw new BadRequestException('Choose someone to call');
    if (calleeId === userId) throw new BadRequestException("You can't call yourself");
    const kind = parseCallKind(input.kind);
    const offerSdp = normalizeSdp(input.offer ?? input.offerSdp, 'offer');
    assertSdpMatchesKind(offerSdp, kind, 'offer');

    const callee = await this.prisma.user.findUnique({
      where: { id: calleeId },
      select: { ...CALL_USER_WITH_STATUS_SELECT, gender: true },
    });
    if (!callee || callee.status !== 'ACTIVE') throw new NotFoundException('User not found');
    if (await this.hasBlockBetween(userId, calleeId)) {
      throw new ForbiddenException('You cannot call this user');
    }

    // Paid calls (Man caller -> Woman callee) require enough coins for minute 1
    // before the phone even rings, so a woman is never called without payment.
    if (this.economy) {
      const caller = await this.prisma.user.findUnique({
        where: { id: userId },
        select: { gender: true },
      });
      await this.economy.assertCallerCanPay(
        userId,
        kind,
        (caller as any)?.gender,
        (callee as any).gender,
      );
    }

    const calleeName = this.displayName(callee);
    if (!this.realtime.isOnline(calleeId)) {
      throw new ConflictException(`${calleeName} is offline right now`);
    }

    const mine = await this.findActiveCallFor(userId);
    if (mine) throw new ConflictException('You are already in a call');
    const theirs = await this.findActiveCallFor(calleeId);
    if (theirs) throw new ConflictException(`${calleeName} is already in another call`);

    const call = await this.prisma.call.create({
      data: { callerId: userId, calleeId, kind, offerSdp, status: 'RINGING' },
      include: CALL_INCLUDE,
    });
    this.scheduleRingTimeout(call.id);

    this.realtime.emitToUser(calleeId, 'call:incoming', {
      call: { ...this.shapeCall(call, calleeId), offer: signalingSdp(offerSdp) },
      ringTimeoutMs: this.ringTimeoutMs(),
    });

    return {
      call: this.shapeCall(call, userId),
      ringTimeoutMs: this.ringTimeoutMs(),
      iceServers: this.iceServers(),
    };
  }

  /** Callee accepts a ringing call with an SDP answer; caller is notified live. */
  async acceptCall(callId: string, userId: string, body: any) {
    await this.expireStaleCalls();
    const call = await this.requireCall(callId);
    if (call.calleeId !== userId) {
      throw new ForbiddenException('Only the person receiving this call can accept it');
    }
    if (call.status !== 'RINGING') {
      throw new ConflictException(
        call.status === 'ONGOING' ? 'This call is already ongoing' : 'This call is no longer ringing',
      );
    }
    const input = body ?? {};
    const answerSdp = normalizeSdp(input.answer ?? input.answerSdp, 'answer');
    assertSdpMatchesKind(answerSdp, callKindOf(call), 'answer');

    if (!this.realtime.isOnline(call.callerId)) {
      await this.finishCall(call, 'MISSED', null, 'caller_offline');
      throw new ConflictException('The caller is no longer available');
    }

    const existing = await this.findActiveCallFor(call.callerId);
    if (existing && existing.id !== call.id) {
      await this.finishCall(call, 'MISSED', null, 'caller_busy');
      throw new ConflictException('The caller is no longer available');
    }

    const now = new Date();
    this.clearRingTimer(call.id);
    const updated = await this.prisma.call.update({
      where: { id: call.id },
      data: { status: 'ONGOING', answeredAt: now, answerSdp },
      include: CALL_INCLUDE,
    });
    const merged = { ...call, ...updated };

    // The call is answered: immediately charge minute 1 (and credit the
    // woman's diamond wallet). If the caller's balance changed since ringing
    // and cannot cover minute 1, end the call instead of connecting it.
    if (this.economy) {
      const summary = await this.economy.billCallUpTo(merged, 1);
      if (summary.insufficient) {
        await this.finishCall(merged, 'ENDED', null, 'insufficient_balance', { skipBilling: true });
        throw new HttpException(
          {
            statusCode: 402,
            code: 'CALLER_INSUFFICIENT_COINS',
            message: 'The caller does not have enough coins to continue this call.',
          },
          402,
        );
      }
    }

    this.realtime.emitToUser(call.callerId, 'call:accepted', {
      call: this.shapeCall(merged, call.callerId),
      answer: signalingSdp(answerSdp),
    });

    return {
      call: this.shapeCall(merged, userId),
      iceServers: this.iceServers(),
    };
  }

  /** Callee rejects a ringing call (idempotent once the call is over). */
  async rejectCall(callId: string, userId: string) {
    const call = await this.requireCall(callId);
    this.requireParticipant(call, userId);
    if (call.status === 'RINGING') {
      if (call.calleeId !== userId) {
        throw new ForbiddenException('Only the person receiving this call can reject it');
      }
      const updated = await this.finishCall(call, 'REJECTED', userId, 'rejected');
      return { call: this.shapeCall(updated, userId) };
    }
    if (call.status === 'ONGOING') {
      throw new ConflictException('This call has already been answered; end it instead');
    }
    return { call: this.shapeCall(call, userId) };
  }

  /**
   * Hangs up: cancels a ringing outgoing call, declines a ringing incoming
   * call, or ends an ongoing call with its duration recorded for history.
   */
  async endCall(callId: string, userId: string) {
    const call = await this.requireCall(callId);
    this.requireParticipant(call, userId);
    if (isTerminalCallStatus(call.status)) {
      return { call: this.shapeCall(call, userId) };
    }
    if (call.status === 'RINGING') {
      if (call.callerId === userId) {
        const updated = await this.finishCall(call, 'CANCELLED', userId, 'cancelled');
        return { call: this.shapeCall(updated, userId) };
      }
      const updated = await this.finishCall(call, 'REJECTED', userId, 'rejected');
      return { call: this.shapeCall(updated, userId) };
    }
    const updated = await this.finishCall(call, 'ENDED', userId, 'ended');
    return { call: this.shapeCall(updated, userId) };
  }

  /** Relays one trickled ICE candidate to the other participant. */
  async sendIceCandidate(callId: string, userId: string, body: any) {
    const call = await this.requireCall(callId);
    this.requireParticipant(call, userId);
    if (isTerminalCallStatus(call.status)) {
      throw new ConflictException('This call has already ended');
    }
    const input = body ?? {};
    const candidate = normalizeIceCandidate(input.candidate ?? input);
    const otherId = call.callerId === userId ? call.calleeId : call.callerId;
    this.realtime.emitToUser(otherId, 'call:ice', {
      callId: call.id,
      candidate,
      fromUserId: userId,
    });
    return { ok: true };
  }

  // ---------------------------------------------------------------------------
  // History (Pages 26 & 29)
  // ---------------------------------------------------------------------------

  /**
   * Call history for the signed-in user. `filter` is all/missed/incoming/outgoing
   * and `kind` scopes it to all calls, voice calls or video calls, so the voice
   * and video history screens each count only their own call kind.
   */
  async history(userId: string, filterInput?: unknown, kindInput?: unknown) {
    await this.expireStaleCalls().catch(() => undefined);
    const filter = normalizeCallFilter(filterInput);
    const kindFilter = normalizeCallKindFilter(kindInput);
    const kindWhere =
      kindFilter === 'all' ? {} : { kind: kindFilter === 'video' ? 'VIDEO' : 'VOICE' };
    // The filter buckets are mutually exclusive: outgoing = calls you placed,
    // incoming = calls you received and answered, missed = incoming calls you
    // never answered (missed, declined or cancelled by the caller).
    const involving = { ...kindWhere, OR: [{ callerId: userId }, { calleeId: userId }] };
    const answeredIncomingWhere = { ...kindWhere, calleeId: userId, status: 'ENDED' as const };
    const outgoingWhere = { ...kindWhere, callerId: userId };
    const missedWhere = {
      ...kindWhere,
      calleeId: userId,
      status: { in: [...MISSED_CALL_STATUSES] },
    };

    const [all, incoming, outgoing, missed] = await Promise.all([
      this.prisma.call.count({ where: involving }),
      this.prisma.call.count({ where: answeredIncomingWhere }),
      this.prisma.call.count({ where: outgoingWhere }),
      this.prisma.call.count({ where: missedWhere }),
    ]);

    const where =
      filter === 'incoming'
        ? answeredIncomingWhere
        : filter === 'outgoing'
          ? outgoingWhere
          : filter === 'missed'
            ? missedWhere
            : involving;

    const rows = await this.prisma.call.findMany({
      where,
      include: CALL_INCLUDE,
      orderBy: { createdAt: 'desc' },
      take: 100,
    });

    return {
      filter,
      kind: kindFilter,
      calls: rows.map((call) => this.shapeCall(call, userId)),
      counts: { all, incoming, outgoing, missed },
    };
  }
}
