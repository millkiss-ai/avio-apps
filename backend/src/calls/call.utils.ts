import { BadRequestException } from '@nestjs/common';

export const CALL_STATUSES = [
  'RINGING',
  'ONGOING',
  'ENDED',
  'MISSED',
  'REJECTED',
  'CANCELLED',
  'FAILED',
] as const;

export const ACTIVE_CALL_STATUSES = ['RINGING', 'ONGOING'] as const;
export const TERMINAL_CALL_STATUSES = ['ENDED', 'MISSED', 'REJECTED', 'CANCELLED', 'FAILED'] as const;

/** Incoming calls that were never answered (missed, declined, or cancelled by caller). */
export const MISSED_CALL_STATUSES = ['MISSED', 'REJECTED', 'CANCELLED'] as const;

export const CALL_FILTERS = ['all', 'missed', 'incoming', 'outgoing'] as const;
export type CallFilter = (typeof CALL_FILTERS)[number];

/** What a call carries: audio only, or audio + camera video. */
export const CALL_KINDS = ['VOICE', 'VIDEO'] as const;
export type CallKind = (typeof CALL_KINDS)[number];

/** History buckets are per call kind so voice and video histories stay separate. */
export const CALL_KIND_FILTERS = ['all', 'voice', 'video'] as const;
export type CallKindFilter = (typeof CALL_KIND_FILTERS)[number];

export const MAX_SDP_LENGTH = 60_000;
export const MAX_ICE_CANDIDATE_LENGTH = 2_000;

export function isTerminalCallStatus(status: string): boolean {
  return (TERMINAL_CALL_STATUSES as readonly string[]).includes(status);
}

export function normalizeCallFilter(value: unknown): CallFilter {
  const filter = typeof value === 'string' ? value.trim().toLowerCase() : '';
  return (CALL_FILTERS as readonly string[]).includes(filter) ? (filter as CallFilter) : 'all';
}

/** Stored call kind, defaulting legacy rows without one to VOICE. */
export function callKindOf(call: { kind?: unknown }): CallKind {
  return call?.kind === 'VIDEO' ? 'VIDEO' : 'VOICE';
}

/** Kind supplied when placing a call: missing means VOICE, unknown is rejected. */
export function parseCallKind(value: unknown): CallKind {
  if (value === undefined || value === null || value === '') return 'VOICE';
  if (typeof value !== 'string') {
    throw new BadRequestException('Call kind must be VOICE or VIDEO');
  }
  const kind = value.trim().toUpperCase();
  if (!(CALL_KINDS as readonly string[]).includes(kind)) {
    throw new BadRequestException('Call kind must be VOICE or VIDEO');
  }
  return kind as CallKind;
}

/** History kind filter: all, voice or video (anything unknown means all). */
export function normalizeCallKindFilter(value: unknown): CallKindFilter {
  const filter = typeof value === 'string' ? value.trim().toLowerCase() : '';
  return (CALL_KIND_FILTERS as readonly string[]).includes(filter)
    ? (filter as CallKindFilter)
    : 'all';
}

/** True when an SDP contains an active or rejected video media line (`m=video`). */
export function sdpHasVideo(sdp: string): boolean {
  return sdp
    .replace(/\r\n/g, '\n')
    .replace(/\r/g, '\n')
    .split('\n')
    .some((line) => line.startsWith('m=video '));
}

/**
 * A VIDEO call must negotiate a video m-line and a VOICE call must not, so the
 * UI never promises video that the peer connection cannot carry.
 */
export function assertSdpMatchesKind(sdp: string, kind: CallKind, role: SdpKind): void {
  const hasVideo = sdpHasVideo(sdp);
  if (kind === 'VIDEO' && !hasVideo) {
    throw new BadRequestException(`A video call ${role} must include a video media line`);
  }
  if (kind === 'VOICE' && hasVideo) {
    throw new BadRequestException(`A voice call ${role} cannot include video`);
  }
}

export type SdpKind = 'offer' | 'answer';

/**
 * Accepts `{ type, sdp }` (or a raw SDP string) from signaling bodies and
 * returns a trimmed SDP string, rejecting malformed or oversized payloads.
 */
export function normalizeSdp(value: unknown, kind: SdpKind): string {
  let type: unknown;
  let sdp: unknown;
  if (typeof value === 'string') {
    sdp = value;
  } else if (value && typeof value === 'object') {
    const record = value as Record<string, unknown>;
    type = record.type;
    sdp = record.sdp;
  }
  if (type !== undefined && type !== kind) {
    throw new BadRequestException(`Expected a session description of type "${kind}"`);
  }
  if (typeof sdp !== 'string') {
    throw new BadRequestException(`A ${kind} SDP is required to place this call`);
  }
  const trimmed = sdp.trim();
  if (trimmed.length < 20 || !trimmed.startsWith('v=0')) {
    throw new BadRequestException(`The ${kind} SDP is not valid`);
  }
  if (trimmed.length > MAX_SDP_LENGTH) {
    throw new BadRequestException(`The ${kind} SDP is too large`);
  }
  return trimmed;
}

