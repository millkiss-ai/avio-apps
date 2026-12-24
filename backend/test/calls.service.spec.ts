import { BadRequestException, ConflictException, ForbiddenException } from '@nestjs/common';
import { CallsService } from '../src/calls/calls.service';
import {
  assertSdpMatchesKind,
  callDurationSeconds,
  normalizeCallKindFilter,
  normalizeIceCandidate,
  normalizeSdp,
  parseCallKind,
  parseIceServers,
  ringTimeoutMsFromEnv,
  sdpHasVideo,
  signalingSdp,
} from '../src/calls/call.utils';

function matches(call: any, where: any): boolean {
  if (!where) return true;
  for (const [key, value] of Object.entries<any>(where)) {
    if (key === 'OR') {
      if (!value.some((sub: any) => matches(call, sub))) return false;
    } else if (key === 'status') {
      if (value && typeof value === 'object' && Array.isArray(value.in)) {
        if (!value.in.includes(call.status)) return false;
      } else if (call.status !== value) {
        return false;
      }
    } else if (key === 'createdAt') {
      if (value?.lte && !(new Date(call.createdAt).getTime() <= new Date(value.lte).getTime())) {
        return false;
      }
    } else if (call[key] !== value) {
      return false;
    }
  }
  return true;
}

function setup() {
  jest.useFakeTimers();
  jest.setSystemTime(new Date('2026-12-22T10:00:00.000Z'));
  const now = () => new Date();
  const users: Record<string, any> = {
    'u-caller': {
      id: 'u-caller',
      username: 'nova',
      fullName: 'Nova Lane',
      country: 'US',
      status: 'ACTIVE',
      lastActiveAt: now(),
      profile: {
        displayName: 'Nova Lane',
        avatarUrl: 'data:image/png;base64,AAA',
        isVerified: true,
        rank: 4,
        location: 'Paris',
        age: 27,
      },
    },
    'u-callee': {
      id: 'u-callee',
      username: 'kai',
      fullName: 'Kai Stone',
      country: 'US',
      status: 'ACTIVE',
      lastActiveAt: now(),
      profile: {
        displayName: 'Kai Stone',
        avatarUrl: null,
        isVerified: false,
        rank: 2,
        location: 'Lyon',
        age: 29,
      },
    },
    'u-third': {
      id: 'u-third',
      username: 'amara',
      fullName: 'Amara Davis',
      country: 'US',
      status: 'ACTIVE',
      lastActiveAt: now(),
      profile: { displayName: 'Amara Davis', avatarUrl: null, isVerified: false, rank: 1 },
    },
  };
  const calls = new Map<string, any>();
  let seq = 0;
  const hydrate = (call: any) => ({
    ...call,
    caller: users[call.callerId],
    callee: users[call.calleeId],
  });
  const sorted = (list: any[]) =>
    [...list].sort((a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime());
  const prisma = {
    call: {
      create: jest.fn(async ({ data }: any) => {
        const call = {
          id: `call-${++seq}`,
          createdAt: now(),
          answeredAt: null,
          endedAt: null,
          endedById: null,
          durationSeconds: 0,
          offerSdp: null,
          answerSdp: null,
          ...data,
        };
        calls.set(call.id, call);
        return hydrate(call);
      }),
      findUnique: jest.fn(async ({ where }: any) => {
        const call = calls.get(where.id);
        return call ? hydrate(call) : null;
      }),
      findFirst: jest.fn(async ({ where }: any) => {
        const call = sorted([...calls.values()]).find((item) => matches(item, where));
        return call ? { ...call } : null;
      }),
      findMany: jest.fn(async ({ where, take }: any) => {
        const list = sorted([...calls.values()].filter((item) => matches(item, where)));
        return list.slice(0, take ?? list.length).map(hydrate);
      }),
      update: jest.fn(async ({ where, data }: any) => {
        const merged = { ...calls.get(where.id), ...data };
        calls.set(where.id, merged);
        return hydrate(merged);
      }),
      count: jest.fn(async ({ where }: any) =>
        [...calls.values()].filter((item) => matches(item, where)).length,
      ),
    },
    user: {
      findUnique: jest.fn(async ({ where }: any) => users[where.id] ?? null),
    },
    block: {
      findFirst: jest.fn(async () => null),
    },
  };
  const online = new Set(Object.keys(users));
  const realtime = {
    isOnline: jest.fn((id: string) => online.has(id)),
    emitToUser: jest.fn(),
    onUserOffline: jest.fn(() => () => undefined),
  };
  const service = new CallsService(prisma as any, realtime as any);
  return { service, prisma, realtime, calls, users, online };
}

const OFFER = { type: 'offer', sdp: 'v=0\r\no=- 1 1 IN IP4 127.0.0.1\r\ns=-\r\n' };
const ANSWER = { type: 'answer', sdp: 'v=0\r\no=- 2 2 IN IP4 127.0.0.1\r\ns=-\r\n' };
const VIDEO_OFFER = {
  type: 'offer',
  sdp:
    'v=0\r\no=- 3 3 IN IP4 127.0.0.1\r\ns=-\r\n' +
    'm=audio 9 UDP/TLS/RTP/SAVPF 111\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\n',
};
const VIDEO_ANSWER = {
  type: 'answer',
  sdp:
    'v=0\r\no=- 4 4 IN IP4 127.0.0.1\r\ns=-\r\n' +
    'm=audio 9 UDP/TLS/RTP/SAVPF 111\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\n',
};

afterEach(() => {
  jest.useRealTimers();
});

describe('Call helpers', () => {
  it('validates SDP offers and answers', () => {
    expect(normalizeSdp(OFFER, 'offer')).toBe(OFFER.sdp.trim());
    expect(normalizeSdp(ANSWER.sdp, 'answer')).toBe(ANSWER.sdp.trim());
    expect(signalingSdp(ANSWER.sdp.trim())).toBe(ANSWER.sdp);
    expect(signalingSdp('v=0\ns=-\na=x')).toBe('v=0\r\ns=-\r\na=x\r\n');
    expect(signalingSdp('v=0\r\ns=-\r\n\r\n')).toBe('v=0\r\ns=-\r\n');
    expect(() => normalizeSdp(ANSWER, 'offer')).toThrow(BadRequestException);
    expect(() => normalizeSdp({ type: 'offer', sdp: 'not-sdp' }, 'offer')).toThrow(BadRequestException);
    expect(() => normalizeSdp(null, 'offer')).toThrow(BadRequestException);
    expect(() => normalizeSdp({ type: 'offer', sdp: 'v=0' + 'x'.repeat(70_000) }, 'offer')).toThrow(
      /too large/,
    );
  });

  it('validates ICE candidates and config', () => {
    expect(normalizeIceCandidate({ candidate: 'candidate:1 1 UDP 1 127.0.0.1 5000 typ host', sdpMid: '0', sdpMLineIndex: 0 })).toEqual({
      candidate: 'candidate:1 1 UDP 1 127.0.0.1 5000 typ host',
      sdpMid: '0',
      sdpMLineIndex: 0,
    });
    expect(normalizeIceCandidate({ candidate: '' })).toEqual({ candidate: '', sdpMid: null, sdpMLineIndex: null });
    expect(() => normalizeIceCandidate({ candidate: 'not-a-candidate' })).toThrow(BadRequestException);
    expect(() => normalizeIceCandidate({})).toThrow(BadRequestException);

    expect(parseIceServers(undefined)[0].urls).toContain('stun:stun.l.google.com:19302');
    expect(parseIceServers('[{"urls":"stun:example.org:3478","username":"u"}]')).toEqual([
      { urls: ['stun:example.org:3478'], username: 'u' },
    ]);
    expect(parseIceServers('not-json')[0].urls).toContain('stun:stun.l.google.com:19302');
    expect(ringTimeoutMsFromEnv(undefined)).toBe(35_000);
    expect(ringTimeoutMsFromEnv('20000')).toBe(20_000);
    expect(ringTimeoutMsFromEnv('5')).toBe(35_000);
  });

  it('computes call duration', () => {
    expect(callDurationSeconds(null, new Date())).toBe(0);
    expect(callDurationSeconds(new Date('2026-01-01T00:00:10Z'), new Date('2026-01-01T00:01:25Z'))).toBe(75);
    expect(callDurationSeconds(new Date('2026-01-01T00:00:10Z'), new Date('2026-01-01T00:00:09Z'))).toBe(0);
  });

  it('normalizes call kinds and validates video media lines', () => {
    expect(parseCallKind(undefined)).toBe('VOICE');
    expect(parseCallKind('video')).toBe('VIDEO');
    expect(parseCallKind('VOICE')).toBe('VOICE');
    expect(() => parseCallKind('AUDIO')).toThrow(BadRequestException);
    expect(() => parseCallKind(7)).toThrow(BadRequestException);
    expect(normalizeCallKindFilter('Video')).toBe('video');
    expect(normalizeCallKindFilter('voice')).toBe('voice');
    expect(normalizeCallKindFilter('nope')).toBe('all');
    expect(normalizeCallKindFilter(undefined)).toBe('all');

    expect(sdpHasVideo(VIDEO_OFFER.sdp)).toBe(true);
    expect(sdpHasVideo(OFFER.sdp)).toBe(false);
    expect(() => assertSdpMatchesKind(OFFER.sdp, 'VIDEO', 'offer')).toThrow(/video media line/);
    expect(() => assertSdpMatchesKind(VIDEO_OFFER.sdp, 'VOICE', 'offer')).toThrow(/cannot include video/);
    expect(() => assertSdpMatchesKind(VIDEO_ANSWER.sdp, 'VIDEO', 'answer')).not.toThrow();
  });
});

describe('CallsService lifecycle', () => {
  it('places a call, emits call:incoming and records outgoing direction', async () => {
    const { service, realtime, users } = setup();
    const result = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });

    expect(result.call.status).toBe('RINGING');
    expect(result.call.direction).toBe('outgoing');
    expect(result.call.otherUser!.username).toBe('kai');
    expect(result.call.otherUser!.profile.displayName).toBe('Kai Stone');
    expect(result.iceServers.length).toBeGreaterThan(0);
    expect(result.ringTimeoutMs).toBe(35_000);

    const incoming = realtime.emitToUser.mock.calls.find((call: any[]) => call[1] === 'call:incoming');
    expect(incoming?.[0]).toBe('u-callee');
    expect(incoming?.[2].call.offer).toBe(OFFER.sdp);
    expect(incoming?.[2].call.otherUser.username).toBe('nova');
    expect(incoming?.[2].call.direction).toBe('incoming');
    expect(users['u-callee'].username).toBe('kai');
  });

  it('rejects calls to yourself, offline or blocked users and enforces busy state', async () => {
    const { service, online, prisma, realtime } = setup();
    await expect(service.startCall('u-caller', { calleeId: 'u-caller', offer: OFFER })).rejects.toThrow(
      /can't call yourself/,
    );
    await expect(service.startCall('u-caller', { calleeId: 'u-callee', offer: {} })).rejects.toThrow(
      BadRequestException,
    );

    online.delete('u-callee');
    await expect(service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER })).rejects.toThrow(
      /offline right now/,
    );
    online.add('u-callee');

    (prisma.block.findFirst as jest.Mock).mockResolvedValueOnce({ id: 'block-1' });
    await expect(service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER })).rejects.toThrow(
      ForbiddenException,
    );

    await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    await expect(service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER })).rejects.toThrow(
      /already in a call/,
    );
    await expect(service.startCall('u-third', { calleeId: 'u-callee', offer: OFFER })).rejects.toThrow(
      /already in another call/,
    );
    expect(realtime.emitToUser.mock.calls.filter((call: any[]) => call[1] === 'call:incoming')).toHaveLength(1);
  });

  it('accepts a call, relays the answer and ends with a recorded duration', async () => {
    const { service, realtime } = setup();
    const started = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    const callId = started.call.id;

    await expect(service.acceptCall(callId, 'u-caller', { answer: ANSWER })).rejects.toThrow(
      ForbiddenException,
    );

    const accepted = await service.acceptCall(callId, 'u-callee', { answer: ANSWER });
    expect(accepted.call.status).toBe('ONGOING');
    expect(accepted.call.answeredAt).not.toBeNull();
    expect(accepted.call.direction).toBe('incoming');

    const acceptedEvent = realtime.emitToUser.mock.calls.find((call: any[]) => call[1] === 'call:accepted');
    expect(acceptedEvent?.[0]).toBe('u-caller');
    expect(acceptedEvent?.[2].answer).toBe(ANSWER.sdp);
    expect(acceptedEvent?.[2].call.otherUser.username).toBe('kai');

    await expect(service.acceptCall(callId, 'u-callee', { answer: ANSWER })).rejects.toThrow(
      /already ongoing/,
    );
    await expect(service.rejectCall(callId, 'u-callee')).rejects.toThrow(/end it instead/);

    await jest.advanceTimersByTimeAsync(12_000);
    const ended = await service.endCall(callId, 'u-callee');
    expect(ended.call.status).toBe('ENDED');
    expect(ended.call.durationSeconds).toBe(12);

    const endedEvents = realtime.emitToUser.mock.calls.filter((call: any[]) => call[1] === 'call:ended');
    expect(endedEvents).toHaveLength(2);
    const forCaller = endedEvents.find((call: any[]) => call[0] === 'u-caller')![2];
    const forCallee = endedEvents.find((call: any[]) => call[0] === 'u-callee')![2];
    expect(forCaller.reason).toBe('ended');
    expect(forCaller.call.otherUser.username).toBe('kai');
    expect(forCallee.call.otherUser.username).toBe('nova');
    expect(forCallee.call.durationSeconds).toBe(12);

    // Ending again is idempotent and keeps the recorded duration.
    const again = await service.endCall(callId, 'u-caller');
    expect(again.call.status).toBe('ENDED');
    expect(again.call.durationSeconds).toBe(12);

    // SDP is cleared from the database when the call ends.
    const stored = await (service as any).prisma.call.findUnique({ where: { id: callId } });
    expect(stored.offerSdp).toBeNull();
    expect(stored.answerSdp).toBeNull();
  });

  it('rejects and cancels ringing calls, and times out unanswered calls as missed', async () => {
    const { service, realtime, calls } = setup();
    const first = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    await expect(service.rejectCall(first.call.id, 'u-caller')).rejects.toThrow(ForbiddenException);
    const rejected = await service.rejectCall(first.call.id, 'u-callee');
    expect(rejected.call.status).toBe('REJECTED');
    expect(rejected.call.durationSeconds).toBe(0);
    expect(rejected.call.isMissed).toBe(true);
    expect((await service.rejectCall(first.call.id, 'u-callee')).call.status).toBe('REJECTED');

    const second = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    const cancelled = await service.endCall(second.call.id, 'u-caller');
    expect(cancelled.call.status).toBe('CANCELLED');
    expect(cancelled.call.direction).toBe('outgoing');
    expect(cancelled.call.isMissed).toBe(false);

    const third = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    realtime.emitToUser.mockClear();
    await jest.advanceTimersByTimeAsync(36_000);
    expect(calls.get(third.call.id).status).toBe('MISSED');
    expect(calls.get(third.call.id).endedAt).not.toBeNull();
    const timeoutEvents = realtime.emitToUser.mock.calls.filter((call: any[]) => call[1] === 'call:ended');
    expect(timeoutEvents).toHaveLength(2);
    const forCaller = timeoutEvents.find((call: any[]) => call[0] === 'u-caller')![2];
    const forCallee = timeoutEvents.find((call: any[]) => call[0] === 'u-callee')![2];
    expect(forCaller.reason).toBe('timeout');
    expect(forCaller.call.status).toBe('MISSED');
    expect(forCaller.call.isMissed).toBe(false);
    expect(forCallee.call.isMissed).toBe(true);
  });

  it('declines to accept when the caller has gone offline or call expired', async () => {
    const { service, online } = setup();
    const first = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    online.delete('u-caller');
    await expect(service.acceptCall(first.call.id, 'u-callee', { answer: ANSWER })).rejects.toThrow(
      ConflictException,
    );

    online.add('u-caller');
    const second = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    await jest.advanceTimersByTimeAsync(36_000);
    await expect(service.acceptCall(second.call.id, 'u-callee', { answer: ANSWER })).rejects.toThrow(
      /no longer ringing/,
    );
  });

  it('relays ICE candidates only between participants of a live call', async () => {
    const { service, realtime } = setup();
    const started = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    const candidate = { candidate: 'candidate:1 1 UDP 1 127.0.0.1 5000 typ host', sdpMid: '0', sdpMLineIndex: 0 };
    await service.sendIceCandidate(started.call.id, 'u-caller', { candidate });
    const ice = realtime.emitToUser.mock.calls.find((call: any[]) => call[1] === 'call:ice');
    expect(ice?.[0]).toBe('u-callee');
    expect(ice?.[2].candidate.candidate).toBe(candidate.candidate);

    await expect(service.sendIceCandidate(started.call.id, 'u-third', { candidate })).rejects.toThrow(
      ForbiddenException,
    );
    await service.endCall(started.call.id, 'u-caller');
    await expect(service.sendIceCandidate(started.call.id, 'u-callee', { candidate })).rejects.toThrow(
      /already ended/,
    );
  });

  it('builds call history with incoming, outgoing, missed and return-call data', async () => {
    const { service } = setup();
    // Viewing history as u-callee: an outgoing call they placed and had answered.
    const answered = await service.startCall('u-callee', { calleeId: 'u-caller', offer: OFFER });
    await service.acceptCall(answered.call.id, 'u-caller', { answer: ANSWER });
    await jest.advanceTimersByTimeAsync(65_000);
    await service.endCall(answered.call.id, 'u-callee');

    // Another outgoing call cancelled before answer.
    const outgoingCancelled = await service.startCall('u-callee', { calleeId: 'u-caller', offer: OFFER });
    await service.endCall(outgoingCancelled.call.id, 'u-callee');

    // Incoming call the callee rejected (missed).
    const incoming = await service.startCall('u-third', { calleeId: 'u-callee', offer: OFFER });
    await service.rejectCall(incoming.call.id, 'u-callee');

    // Incoming answered call (9 seconds).
    const incomingAnswered = await service.startCall('u-third', { calleeId: 'u-callee', offer: OFFER });
    await service.acceptCall(incomingAnswered.call.id, 'u-callee', { answer: ANSWER });
    await jest.advanceTimersByTimeAsync(9_000);
    await service.endCall(incomingAnswered.call.id, 'u-third');

    // Incoming call cancelled by its caller before answer (missed for callee).
    const incomingCancelled = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    await service.endCall(incomingCancelled.call.id, 'u-caller');

    const all = await service.history('u-callee', 'all');
    expect(all.counts).toEqual({ all: 5, incoming: 1, outgoing: 2, missed: 2 });
    expect(all.calls).toHaveLength(5);
    expect(all.calls.every((call: any) => call.otherUser?.id)).toBe(true);

    const missed = await service.history('u-callee', 'missed');
    expect(missed.calls).toHaveLength(2);
    expect(missed.calls.every((call: any) => call.isMissed && call.direction === 'incoming')).toBe(true);

    const incomingAnsweredRow = all.calls.find((call: any) => call.id === incomingAnswered.call.id)!;
    expect(incomingAnsweredRow.status).toBe('ENDED');
    expect(incomingAnsweredRow.durationSeconds).toBe(9);
    expect(incomingAnsweredRow.direction).toBe('incoming');

    const outgoing = await service.history('u-callee', 'outgoing');
    expect(outgoing.calls).toHaveLength(2);
    expect(outgoing.calls.find((call: any) => call.id === answered.call.id)!.durationSeconds).toBe(65);
    expect(outgoing.calls.find((call: any) => call.id === outgoingCancelled.call.id)!.status).toBe('CANCELLED');

    const incomingHistory = await service.history('u-callee', 'incoming');
    expect(incomingHistory.calls).toHaveLength(1);
    expect(incomingHistory.calls[0].id).toBe(incomingAnswered.call.id);
    expect(incomingHistory.calls[0].status).toBe('ENDED');
    expect(
      incomingHistory.calls.every((call: any) => call.direction === 'incoming' && !call.isMissed),
    ).toBe(true);

    const callerOutgoing = await service.history('u-caller', 'outgoing');
    expect(callerOutgoing.calls.some((call: any) => call.id === incomingCancelled.call.id)).toBe(true);
    expect((await service.history('u-caller', 'invalid')).filter).toBe('all');
  });

  it('ends active calls when a participant goes offline', async () => {
    const { service, realtime } = setup();
    service.onModuleInit();
    expect(realtime.onUserOffline).toHaveBeenCalledTimes(1);

    // Ongoing call: callee disconnects -> ENDED with duration, caller notified.
    const ongoing = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    await service.acceptCall(ongoing.call.id, 'u-callee', { answer: ANSWER });
    await jest.advanceTimersByTimeAsync(4_000);
    await service.handleUserOffline('u-callee');
    const callerHistory = await service.history('u-caller', 'all');
    const endedOngoing = callerHistory.calls.find((call: any) => call.id === ongoing.call.id)!;
    expect(endedOngoing.status).toBe('ENDED');
    expect(endedOngoing.durationSeconds).toBe(4);
    expect(realtime.emitToUser).toHaveBeenCalledWith(
      'u-caller',
      'call:ended',
      expect.objectContaining({ reason: 'disconnected', status: 'ENDED' }),
    );

    // Ringing call: caller disconnects -> CANCELLED (counts as missed for callee).
    const callerDropped = await service.startCall('u-caller', { calleeId: 'u-callee', offer: OFFER });
    await service.handleUserOffline('u-caller');
    const calleeMissed = await service.history('u-callee', 'missed');
    expect(calleeMissed.calls.find((call: any) => call.id === callerDropped.call.id)!.status).toBe('CANCELLED');

    // Ringing call: callee disconnects -> MISSED (no answer for the caller).
    const calleeDropped = await service.startCall('u-third', { calleeId: 'u-callee', offer: OFFER });
    await service.handleUserOffline('u-callee');
    const thirdOutgoing = await service.history('u-third', 'outgoing');
    const missedRow = thirdOutgoing.calls.find((call: any) => call.id === calleeDropped.call.id)!;
    expect(missedRow.status).toBe('MISSED');
    expect(missedRow.isMissed).toBe(false);
    service.onModuleDestroy();
  });
});

