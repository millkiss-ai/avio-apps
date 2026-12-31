import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
  Optional,
  ServiceUnavailableException,
} from '@nestjs/common';
import { EconomyService } from '../economy/economy.service';
import { PrismaService } from '../prisma/prisma.service';
import { RealtimeGateway } from '../realtime/realtime.gateway';
import { ONLINE_WINDOW_MS } from '../discovery/discovery.service';
import { isOnlineAt } from '../profile/profile.utils';
import {
  CHAT_LIMITS,
  MESSAGE_TYPES,
  MESSAGE_TYPE_LABELS,
  REACTION_EMOJIS,
  REPORT_REASONS,
  STICKER_PACKS,
  STICKERS,
  findSticker,
} from './chat.constants';
import { LANGUAGES, normalizeLanguage } from './languages';
import { detectLanguage } from './language-detect';
import { TranslationService } from './translation.service';
import { mapLimit, previewText, validateChatMedia } from './chat.utils';

export interface ViewerSettings {
  preferredLanguage: string;
  translationEnabled: boolean;
  translateOutgoing: boolean;
}

const CHAT_USER_SELECT = {
  id: true,
  username: true,
  fullName: true,
  country: true,
  lastActiveAt: true,
  language: true,
  profile: {
    select: {
      displayName: true,
      avatarUrl: true,
      isVerified: true,
      rank: true,
      location: true,
      age: true,
      preferredLanguage: true,
      translationEnabled: true,
      translateOutgoing: true,
    },
  },
} as const;

const CONVERSATION_INCLUDE = {
  members: { include: { user: { select: CHAT_USER_SELECT } } },
} as const;

const MESSAGE_INCLUDE = {
  reactions: true,
  translations: true,
  replyTo: {
    select: {
      id: true,
      senderId: true,
      type: true,
      text: true,
      stickerId: true,
      mediaName: true,
      deletedAt: true,
    },
  },
} as const;