/**
 * SDP relayed to peers over signaling must use CRLF line endings and end with
 * one: Chrome/libwebrtc rejects a final SDP line that is not CRLF-terminated.
 * The database keeps the trimmed SDP, so this is applied when emitting it.
 */
export function signalingSdp(sdp: string): string {
  const normalized = sdp.replace(/\r\n/g, '\n').replace(/\r/g, '\n').replace(/\n+$/g, '');
  return `${normalized.replace(/\n/g, '\r\n')}\r\n`;
}

export interface NormalizedIceCandidate {
  candidate: string;
  sdpMid: string | null;
  sdpMLineIndex: number | null;
}

/** Validates a trickled ICE candidate relayed between the two call participants. */
export function normalizeIceCandidate(value: unknown): NormalizedIceCandidate {
  const record =
    value && typeof value === 'object' ? (value as Record<string, unknown>) : {};
  const candidate = record.candidate;
  if (typeof candidate !== 'string' || candidate.length > MAX_ICE_CANDIDATE_LENGTH) {
    throw new BadRequestException('Invalid ICE candidate');
  }
  const trimmed = candidate.trim();
  // An empty candidate signals end-of-candidates; otherwise it must look like a real ICE line.
  if (trimmed.length > 0 && !trimmed.startsWith('candidate:') && !trimmed.startsWith('a=candidate:')) {
    throw new BadRequestException('Invalid ICE candidate');
  }
  const sdpMid =
    typeof record.sdpMid === 'string' && record.sdpMid.length <= 128 ? record.sdpMid : null;
  const rawIndex = record.sdpMLineIndex;
  const sdpMLineIndex =
    typeof rawIndex === 'number' && Number.isInteger(rawIndex) && rawIndex >= 0 && rawIndex < 1024
      ? rawIndex
      : null;
  return { candidate: trimmed, sdpMid, sdpMLineIndex };
}

export function callDirection(
  call: { callerId: string; calleeId: string },
  userId: string,
): 'incoming' | 'outgoing' {
  return call.calleeId === userId ? 'incoming' : 'outgoing';
}

/** "Missed" is always from the receiver's perspective: incoming and never answered. */
export function isMissedCall(
  call: { callerId: string; calleeId: string; status: string },
  userId: string,
): boolean {
  return (
    callDirection(call, userId) === 'incoming' &&
    (MISSED_CALL_STATUSES as readonly string[]).includes(call.status)
  );
}

/** Whole seconds between answer and end, never negative. */
export function callDurationSeconds(answeredAt?: Date | string | null, endedAt?: Date | string | null): number {
  if (!answeredAt || !endedAt) return 0;
  const start = new Date(answeredAt).getTime();
  const end = new Date(endedAt).getTime();
  if (!Number.isFinite(start) || !Number.isFinite(end) || end <= start) return 0;
  return Math.round((end - start) / 1000);
}

/** Normalises ICE server configuration for the mobile WebRTC peer connection. */
export function parseIceServers(raw: string | undefined): Array<Record<string, unknown>> {
  const fallback = [
    { urls: ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302'] },
  ];
  const value = (raw ?? '').trim();
  if (!value) return fallback;
  try {
    const parsed = JSON.parse(value);
    if (!Array.isArray(parsed)) return fallback;
    const servers = parsed
      .filter((item) => item && typeof item === 'object' && item.urls)
      .map((item) => {
        const entry = item as Record<string, unknown>;
        const urls = Array.isArray(entry.urls)
          ? entry.urls.filter((url): url is string => typeof url === 'string' && url.length > 0)
          : typeof entry.urls === 'string'
            ? [entry.urls]
            : [];
        const clean: Record<string, unknown> = { urls };
        if (typeof entry.username === 'string') clean.username = entry.username;
        if (typeof entry.credential === 'string') clean.credential = entry.credential;
        return clean;
      })
      .filter((item) => (item.urls as string[]).length > 0);
    return servers.length ? servers : fallback;
  } catch {
    return fallback;
  }
}

export function ringTimeoutMsFromEnv(raw: string | undefined): number {
  const parsed = Number(raw);
  if (Number.isFinite(parsed) && parsed >= 1_000 && parsed <= 120_000) return Math.round(parsed);
  return 35_000;
}
