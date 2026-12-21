import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { computeRank } from '../discovery/rank';

@Injectable()
export class SocialService {
  constructor(private readonly prisma: PrismaService) {}

  discover(
    search?: string,
    take = 50,
    skip = 0,
    sort?: string,
    online?: string,
    country?: string,
    ageMin?: number,
    ageMax?: number,
  ) {
    const where: any = {};
    if (search) {
      where.OR = [
        { username: { contains: search, mode: 'insensitive' } },
        { profile: { displayName: { contains: search, mode: 'insensitive' } } },
      ];
    }
    if (country) {
      where.country = country;
    }
    if (ageMin !== undefined || ageMax !== undefined) {
      where.profile = {
        ...(where.profile ?? {}),
        age: {
          ...(ageMin !== undefined ? { gte: ageMin } : {}),
          ...(ageMax !== undefined ? { lte: ageMax } : {}),
        },
      };
    }
    if (online === 'true') {
      where.status = 'ACTIVE';
    }

    return this.prisma.user.findMany({
      where: Object.keys(where).length ? where : undefined,
      select: {
        id: true,
        username: true,
        country: true,
        status: true,
        profile: true,
      },
      orderBy: sort === 'new'
        ? { createdAt: 'desc' }
        : sort === 'recommended'
          ? [{ status: 'asc' }, { createdAt: 'desc' }]
          : { createdAt: 'desc' },
      take,
      skip,
    });
  }

  feed() {
    return this.prisma.post.findMany({
      include: { author: { include: { profile: true } }, comments: true, likes: true },
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
  }

  async createPost(authorId: string, body: { text: string; mediaUrls?: string[] }) {
    if (!body.text?.trim() && !body.mediaUrls?.length) throw new BadRequestException('Post cannot be empty');
    return this.prisma.post.create({
      data: { authorId, text: body.text?.trim() ?? '', mediaUrls: body.mediaUrls ?? [] },
    });
  }

  async like(userId: string, postId: string) {
    await this.ensurePost(postId);
    return this.prisma.like.upsert({
      where: { postId_userId: { postId, userId } },
      create: { postId, userId },
      update: {},
    });
  }

  async comment(authorId: string, postId: string, text: string) {
    await this.ensurePost(postId);
    if (!text?.trim()) throw new BadRequestException('Comment cannot be empty');
    return this.prisma.comment.create({ data: { postId, authorId, text: text.trim() } });
  }

  async follow(followerId: string, followingId: string) {
    if (followerId === followingId) throw new BadRequestException('Cannot follow yourself');
    await this.ensureUser(followingId);
    return this.prisma.follow.upsert({
      where: { followerId_followingId: { followerId, followingId } },
      create: { followerId, followingId },
      update: {},
    });
  }

  async unfollow(followerId: string, followingId: string) {
    await this.prisma.follow.deleteMany({ where: { followerId, followingId } });
    return { unfollowed: true };
  }

  conversations(userId: string) {
    return this.prisma.conversation.findMany({
      where: { members: { some: { userId } } },
      include: { members: { include: { user: { include: { profile: true } } } }, messages: { orderBy: { createdAt: 'desc' }, take: 1 } },
    });
  }

  async startConversation(userId: string, otherUserId: string) {
    if (userId === otherUserId) throw new BadRequestException('Cannot start a conversation with yourself');
    await this.ensureUser(otherUserId);

    const existing = await this.prisma.conversation.findFirst({
      where: {
        AND: [
          { members: { some: { userId } } },
          { members: { some: { userId: otherUserId } } },
        ],
      },
      include: {
        members: { include: { user: { include: { profile: true } } } },
        messages: { orderBy: { createdAt: 'desc' }, take: 20 },
      },
    });
    if (existing) return existing;

    return this.prisma.conversation.create({
      data: {
        members: {
          create: [{ userId }, { userId: otherUserId }],
        },
      },
      include: {
        members: { include: { user: { include: { profile: true } } } },
        messages: true,
      },
    });
  }

  async messages(userId: string, conversationId: string) {
    const member = await this.prisma.conversationMember.findUnique({
      where: { conversationId_userId: { conversationId, userId } },
    });
    if (!member) throw new NotFoundException('Conversation not found');
    return this.prisma.message.findMany({
      where: { conversationId, deletedAt: null },
      include: { sender: { include: { profile: true } } },
      orderBy: { createdAt: 'asc' },
    });
  }

  async updateProfile(
    userId: string,
    body: {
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
    if (body.age !== undefined && (!Number.isInteger(body.age) || body.age < 18 || body.age > 90)) {
      throw new BadRequestException('Age must be between 18 and 90');
    }
    const existing = await this.prisma.profile.findUnique({ where: { userId } });
    const interests = body.interests
      ? Array.from(
          new Set(
            body.interests
              .map((interest) => interest.trim())
              .filter((interest) => interest.length > 0),
          ),
        )
      : existing?.interests;
    const rank = computeRank({
      isVerified: existing?.isVerified,
      avatarUrl: body.avatarUrl ?? existing?.avatarUrl,
      biography: body.biography ?? existing?.biography,
      interests,
      age: body.age ?? existing?.age,
      location: body.location ?? existing?.location,
      relationshipIntent: body.relationshipIntent ?? existing?.relationshipIntent,
    });
    const profile = await this.prisma.profile.update({
      where: { userId },
      data: {
        displayName: body.displayName,
        biography: body.biography,
        avatarUrl: body.avatarUrl,
        interests: body.interests ? interests : undefined,
        age: body.age,
        relationshipStatus: body.relationshipStatus,
        relationshipIntent: body.relationshipIntent,
        preferredLanguage: body.preferredLanguage,
        location: body.location,
        isPrivate: body.isPrivate,
        rank,
      },
    });
    if (body.country) {
      await this.prisma.user.update({
        where: { id: userId },
        data: { country: body.country },
      });
    }
    return profile;
  }

  async sendMessage(senderId: string, conversationId: string, text: string) {
    if (!text?.trim()) throw new BadRequestException('Message cannot be empty');
    const member = await this.prisma.conversationMember.findUnique({
      where: { conversationId_userId: { conversationId, userId: senderId } },
    });
    if (!member) throw new NotFoundException('Conversation not found');
    return this.prisma.message.create({ data: { conversationId, senderId, text: text.trim() } });
  }

  private async ensurePost(postId: string) {
    if (!await this.prisma.post.findUnique({ where: { id: postId } })) throw new NotFoundException('Post not found');
  }

  private async ensureUser(userId: string) {
    if (!await this.prisma.user.findUnique({ where: { id: userId } })) throw new NotFoundException('User not found');
  }
}