describe('Video calls', () => {
  it('places a video call, relays the answer and records video duration', async () => {
    const { service, realtime } = setup();
    const started = await service.startCall('u-caller', {
      calleeId: 'u-callee',
      kind: 'VIDEO',
      offer: VIDEO_OFFER,
    });
    expect(started.call.kind).toBe('VIDEO');
    expect(started.call.status).toBe('RINGING');

    const incoming = realtime.emitToUser.mock.calls.find((call: any[]) => call[1] === 'call:incoming');
    expect(incoming?.[0]).toBe('u-callee');
    expect(incoming?.[2].call.kind).toBe('VIDEO');
    expect(incoming?.[2].call.offer).toBe(signalingSdp(VIDEO_OFFER.sdp.trim()));
    expect(incoming?.[2].call.otherUser.username).toBe('nova');

    // An audio-only answer cannot complete a video call; the call keeps ringing.
    await expect(service.acceptCall(started.call.id, 'u-callee', { answer: ANSWER })).rejects.toThrow(
      /video media line/,
    );
    const stillRinging = await service.history('u-caller', 'all', 'video');
    expect(stillRinging.calls[0].status).toBe('RINGING');

    const accepted = await service.acceptCall(started.call.id, 'u-callee', { answer: VIDEO_ANSWER });
    expect(accepted.call.status).toBe('ONGOING');
    expect(accepted.call.kind).toBe('VIDEO');
    const acceptedEvent = realtime.emitToUser.mock.calls.find((call: any[]) => call[1] === 'call:accepted');
    expect(acceptedEvent?.[0]).toBe('u-caller');
    expect(acceptedEvent?.[2].answer).toBe(VIDEO_ANSWER.sdp);
    expect(acceptedEvent?.[2].call.kind).toBe('VIDEO');

    await jest.advanceTimersByTimeAsync(7_000);
    const ended = await service.endCall(started.call.id, 'u-callee');
    expect(ended.call.status).toBe('ENDED');
    expect(ended.call.kind).toBe('VIDEO');
    expect(ended.call.durationSeconds).toBe(7);
    const endedEvents = realtime.emitToUser.mock.calls.filter((call: any[]) => call[1] === 'call:ended');
    expect(endedEvents).toHaveLength(2);
    for (const event of endedEvents) expect(event[2].call.kind).toBe('VIDEO');
  });

  it('rejects mismatched SDP kinds, unknown kinds and shares busy state with voice', async () => {
    const { service } = setup();
    await expect(
      service.startCall('u-caller', { calleeId: 'u-callee', kind: 'VIDEO', offer: OFFER }),
    ).rejects.toThrow(/video media line/);
    await expect(
      service.startCall('u-caller', { calleeId: 'u-callee', kind: 'VOICE', offer: VIDEO_OFFER }),
    ).rejects.toThrow(/cannot include video/);
    await expect(
      service.startCall('u-caller', { calleeId: 'u-callee', kind: 'HOLOGRAM', offer: VIDEO_OFFER }),
    ).rejects.toThrow(/VOICE or VIDEO/);

    const video = await service.startCall('u-caller', {
      calleeId: 'u-callee',
      kind: 'VIDEO',
      offer: VIDEO_OFFER,
    });
    // One active call per user across both kinds.
    await expect(service.startCall('u-caller', { calleeId: 'u-third', offer: OFFER })).rejects.toThrow(
      /already in a call/,
    );
    await expect(service.startCall('u-third', { calleeId: 'u-callee', offer: OFFER })).rejects.toThrow(
      /already in another call/,
    );
    await service.endCall(video.call.id, 'u-caller');
  });

  it('keeps voice and video history counts separate', async () => {
    const { service } = setup();
    // Voice call placed by u-callee and answered.
    const voice = await service.startCall('u-callee', { calleeId: 'u-caller', offer: OFFER });
    await service.acceptCall(voice.call.id, 'u-caller', { answer: ANSWER });
    await jest.advanceTimersByTimeAsync(5_000);
    await service.endCall(voice.call.id, 'u-callee');

    // Incoming video call answered by u-callee (11 seconds).
    const incomingVideo = await service.startCall('u-third', {
      calleeId: 'u-callee',
      kind: 'VIDEO',
      offer: VIDEO_OFFER,
    });
    await service.acceptCall(incomingVideo.call.id, 'u-callee', { answer: VIDEO_ANSWER });
    await jest.advanceTimersByTimeAsync(11_000);
    await service.endCall(incomingVideo.call.id, 'u-third');

    // Incoming video call declined by u-callee (missed video).
    const declinedVideo = await service.startCall('u-third', {
      calleeId: 'u-callee',
      kind: 'VIDEO',
      offer: VIDEO_OFFER,
    });
    await service.rejectCall(declinedVideo.call.id, 'u-callee');

    // Outgoing video call cancelled before answer.
    const cancelledVideo = await service.startCall('u-callee', {
      calleeId: 'u-caller',
      kind: 'VIDEO',
      offer: VIDEO_OFFER,
    });
    await service.endCall(cancelledVideo.call.id, 'u-callee');

    const videoAll = await service.history('u-callee', 'all', 'video');
    expect(videoAll.kind).toBe('video');
    expect(videoAll.counts).toEqual({ all: 3, incoming: 1, outgoing: 1, missed: 1 });
    expect(videoAll.calls).toHaveLength(3);
    expect(videoAll.calls.every((call: any) => call.kind === 'VIDEO')).toBe(true);
    const answeredRow = videoAll.calls.find((call: any) => call.id === incomingVideo.call.id);
    expect(answeredRow!.status).toBe('ENDED');
    expect(answeredRow!.direction).toBe('incoming');
    expect(answeredRow!.durationSeconds).toBe(11);
    expect(answeredRow!.otherUser?.username).toBe('amara');

    const missed = await service.history('u-callee', 'missed', 'video');
    expect(missed.calls.map((call: any) => call.id)).toEqual([declinedVideo.call.id]);
    expect(missed.calls[0].isMissed).toBe(true);
    const outgoing = await service.history('u-callee', 'outgoing', 'video');
    expect(outgoing.calls.map((call: any) => call.id)).toEqual([cancelledVideo.call.id]);
    const incoming = await service.history('u-callee', 'incoming', 'video');
    expect(incoming.calls.map((call: any) => call.id)).toEqual([incomingVideo.call.id]);

    // Voice history stays voice-only even though video calls also exist.
    const voiceAll = await service.history('u-callee', 'all', 'voice');
    expect(voiceAll.kind).toBe('voice');
    expect(voiceAll.counts).toEqual({ all: 1, incoming: 0, outgoing: 1, missed: 0 });
    expect(voiceAll.calls.every((call: any) => call.kind === 'VOICE')).toBe(true);
    expect((await service.history('u-callee', 'all')).calls).toHaveLength(4);
    expect((await service.history('u-callee', 'all', 'invalid')).kind).toBe('all');
  });

  it('notifies the other participant when a video call rings out', async () => {
    const { service, realtime } = setup();
    const started = await service.startCall('u-caller', {
      calleeId: 'u-callee',
      kind: 'VIDEO',
      offer: VIDEO_OFFER,
    });
    await jest.advanceTimersByTimeAsync(36_000);
    const endedEvents = realtime.emitToUser.mock.calls.filter((call: any[]) => call[1] === 'call:ended');
    expect(endedEvents).toHaveLength(2);
    const forCaller = endedEvents.find((call: any[]) => call[0] === 'u-caller')![2];
    const forCallee = endedEvents.find((call: any[]) => call[0] === 'u-callee')![2];
    expect(forCaller.call.kind).toBe('VIDEO');
    expect(forCallee.call.kind).toBe('VIDEO');
    expect(forCallee.call.isMissed).toBe(true);
    const missed = await service.history('u-callee', 'missed', 'video');
    expect(missed.calls.map((call: any) => call.id)).toEqual([started.call.id]);
  });
});