@Injectable()
export class ChatService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly realtime: RealtimeGateway,
    private readonly translations: TranslationService,
    @Optional() private readonly economy?: EconomyService,
  ) {}

  // ---------------------------------------------------------------------------
  // Options & translation settings (Page 23)
  // ---------------------------------------------------------------------------

  options() {
    return {
      languages: LANGUAGES,
      stickerPacks: STICKER_PACKS,
      stickers: STICKERS,
      reactionEmojis: REACTION_EMOJIS,
      reportReasons: REPORT_REASONS,
      messageTypes: [...MESSAGE_TYPES],
      limits: CHAT_LIMITS,
    };
  }

  private settingsFromUser(user: any): ViewerSettings {
    return {
      preferredLanguage:
        normalizeLanguage(user?.profile?.preferredLanguage) ??
        normalizeLanguage(user?.language) ??
        'en',
      translationEnabled: user?.profile?.translationEnabled !== false,
      translateOutgoing: user?.profile?.translateOutgoing === true,
    };
  }

  private async settingsFor(userId: string): Promise<ViewerSettings> {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: {
        language: true,
        profile: {
          select: { preferredLanguage: true, translationEnabled: true, translateOutgoing: true },
        },
      },
    });
    return this.settingsFromUser(user);
  }

  private translationMode() {
    const provider = (process.env.TRANSLATION_PROVIDER ?? 'auto').trim().toLowerCase();
    const networkDisabled =
      provider === 'offline' || process.env.TRANSLATION_DISABLE_NETWORK === 'true';
    return {
      provider,
      networkDisabled,
    };
  }

  async translationSettings(userId: string) {
    const settings = await this.settingsFor(userId);
    const { provider, networkDisabled } = this.translationMode();
    return {
      ...settings,
      detectedLanguage: settings.preferredLanguage,
      languages: LANGUAGES,
      provider,
      networkTranslationDisabled: networkDisabled,
    };
  }

  async updateTranslationSettings(
    userId: string,
    body: { preferredLanguage?: unknown; translationEnabled?: unknown; translateOutgoing?: unknown },
  ) {
    const input = body ?? {};
    const profileData: Record<string, any> = {};
    if (input.preferredLanguage !== undefined) {
      const language = normalizeLanguage(input.preferredLanguage);
      if (!language) throw new BadRequestException('Choose a supported language');
      profileData.preferredLanguage = language;
    }
    if (input.translationEnabled !== undefined) {
      if (typeof input.translationEnabled !== 'boolean') {
        throw new BadRequestException('translationEnabled must be true or false');
      }
      profileData.translationEnabled = input.translationEnabled;
    }
    if (input.translateOutgoing !== undefined) {
      if (typeof input.translateOutgoing !== 'boolean') {
        throw new BadRequestException('translateOutgoing must be true or false');
      }
      profileData.translateOutgoing = input.translateOutgoing;
    }
    if (Object.keys(profileData).length) {
      const profile = await this.prisma.profile.findUnique({
        where: { userId },
        select: { id: true },
      });
      if (!profile) throw new NotFoundException('Profile not found');
      await this.prisma.profile.update({ where: { userId }, data: profileData });
    }
    return this.translationSettings(userId);
  }

  // ---------------------------------------------------------------------------
  // Small helpers
  // ---------------------------------------------------------------------------

  private async touchUser(userId: string) {
    await this.prisma.user
      .update({ where: { id: userId }, data: { lastActiveAt: new Date() } })
      .catch(() => undefined);
  }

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

  private otherMemberOf(conv: any, userId: string): any | null {
    return (conv.members as any[]).find((member) => member.userId !== userId) ?? null;
  }

  private memberRows(conv: any) {
    return (conv.members as any[]).map((memberRow) => {
      const other = this.otherMemberOf(conv, memberRow.userId);
      return {
        member: { ...memberRow, conversation: conv },
        settings: this.settingsFromUser(memberRow.user),
        partnerLanguage: other ? this.settingsFromUser(other.user).preferredLanguage : null,
      };
    });
  }

  private async blockedIdsFor(userId: string): Promise<Set<string>> {
    const blocks = await this.prisma.block.findMany({
      where: { OR: [{ blockerId: userId }, { blockedId: userId }] },
      select: { blockerId: true, blockedId: true },
    });
    return new Set(blocks.map((block) => (block.blockerId === userId ? block.blockedId : block.blockerId)));
  }

  private async isBlockedBetween(a: string, b: string): Promise<boolean> {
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

  private async requireMember(userId: string, conversationId: string): Promise<any> {
    const member = await this.prisma.conversationMember.findUnique({
      where: { conversationId_userId: { conversationId, userId } },
      include: { conversation: { include: CONVERSATION_INCLUDE } },
    });
    if (!member) throw new NotFoundException('Conversation not found');
    return member;
  }

  private replyPreview(reply: any) {
    if (!reply) return null;
    const deleted = !!reply.deletedAt;
    const sticker = findSticker(reply.stickerId);
    let text = deleted ? '' : previewText(reply.text, 120);
    if (!deleted && reply.type === 'STICKER' && sticker) text = `${sticker.emoji} ${sticker.label}`;
    if (!deleted && !text) {
      const labels: Record<string, string> = {
        IMAGE: '📷 Photo',
        VIDEO: '🎥 Video',
        AUDIO: '🎤 Voice message',
        FILE: reply.mediaName ? `📎 ${reply.mediaName}` : '📎 File',
      };
      text = labels[reply.type] ?? 'Message';
    }
    return {
      id: reply.id,
      senderId: reply.senderId,
      type: reply.type,
      text,
      deleted,
      mediaName: deleted ? null : reply.mediaName ?? null,
      stickerId: deleted ? null : reply.stickerId ?? null,
    };
  }

  private reactionSummary(reactions: any[], viewerId: string) {
    const grouped = new Map<string, { emoji: string; count: number; reactedByMe: boolean }>();
    for (const reaction of reactions ?? []) {
      const entry = grouped.get(reaction.emoji) ?? { emoji: reaction.emoji, count: 0, reactedByMe: false };
      entry.count += 1;
      if (reaction.userId === viewerId) entry.reactedByMe = true;
      grouped.set(reaction.emoji, entry);
    }
    return [...grouped.values()].sort((a, b) => b.count - a.count);
  }

  /** Which language (if any) a viewer should see this message translated into. */
  private translationTarget(
    raw: any,
    viewerId: string,
    settings: ViewerSettings,
    partnerLanguage: string | null,
  ): { target: string; outgoing: boolean } | null {
    if (raw.deletedAt || raw.type !== 'TEXT') return null;
    if (typeof raw.text !== 'string' || !raw.text.trim()) return null;
    const source = normalizeLanguage(raw.detectedLanguage);
    if (!source) return null;
    if (raw.senderId === viewerId) {
      // Translate outgoing messages into the recipient's language.
      if (!settings.translateOutgoing || !partnerLanguage) return null;
      const target = normalizeLanguage(partnerLanguage);
      if (!target || target === source) return null;
      return { target, outgoing: true };
    }
    if (!settings.translationEnabled) return null;
    const target = settings.preferredLanguage;
    if (!target || target === source) return null;
    return { target, outgoing: false };
  }

  private async serializeMessage(
    raw: any,
    viewerId: string,
    settings: ViewerSettings,
    partnerLanguage: string | null,
  ) {
    const deleted = !!raw.deletedAt;
    const sticker = deleted ? null : findSticker(raw.stickerId);
    const payload: Record<string, any> = {
      id: raw.id,
      conversationId: raw.conversationId,
      senderId: raw.senderId,
      type: raw.type,
      text: deleted ? '' : raw.text ?? '',
      detectedLanguage: deleted ? null : raw.detectedLanguage ?? null,
      mediaUrl: deleted ? null : raw.mediaUrl ?? null,
      mediaMime: deleted ? null : raw.mediaMime ?? null,
      mediaName: deleted ? null : raw.mediaName ?? null,
      mediaSize: deleted ? null : raw.mediaSize ?? null,
      durationMs: deleted ? null : raw.durationMs ?? null,
      stickerId: deleted ? null : raw.stickerId ?? null,
      sticker: sticker
        ? { id: sticker.id, emoji: sticker.emoji, label: sticker.label, packId: sticker.packId }
        : null,
      createdAt: raw.createdAt,
      editedAt: raw.editedAt ?? null,
      deleted,
      replyTo: deleted ? null : this.replyPreview(raw.replyTo),
      reactions: deleted ? [] : this.reactionSummary(raw.reactions ?? [], viewerId),
      translation: null as null | { language: string; text: string; provider: string },
      translationUnavailable: false,
    };
    if (deleted) return payload;

    const plan = this.translationTarget(raw, viewerId, settings, partnerLanguage);
    if (!plan) return payload;
    const existing = (raw.translations ?? []).find((item: any) => item.language === plan.target);
    if (existing) {
      if (existing.translatedText.trim().toLowerCase() !== raw.text.trim().toLowerCase()) {
        payload.translation = {
          language: existing.language,
          text: existing.translatedText,
          provider: existing.provider,
        };
      }
      return payload;
    }
    const result = await this.translations.translateMessageText(
      raw.id,
      raw.text,
      raw.detectedLanguage ?? null,
      plan.target,
    );
    if (result) {
      if (!result.unchanged) {
        payload.translation = {
          language: result.language,
          text: result.text,
          provider: result.provider,
        };
      }
    } else {
      payload.translationUnavailable = true;
    }
    return payload;
  }

  private async previewFor(
    raw: any,
    viewerId: string,
    settings: ViewerSettings,
    partnerLanguage: string | null,
  ) {
    if (!raw) return null;
    if (raw.deletedAt) {
      return {
        id: raw.id,
        type: raw.type,
        preview: 'Message deleted',
        originalPreview: 'Message deleted',
        translated: false,
        translationUnavailable: false,
        deleted: true,
        senderId: raw.senderId,
        createdAt: raw.createdAt,
        stickerId: null,
      };
    }
    let original = '';
    const sticker = findSticker(raw.stickerId);
    switch (raw.type) {
      case 'TEXT':
        original = previewText(raw.text, 140);
        break;
      case 'STICKER':
        original = sticker ? `${sticker.emoji} ${sticker.label}` : 'Sticker';
        break;
      case 'IMAGE':
        original = '📷 Photo';
        break;
      case 'VIDEO':
        original = '🎥 Video';
        break;
      case 'AUDIO':
        original = '🎤 Voice message';
        break;
      case 'FILE':
        original = `📎 ${raw.mediaName || 'File'}`;
        break;
      default:
        original = previewText(raw.text, 140) || MESSAGE_TYPE_LABELS[raw.type] || 'Message';
    }
    let preview = original;
    let translated = false;
    let translationUnavailable = false;
    if (raw.type === 'TEXT' && raw.text && raw.detectedLanguage) {
      const plan = this.translationTarget(raw, viewerId, settings, partnerLanguage);
      if (plan) {
        const base = previewText(raw.text, 140);
        const existing = (raw.translations ?? []).find((item: any) => item.language === plan.target);
        if (existing) {
          const text = previewText(existing.translatedText, 140);
          if (text.toLowerCase() !== base.toLowerCase()) {
            preview = text;
            translated = true;
          }
        } else {
          const result = await this.translations.translateMessageText(
            raw.id,
            raw.text,
            raw.detectedLanguage,
            plan.target,
          );
          if (result) {
            const text = previewText(result.text, 140);
            if (!result.unchanged && text.toLowerCase() !== base.toLowerCase()) {
              preview = text;
              translated = true;
            }
          } else {
            translationUnavailable = true;
          }
        }
      }
    }
    return {
      id: raw.id,
      type: raw.type,
      preview,
      originalPreview: original,
      translated,
      translationUnavailable,
      deleted: false,
      senderId: raw.senderId,
      createdAt: raw.createdAt,
      stickerId: raw.stickerId ?? null,
    };
  }

  private async summarizeMembership(
    member: any,
    mySettings: ViewerSettings,
    userId: string,
    opts: { force?: boolean } = {},
  ) {
    const conv = member.conversation;
    const otherMember = this.otherMemberOf(conv, userId);
    if (!otherMember) {
      return { visible: false, summary: null as any, other: null, otherSettings: null, last: null };
    }
    const otherSettings = this.settingsFromUser(otherMember.user);
    const partnerLanguage = otherSettings.preferredLanguage;
    const cutoff: Date | null = member.deletedAt ?? null;
    const last = await this.prisma.message.findFirst({
      where: {
        conversationId: conv.id,
        ...(cutoff ? { createdAt: { gt: cutoff } } : {}),
        hiddenFor: { none: { userId } },
      },
      orderBy: { createdAt: 'desc' },
      include: { translations: true },
    });
    // Pending requests and deleted chats stay hidden until something new arrives.
    if (!opts.force && !last && (conv.requestStatus === 'PENDING' || cutoff)) {
      return {
        visible: false,
        summary: null as any,
        other: this.userShape(otherMember.user),
        otherSettings,
        last: null,
      };
    }

    const sinceTime = Math.max(member.lastReadAt?.getTime() ?? 0, cutoff?.getTime() ?? 0);
    const unreadCount = await this.prisma.message.count({
      where: {
        conversationId: conv.id,
        senderId: { not: userId },
        createdAt: { gt: new Date(sinceTime) },
        deletedAt: null,
        hiddenFor: { none: { userId } },
      },
    });
    const other = this.userShape(otherMember.user);
    const lastMessage = await this.previewFor(last, userId, mySettings, partnerLanguage);
    const hasNew =
      !!last &&
      last.senderId !== userId &&
      !last.deletedAt &&
      Date.now() - new Date(last.createdAt).getTime() <= CHAT_LIMITS.newMessageWindowMs;
    const isPending = conv.requestStatus === 'PENDING';
    const incomingRequest = isPending && conv.requestedById !== userId;
    const summary = {
      id: conv.id,
      requestStatus: conv.requestStatus,
      requestedById: conv.requestedById ?? null,
      muted: member.muted === true,
      unreadCount,
      hasNew,
      isOnline: other.isOnline,
      lastMessage,
      lastMessageAt: last?.createdAt ?? conv.lastMessageAt ?? null,
      createdAt: conv.createdAt,
      updatedAt: conv.updatedAt,
      otherUser: other,
      isRequest: isPending,
      incomingRequest,
      canSend: !isPending || conv.requestedById === userId,
    };
    return { visible: true, summary, other, otherSettings, last };
  }

  // ---------------------------------------------------------------------------
  // Dashboard (Page 19) & requests (Page 21)
  // ---------------------------------------------------------------------------

  async getDashboard(userId: string, q?: string) {
    await this.touchUser(userId);
    const mySettings = await this.settingsFor(userId);
    const query = (q ?? '').trim().toLowerCase().slice(0, CHAT_LIMITS.maxSearchLength);
    const memberships = (await this.prisma.conversationMember.findMany({
      where: { userId },
      include: { conversation: { include: CONVERSATION_INCLUDE } },
    })) as any[];
    const blocked = await this.blockedIdsFor(userId);

    let matchingIds: Set<string> | null = null;
    if (query) {
      const rows = await this.prisma.message.findMany({
        where: {
          deletedAt: null,
          conversation: { members: { some: { userId } } },
          hiddenFor: { none: { userId } },
          OR: [
            { text: { contains: query, mode: 'insensitive' } },
            { mediaName: { contains: query, mode: 'insensitive' } },
            { translations: { some: { translatedText: { contains: query, mode: 'insensitive' } } } },
          ],
        },
        select: { conversationId: true },
        take: 400,
      });
      matchingIds = new Set(rows.map((row) => row.conversationId));
    }

    const conversations: any[] = [];
    const requests: any[] = [];
    const sentRequests: any[] = [];
    const onlineContacts = new Map<string, any>();

    for (const membership of memberships) {
      const conv = membership.conversation;
      if (conv.requestStatus === 'DECLINED') continue;
      const otherMember = this.otherMemberOf(conv, userId);
      if (!otherMember || blocked.has(otherMember.userId)) continue;
      const built = await this.summarizeMembership(membership, mySettings, userId);
      if (!built.visible || !built.summary) continue;
      const summary = built.summary;
      if (summary.requestStatus === 'PENDING') {
        (summary.incomingRequest ? requests : sentRequests).push(summary);
        continue;
      }
      conversations.push(summary);
      if (summary.isOnline) {
        onlineContacts.set(otherMember.userId, {
          user: summary.otherUser,
          conversationId: summary.id,
          lastMessageAt: summary.lastMessageAt,
        });
      }
    }

    const recentFirst = (a: any, b: any) =>
      new Date(b.lastMessageAt ?? b.createdAt).getTime() - new Date(a.lastMessageAt ?? a.createdAt).getTime();
    conversations.sort(recentFirst);
    requests.sort(recentFirst);
    sentRequests.sort(recentFirst);

    const counts = {
      all: conversations.length,
      unreadConversations: conversations.filter((item) => item.unreadCount > 0).length,
      unreadMessages: conversations.reduce((sum, item) => sum + (item.unreadCount ?? 0), 0),
      newMessages: conversations.filter((item) => item.hasNew).length,
      requests: requests.length,
      sentRequests: sentRequests.length,
      onlineContacts: onlineContacts.size,
    };

    const matchesQuery = (summary: any) => {
      if (!query) return true;
      const user = summary.otherUser;
      const name = `${user.profile?.displayName ?? ''} ${user.username ?? ''}`.toLowerCase();
      if (name.includes(query)) return true;
      if (matchingIds?.has(summary.id)) return true;
      const preview = `${summary.lastMessage?.preview ?? ''} ${summary.lastMessage?.originalPreview ?? ''}`.toLowerCase();
      return preview.includes(query);
    };
    const contacts = [...onlineContacts.values()].sort((a, b) =>
      String(a.user.profile?.displayName ?? a.user.username).localeCompare(
        String(b.user.profile?.displayName ?? b.user.username),
      ),
    );

    return {
      conversations: conversations.filter(matchesQuery),
      requests: requests.filter(matchesQuery),
      sentRequests: sentRequests.filter(matchesQuery),
      onlineContacts: contacts,
      counts,
      translation: mySettings,
    };
  }

  async getRequests(userId: string) {
    const dashboard = await this.getDashboard(userId);
    return {
      incoming: dashboard.requests,
      outgoing: dashboard.sentRequests,
      counts: {
        incoming: dashboard.counts.requests,
        outgoing: dashboard.counts.sentRequests,
      },
    };
  }

  // ---------------------------------------------------------------------------
  // Conversations (Pages 19, 20, 22)
  // ---------------------------------------------------------------------------

  async conversationInfo(userId: string, conversationId: string) {
    await this.touchUser(userId);
    const member = await this.requireMember(userId, conversationId);
    const conv = member.conversation;
    if (conv.requestStatus === 'DECLINED') throw new NotFoundException('Conversation not found');
    const otherMember = this.otherMemberOf(conv, userId);
    if (!otherMember) throw new NotFoundException('Conversation not found');
    if (await this.isBlockedBetween(userId, otherMember.userId)) {
      throw new NotFoundException('Conversation not found');
    }
    const mySettings = await this.settingsFor(userId);
    const built = await this.summarizeMembership(member, mySettings, userId, { force: true });
    const summary = built.summary!;
    const cutoff: Date | null = member.deletedAt ?? null;
    const mediaWhere: any = {
      conversationId,
      deletedAt: null,
      type: { in: ['IMAGE', 'VIDEO', 'AUDIO', 'FILE'] },
      hiddenFor: { none: { userId } },
      ...(cutoff ? { createdAt: { gt: cutoff } } : {}),
    };
    const grouped = await this.prisma.message.groupBy({
      by: ['type'],
      where: mediaWhere,
      _count: { _all: true },
    });
    const mediaCounts = { image: 0, video: 0, audio: 0, file: 0, total: 0 };
    for (const row of grouped as any[]) {
      const count = row._count?._all ?? 0;
      if (row.type === 'IMAGE') mediaCounts.image = count;
      else if (row.type === 'VIDEO') mediaCounts.video = count;
      else if (row.type === 'AUDIO') mediaCounts.audio = count;
      else if (row.type === 'FILE') mediaCounts.file = count;
      mediaCounts.total += count;
    }
    return {
      conversation: summary,
      otherUser: summary.otherUser,
      member: {
        muted: member.muted === true,
        lastReadAt: member.lastReadAt ?? null,
        deletedAt: member.deletedAt ?? null,
      },
      translation: mySettings,
      partnerLanguage: built.otherSettings?.preferredLanguage ?? mySettings.preferredLanguage,
      mediaCounts,
      canSend: summary.canSend,
      isRequest: summary.isRequest,
      incomingRequest: summary.incomingRequest,
      requestStatus: conv.requestStatus,
    };
  }

  /** Starts a 1:1 conversation or returns the existing one. New chats are message requests. */
  async startConversation(userId: string, otherUserId: string) {
    await this.touchUser(userId);
    if (!otherUserId) throw new BadRequestException('User is required');
    if (userId === otherUserId) throw new BadRequestException('Cannot start a conversation with yourself');
    const other = await this.prisma.user.findUnique({
      where: { id: otherUserId },
      select: { id: true, status: true },
    });
    if (!other || other.status !== 'ACTIVE') throw new NotFoundException('User not found');
    if (await this.isBlockedBetween(userId, otherUserId)) {
      throw new ForbiddenException('You cannot message this user');
    }

    const existing = await this.prisma.conversation.findFirst({
      where: {
        AND: [{ members: { some: { userId } } }, { members: { some: { userId: otherUserId } } }],
      },
      include: CONVERSATION_INCLUDE,
    });
    if (existing) {
      if (existing.requestStatus === 'DECLINED') {
        if (existing.requestedById === userId) {
          throw new ForbiddenException('Your chat request was declined');
        }
        // The person who declined can start over with a fresh request.
        await this.prisma.conversation.update({
          where: { id: existing.id },
          data: { requestStatus: 'PENDING', requestedById: userId },
        });
      }
      await this.prisma.conversationMember
        .update({
          where: { conversationId_userId: { conversationId: existing.id, userId } },
          data: { deletedAt: null },
        })
        .catch(() => undefined);
      return this.conversationInfo(userId, existing.id);
    }

    const created = await this.prisma.conversation.create({
      data: {
        requestStatus: 'PENDING',
        requestedById: userId,
        members: { create: [{ userId }, { userId: otherUserId }] },
      },
    });
    return this.conversationInfo(userId, created.id);
  }

  async listMessages(userId: string, conversationId: string) {
    const member = await this.requireMember(userId, conversationId);
    const conv = member.conversation;
    if (conv.requestStatus === 'DECLINED') {
      throw new ForbiddenException('This conversation is no longer available');
    }
    const otherMember = this.otherMemberOf(conv, userId);
    if (!otherMember) throw new NotFoundException('Conversation not found');
    if (await this.isBlockedBetween(userId, otherMember.userId)) {
      throw new ForbiddenException('This conversation is no longer available');
    }
    const mySettings = await this.settingsFor(userId);
    const otherSettings = this.settingsFromUser(otherMember.user);
    const cutoff: Date | null = member.deletedAt ?? null;
    const rows = await this.prisma.message.findMany({
      where: {
        conversationId,
        ...(cutoff ? { createdAt: { gt: cutoff } } : {}),
        hiddenFor: { none: { userId } },
      },
      orderBy: { createdAt: 'desc' },
      take: CHAT_LIMITS.maxMessages,
      include: MESSAGE_INCLUDE,
    });
    rows.reverse();
    const messages = await mapLimit(rows, 6, (row: any) =>
      this.serializeMessage(row, userId, mySettings, otherSettings.preferredLanguage),
    );
    const built = await this.summarizeMembership(member, mySettings, userId, { force: true });
    return {
      conversation: built.summary,
      otherUser: built.summary?.otherUser ?? this.userShape(otherMember.user),
      messages,
      myLastReadAt: member.lastReadAt ?? null,
      otherLastReadAt: otherMember.lastReadAt ?? null,
      translation: mySettings,
      partnerLanguage: otherSettings.preferredLanguage,
      canSend: built.summary?.canSend ?? true,
      requestStatus: conv.requestStatus,
      incomingRequest: built.summary?.incomingRequest ?? false,
    };
  }

  async markRead(userId: string, conversationId: string) {
    const member = await this.requireMember(userId, conversationId);
    const now = new Date();
    await this.prisma.conversationMember.update({
      where: { conversationId_userId: { conversationId, userId } },
      data: { lastReadAt: now },
    });
    const others = (member.conversation.members as any[])
      .filter((item) => item.userId !== userId)
      .map((item) => item.userId);
    this.realtime.emitToUsers(others, 'chat:read', {
      conversationId,
      userId,
      lastReadAt: now.toISOString(),
    });
    return { ok: true, lastReadAt: now.toISOString() };
  }

  private resolveMessageType(input: any): string {
    if (typeof input.type === 'string' && input.type.trim()) {
      const type = input.type.trim().toUpperCase();
      if ((MESSAGE_TYPES as readonly string[]).includes(type)) return type;
      throw new BadRequestException('Unsupported message type');
    }
    if (input.stickerId) return 'STICKER';
    if (input.mediaUrl) {
      let mime = typeof input.mediaMime === 'string' ? input.mediaMime.toLowerCase() : '';
      if (!mime) mime = String(input.mediaUrl).match(/^data:([^;,]+)/i)?.[1]?.toLowerCase() ?? '';
      if (mime.startsWith('image/')) return 'IMAGE';
      if (mime.startsWith('video/')) return 'VIDEO';
      if (mime.startsWith('audio/')) return 'AUDIO';
      return 'FILE';
    }
    return 'TEXT';
  }

  async sendMessage(userId: string, conversationId: string, body: any) {
    await this.touchUser(userId);
    const member = await this.requireMember(userId, conversationId);
    const conv = member.conversation;
    if (conv.requestStatus === 'DECLINED') throw new ForbiddenException('This conversation is closed');
    const otherMember = this.otherMemberOf(conv, userId);
    if (!otherMember) throw new NotFoundException('Conversation not found');
    if (await this.isBlockedBetween(userId, otherMember.userId)) {
      throw new ForbiddenException('You cannot message this user');
    }
    if (conv.requestStatus === 'PENDING' && conv.requestedById !== userId) {
      throw new ForbiddenException('Accept the message request before replying');
    }

    const input = body ?? {};
    const type = this.resolveMessageType(input);
    const data: Record<string, any> = {
      conversationId,
      senderId: userId,
      type,
      text: '',
      detectedLanguage: null,
    };

    if (type === 'TEXT') {
      if (typeof input.text !== 'string' || !input.text.trim()) {
        throw new BadRequestException('Message cannot be empty');
      }
      const text = input.text.trim();
      if (text.length > CHAT_LIMITS.maxTextLength) {
        throw new BadRequestException(`Message cannot be longer than ${CHAT_LIMITS.maxTextLength} characters`);
      }
      data.text = text;
      data.detectedLanguage = detectLanguage(text).language;
    } else if (type === 'STICKER') {
      const sticker = findSticker(typeof input.stickerId === 'string' ? input.stickerId : null);
      if (!sticker) throw new BadRequestException('Choose a valid sticker');
      data.stickerId = sticker.id;
    } else {
      const media = validateChatMedia(type as any, input.mediaUrl, input.mediaName);
      data.mediaUrl = media.url;
      data.mediaMime = media.mime;
      data.mediaSize = media.size;
      data.mediaName = media.name;
      if (type === 'AUDIO' && input.durationMs !== undefined && input.durationMs !== null) {
        const duration = Number(input.durationMs);
        if (!Number.isFinite(duration) || duration < 0 || duration > CHAT_LIMITS.maxAudioMs) {
          throw new BadRequestException('Voice message is too long');
        }
        data.durationMs = Math.round(duration);
      }
      const caption = typeof input.text === 'string' ? input.text.trim() : '';
      if (caption) {
        if (caption.length > CHAT_LIMITS.maxTextLength) {
          throw new BadRequestException('Caption is too long');
        }
        data.text = caption;
      }
    }

    if (input.replyToId !== undefined && input.replyToId !== null && input.replyToId !== '') {
      if (typeof input.replyToId !== 'string') {
        throw new BadRequestException('Invalid reply target');
      }
      const target = await this.prisma.message.findFirst({
        where: { id: input.replyToId, conversationId, hiddenFor: { none: { userId } } },
        select: { id: true },
      });
      if (!target) throw new BadRequestException('The message you replied to is no longer available');
      data.replyToId = target.id;
    }

    // Paid private chat: when a Man messages a Woman, the message creation and
    // the coin charge + diamond credit are one database transaction. If the
    // sender cannot pay, the 402 rolls the message back (never a free message).
    const billingCtx = this.economy
      ? await this.economy.chatBillingContext(userId, otherMember.userId)
      : null;
    let billing: any = null;
    let created: any;
    if (billingCtx) {
      created = await this.prisma.$transaction(async (tx: any) => {
        const row = await tx.message.create({ data: data as any });
        billing = await this.economy!.chargeChatMessageInTx(tx, {
          messageId: row.id,
          senderId: userId,
          recipientId: otherMember.userId,
          senderGender: billingCtx.senderGender,
          recipientGender: billingCtx.recipientGender,
        });
        const ts = new Date(row.createdAt);
        await tx.conversation.update({
          where: { id: conversationId },
          data: { lastMessageAt: ts },
        });
        await tx.conversationMember.update({
          where: { conversationId_userId: { conversationId, userId } },
          data: { lastReadAt: ts, deletedAt: null },
        });
        return row;
      });
    } else {
      created = await this.prisma.message.create({ data: data as any });
      const ts = new Date(created.createdAt);
      await this.prisma.conversation.update({
        where: { id: conversationId },
        data: { lastMessageAt: ts },
      });
      // Sending marks the conversation read and restores it for the sender.
      await this.prisma.conversationMember.update({
        where: { conversationId_userId: { conversationId, userId } },
        data: { lastReadAt: ts, deletedAt: null },
      });
    }
    const now = new Date(created.createdAt);
    if (billing) {
      this.economy?.notifyCoinBalance(userId, billing.coinBalance);
      if (billing.recipientDiamondBalance !== null) {
        this.economy?.notifyDiamondBalance(otherMember.userId, billing.recipientDiamondBalance);
      }
    }
    const raw = await this.prisma.message.findUnique({ where: { id: created.id }, include: MESSAGE_INCLUDE });

    let senderMessage: any = null;
    let senderSummary: any = null;
    for (const ctx of this.memberRows(conv)) {
      const serialized = await this.serializeMessage(raw, ctx.member.userId, ctx.settings, ctx.partnerLanguage);
      const memberForSummary =
        ctx.member.userId === userId
          ? { ...ctx.member, lastReadAt: now, deletedAt: null }
          : ctx.member;
      const built = await this.summarizeMembership(memberForSummary, ctx.settings, ctx.member.userId, {
        force: true,
      });
      if (ctx.member.userId === userId) {
        senderMessage = serialized;
        senderSummary = built.summary;
      }
      this.realtime.emitToUser(ctx.member.userId, 'chat:message', {
        conversationId,
        message: serialized,
        conversation: built.summary,
      });
    }
    return {
      message: senderMessage,
      conversation: senderSummary,
      ...(billing
        ? {
            billing: {
              coinsCharged: billing.chargedCoins,
              diamondsCredited: billing.diamondsCredited,
              coinBalance: billing.coinBalance,
            },
          }
        : {}),
    };
  }

  async updateConversationSettings(userId: string, conversationId: string, body: any) {
    const input = body ?? {};
    if (input.muted !== undefined && typeof input.muted !== 'boolean') {
      throw new BadRequestException('muted must be true or false');
    }
    if (input.muted !== undefined) {
      await this.requireMember(userId, conversationId);
      await this.prisma.conversationMember.update({
        where: { conversationId_userId: { conversationId, userId } },
        data: { muted: input.muted },
      });
    } else {
      await this.requireMember(userId, conversationId);
    }
    return this.conversationInfo(userId, conversationId);
  }

  async deleteConversation(userId: string, conversationId: string) {
    const member = await this.requireMember(userId, conversationId);
    const conv = member.conversation;
    const now = new Date();
    await this.prisma.conversationMember.update({
      where: { conversationId_userId: { conversationId, userId } },
      data: { deletedAt: now, lastReadAt: now },
    });
    if (conv.requestStatus === 'PENDING') {
      // Removing a pending request counts as closing it for both sides.
      await this.prisma.conversation.update({
        where: { id: conversationId },
        data: { requestStatus: 'DECLINED' },
      });
      this.realtime.emitToUsers(
        (conv.members as any[]).map((item) => item.userId),
        'chat:conversation',
        { conversationId, requestStatus: 'DECLINED', removed: true },
      );
    } else {
      this.realtime.emitToUser(userId, 'chat:conversation', { conversationId, removed: true });
    }
    return { deleted: true, conversationId };
  }

  // ---------------------------------------------------------------------------
  // Requests (Page 21)
  // ---------------------------------------------------------------------------

  async acceptRequest(userId: string, conversationId: string) {
    const member = await this.requireMember(userId, conversationId);
    const conv = member.conversation;
    if (conv.requestStatus !== 'PENDING') {
      throw new BadRequestException('This request is no longer pending');
    }
    if (conv.requestedById === userId) {
      throw new BadRequestException('You cannot accept your own chat request');
    }
    const otherMember = this.otherMemberOf(conv, userId);
    if (!otherMember) throw new NotFoundException('Conversation not found');
    if (await this.isBlockedBetween(userId, otherMember.userId)) {
      throw new ForbiddenException('This conversation is no longer available');
    }
    await this.prisma.conversation.update({
      where: { id: conversationId },
      data: { requestStatus: 'ACCEPTED' },
    });
    await this.prisma.conversationMember.updateMany({
      where: { conversationId },
      data: { deletedAt: null },
    });
    const info = await this.conversationInfo(userId, conversationId);
    const requesterMember = {
      ...otherMember,
      conversation: { ...conv, requestStatus: 'ACCEPTED' },
      deletedAt: null,
    };
    const built = await this.summarizeMembership(
      requesterMember,
      this.settingsFromUser(otherMember.user),
      otherMember.userId,
      { force: true },
    );
    this.realtime.emitToUser(otherMember.userId, 'chat:conversation', {
      conversationId,
      requestStatus: 'ACCEPTED',
      conversation: built.summary,
    });
    this.realtime.emitToUser(userId, 'chat:conversation', {
      conversationId,
      requestStatus: 'ACCEPTED',
      conversation: info.conversation,
    });
    return info;
  }

  async declineRequest(userId: string, conversationId: string) {
    const member = await this.requireMember(userId, conversationId);
    const conv = member.conversation;
    if (conv.requestStatus !== 'PENDING') {
      throw new BadRequestException('This request is no longer pending');
    }
    if (conv.requestedById === userId) {
      throw new BadRequestException('You cannot decline your own chat request');
    }
    const otherMember = this.otherMemberOf(conv, userId);
    await this.prisma.conversation.update({
      where: { id: conversationId },
      data: { requestStatus: 'DECLINED' },
    });
    const notify = [userId, otherMember?.userId].filter(Boolean) as string[];
    this.realtime.emitToUsers(notify, 'chat:conversation', {
      conversationId,
      requestStatus: 'DECLINED',
      removed: true,
    });
    return { declined: true, conversationId };
  }

  // ---------------------------------------------------------------------------
  // Messages: reactions, delete, replies are covered by sendMessage
  // ---------------------------------------------------------------------------

  private async assertMessageAccessible(
    userId: string,
    message: any,
    opts: { requireVisible: boolean; allowDeleted: boolean },
  ) {
    const conv = message.conversation;
    const memberRow = (conv.members as any[]).find((item) => item.userId === userId);
    if (!memberRow) throw new NotFoundException('Message not found');
    if (conv.requestStatus === 'DECLINED') {
      throw new ForbiddenException('This conversation is no longer available');
    }
    const other = this.otherMemberOf(conv, userId);
    if (other && (await this.isBlockedBetween(userId, other.userId))) {
      throw new ForbiddenException('This conversation is no longer available');
    }
    if (opts.requireVisible) {
      if (memberRow.deletedAt && new Date(message.createdAt).getTime() <= new Date(memberRow.deletedAt).getTime()) {
        throw new NotFoundException('Message not found');
      }
      const hidden = await this.prisma.messageDeletion.findUnique({
        where: { messageId_userId: { messageId: message.id, userId } },
        select: { messageId: true },
      });
      if (hidden) throw new NotFoundException('Message not found');
    }
    if (!opts.allowDeleted && message.deletedAt) {
      throw new BadRequestException('This message was deleted');
    }
    return { conv, memberRow, other };
  }

  private async loadMessageWithConversation(messageId: string) {
    const message = await this.prisma.message.findUnique({
      where: { id: messageId },
      include: { conversation: { include: CONVERSATION_INCLUDE } },
    });
    if (!message) throw new NotFoundException('Message not found');
    return message as any;
  }

  private async broadcastMessageUpdate(conv: any, raw: any) {
    const serializedByUser: Record<string, any> = {};
    for (const ctx of this.memberRows(conv)) {
      const serialized = await this.serializeMessage(raw, ctx.member.userId, ctx.settings, ctx.partnerLanguage);
      serializedByUser[ctx.member.userId] = serialized;
      this.realtime.emitToUser(ctx.member.userId, 'chat:message:updated', {
        conversationId: conv.id,
        message: serialized,
      });
    }
    return serializedByUser;
  }

  async toggleReaction(userId: string, messageId: string, emojiInput: unknown) {
    const emoji = typeof emojiInput === 'string' ? emojiInput.trim() : '';
    if (!REACTION_EMOJIS.includes(emoji)) {
      throw new BadRequestException('Choose a supported reaction');
    }
    const message = await this.loadMessageWithConversation(messageId);
    await this.assertMessageAccessible(userId, message, { requireVisible: true, allowDeleted: false });
    const existing = await this.prisma.messageReaction.findUnique({
      where: { messageId_userId: { messageId, userId } },
    });
    if (existing?.emoji === emoji) {
      await this.prisma.messageReaction.delete({
        where: { messageId_userId: { messageId, userId } },
      });
    } else {
      await this.prisma.messageReaction.upsert({
        where: { messageId_userId: { messageId, userId } },
        create: { messageId, userId, emoji },
        update: { emoji },
      });
    }
    const raw = await this.prisma.message.findUnique({ where: { id: messageId }, include: MESSAGE_INCLUDE });
    const emitted = await this.broadcastMessageUpdate(message.conversation, raw);
    return { message: emitted[userId] ?? null };
  }

  async deleteMessage(userId: string, messageId: string, scopeInput?: string) {
    const scope = scopeInput === 'me' ? 'me' : 'everyone';
    const message = await this.loadMessageWithConversation(messageId);
    await this.assertMessageAccessible(userId, message, {
      requireVisible: scope === 'me',
      allowDeleted: scope === 'me',
    });
    if (scope === 'everyone' && message.senderId !== userId) {
      throw new ForbiddenException('You can only delete your own messages for everyone');
    }
    if (scope === 'me') {
      await this.prisma.messageDeletion.upsert({
        where: { messageId_userId: { messageId, userId } },
        create: { messageId, userId },
        update: {},
      });
      return { deleted: true, scope: 'me', messageId };
    }
    await this.prisma.$transaction([
      this.prisma.messageReaction.deleteMany({ where: { messageId } }),
      this.prisma.messageTranslation.deleteMany({ where: { messageId } }),
      this.prisma.message.update({
        where: { id: messageId },
        data: {
          deletedAt: new Date(),
          text: '',
          detectedLanguage: null,
          mediaUrl: null,
          mediaMime: null,
          mediaName: null,
          mediaSize: null,
          durationMs: null,
          stickerId: null,
        },
      }),
    ]);
    const raw = await this.prisma.message.findUnique({ where: { id: messageId }, include: MESSAGE_INCLUDE });
    await this.broadcastMessageUpdate(message.conversation, raw);
    return { deleted: true, scope: 'everyone', messageId };
  }

  // ---------------------------------------------------------------------------
  // Conversation info: search, media, typing (Page 22)
  // ---------------------------------------------------------------------------

  private async requireActiveMembership(userId: string, conversationId: string) {
    const member = await this.requireMember(userId, conversationId);
    const conv = member.conversation;
    if (conv.requestStatus === 'DECLINED') {
      throw new ForbiddenException('This conversation is no longer available');
    }
    const otherMember = this.otherMemberOf(conv, userId);
    if (otherMember && (await this.isBlockedBetween(userId, otherMember.userId))) {
      throw new ForbiddenException('This conversation is no longer available');
    }
    return { member, conv, otherMember };
  }

  async searchMessages(userId: string, conversationId: string, qInput?: string) {
    const { member, otherMember } = await this.requireActiveMembership(userId, conversationId);
    const query = (qInput ?? '').trim().slice(0, CHAT_LIMITS.maxSearchLength);
    if (!query) return { query: '', results: [] };
    const mySettings = await this.settingsFor(userId);
    const partnerLanguage = otherMember ? this.settingsFromUser(otherMember.user).preferredLanguage : null;
    const cutoff: Date | null = member.deletedAt ?? null;
    const rows = await this.prisma.message.findMany({
      where: {
        conversationId,
        deletedAt: null,
        ...(cutoff ? { createdAt: { gt: cutoff } } : {}),
        hiddenFor: { none: { userId } },
        OR: [
          { text: { contains: query, mode: 'insensitive' } },
          { mediaName: { contains: query, mode: 'insensitive' } },
          { translations: { some: { translatedText: { contains: query, mode: 'insensitive' } } } },
        ],
      },
      orderBy: { createdAt: 'desc' },
      take: CHAT_LIMITS.maxSearchResults,
      include: MESSAGE_INCLUDE,
    });
    const results = (rows as any[]).map((raw) => {
      const sticker = findSticker(raw.stickerId);
      const plan = this.translationTarget(raw, userId, mySettings, partnerLanguage);
      const cached = plan ? (raw.translations ?? []).find((item: any) => item.language === plan.target) : null;
      let text = raw.text ?? '';
      if (!text && sticker) text = `${sticker.emoji} ${sticker.label}`;
      if (!text) text = raw.mediaName ? `📎 ${raw.mediaName}` : MESSAGE_TYPE_LABELS[raw.type] ?? 'Message';
      return {
        id: raw.id,
        senderId: raw.senderId,
        mine: raw.senderId === userId,
        type: raw.type,
        text,
        createdAt: raw.createdAt,
        translatedText: cached?.translatedText ?? null,
        translationLanguage: cached?.language ?? null,
      };
    });
    return { query, results };
  }

  async conversationMedia(userId: string, conversationId: string) {
    const { member } = await this.requireActiveMembership(userId, conversationId);
    const cutoff: Date | null = member.deletedAt ?? null;
    const rows = await this.prisma.message.findMany({
      where: {
        conversationId,
        type: { in: ['IMAGE', 'VIDEO', 'AUDIO', 'FILE'] },
        deletedAt: null,
        ...(cutoff ? { createdAt: { gt: cutoff } } : {}),
        hiddenFor: { none: { userId } },
      },
      orderBy: { createdAt: 'desc' },
      take: CHAT_LIMITS.maxMessages,
    });
    const items = (rows as any[]).map((row) => ({
      id: row.id,
      type: row.type,
      mediaUrl: row.mediaUrl,
      mediaMime: row.mediaMime,
      mediaName: row.mediaName,
      mediaSize: row.mediaSize,
      durationMs: row.durationMs,
      createdAt: row.createdAt,
      senderId: row.senderId,
      mine: row.senderId === userId,
    }));
    const counts = { image: 0, video: 0, audio: 0, file: 0, total: items.length };
    for (const item of items) {
      if (item.type === 'IMAGE') counts.image += 1;
      else if (item.type === 'VIDEO') counts.video += 1;
      else if (item.type === 'AUDIO') counts.audio += 1;
      else if (item.type === 'FILE') counts.file += 1;
    }
    return { items, counts };
  }

  async typing(userId: string, conversationId: string, typing: unknown) {
    const member = await this.requireMember(userId, conversationId);
    if (member.conversation.requestStatus === 'DECLINED') return { ok: false };
    const others = (member.conversation.members as any[])
      .filter((item) => item.userId !== userId)
      .map((item) => item.userId);
    this.realtime.emitToUsers(others, 'chat:typing', {
      conversationId,
      userId,
      typing: typing !== false,
    });
    return { ok: true };
  }

  // ---------------------------------------------------------------------------
  // Block & report (Pages 21 & 22)
  // ---------------------------------------------------------------------------

  async blockUser(userId: string, targetId: string) {
    if (!targetId) throw new BadRequestException('User is required');
    if (userId === targetId) throw new BadRequestException('You cannot block yourself');
    const target = await this.prisma.user.findUnique({ where: { id: targetId }, select: { id: true } });
    if (!target) throw new NotFoundException('User not found');
    await this.prisma.block.upsert({
      where: { blockerId_blockedId: { blockerId: userId, blockedId: targetId } },
      create: { blockerId: userId, blockedId: targetId },
      update: {},
    });
    const memberships = (await this.prisma.conversationMember.findMany({
      where: { userId },
      select: {
        conversationId: true,
        conversation: {
          select: {
            id: true,
            requestStatus: true,
            members: { select: { userId: true } },
          },
        },
      },
    })) as any[];
    const conversationIds: string[] = [];
    const notified = new Set<string>([userId, targetId]);
    const now = new Date();
    for (const membership of memberships) {
      const conv = membership.conversation;
      if (!conv.members.some((item: any) => item.userId === targetId)) continue;
      conversationIds.push(conv.id);
      for (const item of conv.members) notified.add(item.userId);
      if (conv.requestStatus === 'PENDING') {
        await this.prisma.conversation.update({
          where: { id: conv.id },
          data: { requestStatus: 'DECLINED' },
        });
      }
      await this.prisma.conversationMember.update({
        where: { conversationId_userId: { conversationId: conv.id, userId } },
        data: { deletedAt: now, lastReadAt: now },
      });
    }
    this.realtime.emitToUsers([...notified], 'chat:conversation:removed', {
      conversationIds,
      userId: targetId,
      blockedBy: userId,
    });
    return { blocked: true, userId: targetId, conversationIds };
  }

  async unblockUser(userId: string, targetId: string) {
    const result = await this.prisma.block.deleteMany({
      where: { blockerId: userId, blockedId: targetId },
    });
    return { blocked: false, removed: result.count > 0 };
  }

  async reportUser(
    userId: string,
    targetId: string,
    body: {
      reason?: unknown;
      details?: unknown;
      conversationId?: unknown;
      messageId?: unknown;
      block?: unknown;
    },
  ) {
    const input = body ?? {};
    if (!targetId) throw new BadRequestException('User is required');
    if (userId === targetId) throw new BadRequestException('You cannot report yourself');
    const target = await this.prisma.user.findUnique({ where: { id: targetId }, select: { id: true } });
    if (!target) throw new NotFoundException('User not found');

    const reason = typeof input.reason === 'string' ? input.reason.trim() : '';
    if (!reason) throw new BadRequestException('Choose a reason for the report');
    if (reason.length > 120) throw new BadRequestException('Reason is too long');
    const details = typeof input.details === 'string' ? input.details.trim() : '';
    if (details.length > CHAT_LIMITS.maxReportDetails) {
      throw new BadRequestException(
        `Details cannot be longer than ${CHAT_LIMITS.maxReportDetails} characters`,
      );
    }

    let conversationId: string | null = null;
    if (typeof input.conversationId === 'string' && input.conversationId) {
      const member = await this.prisma.conversationMember
        .findUnique({
          where: { conversationId_userId: { conversationId: input.conversationId, userId } },
          select: { conversationId: true },
        })
        .catch(() => null);
      if (!member) throw new NotFoundException('Conversation not found');
      const other = await this.prisma.conversationMember.findFirst({
        where: { conversationId: input.conversationId, userId: targetId },
        select: { userId: true },
      });
      if (!other) throw new BadRequestException('That user is not part of this conversation');
      conversationId = input.conversationId;
    }
    let messageId: string | null = null;
    if (typeof input.messageId === 'string' && input.messageId) {
      const message = await this.prisma.message.findUnique({
        where: { id: input.messageId },
        select: { id: true, conversationId: true },
      });
      if (!message) throw new NotFoundException('Message not found');
      if (conversationId && message.conversationId !== conversationId) {
        throw new BadRequestException('Message is not part of this conversation');
      }
      messageId = message.id;
      conversationId = conversationId ?? message.conversationId;
    }

    const report = await this.prisma.report.create({
      data: {
        reporterId: userId,
        reportedUserId: targetId,
        conversationId,
        messageId,
        reason,
        details: details || null,
      },
    });
    let blocked = false;
    if (input.block === true) {
      await this.blockUser(userId, targetId);
      blocked = true;
    }
    return {
      reported: true,
      id: report.id,
      reason: report.reason,
      blocked,
      createdAt: report.createdAt,
    };
  }

  private async conversationTarget(userId: string, conversationId: string, requested?: unknown): Promise<string> {
    const member = await this.requireMember(userId, conversationId);
    const other = this.otherMemberOf(member.conversation, userId);
    const targetId = typeof requested === 'string' && requested ? requested : other?.userId;
    if (!targetId) throw new BadRequestException('User is required');
    if (!(member.conversation.members as any[]).some((item) => item.userId === targetId)) {
      throw new BadRequestException('That user is not part of this conversation');
    }
    return targetId;
  }

  async blockInConversation(userId: string, conversationId: string, body?: { userId?: unknown }) {
    const targetId = await this.conversationTarget(userId, conversationId, body?.userId);
    return this.blockUser(userId, targetId);
  }

  async reportInConversation(
    userId: string,
    conversationId: string,
    body: {
      reason?: unknown;
      details?: unknown;
      messageId?: unknown;
      block?: unknown;
      userId?: unknown;
    },
  ) {
    const targetId = await this.conversationTarget(userId, conversationId, body?.userId);
    return this.reportUser(userId, targetId, { ...(body ?? {}), conversationId });
  }

  // ---------------------------------------------------------------------------
  // On-demand translation (Page 23)
  // ---------------------------------------------------------------------------

  async translateMessage(userId: string, messageId: string, targetInput?: unknown) {
    const message = await this.loadMessageWithConversation(messageId);
    await this.assertMessageAccessible(userId, message, { requireVisible: true, allowDeleted: false });
    if (message.type !== 'TEXT' || !message.text?.trim()) {
      throw new BadRequestException('Only text messages can be translated');
    }
    const mySettings = await this.settingsFor(userId);
    let target: string | null = mySettings.preferredLanguage;
    if (targetInput !== undefined && targetInput !== null && targetInput !== '') {
      target = normalizeLanguage(targetInput);
      if (!target) throw new BadRequestException('Choose a supported language');
    }
    if (!target) throw new BadRequestException('Choose a supported language');
    const source = normalizeLanguage(message.detectedLanguage) ?? detectLanguage(message.text).language;
    if (!source) throw new BadRequestException('Could not detect the message language');
    if (source === target) {
      return {
        messageId,
        language: target,
        text: message.text,
        provider: 'none',
        detectedLanguage: source,
        unchanged: true,
      };
    }
    const result = await this.translations.translateMessageText(
      messageId,
      message.text,
      message.detectedLanguage ?? source,
      target,
    );
    if (!result) {
      throw new ServiceUnavailableException('Translation is unavailable right now. Please try again.');
    }
    return {
      messageId,
      language: result.language,
      text: result.text,
      provider: result.provider,
      detectedLanguage: source,
      unchanged: result.unchanged === true,
    };
  }
}
