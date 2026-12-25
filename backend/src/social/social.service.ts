import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { ONLINE_WINDOW_MS } from '../discovery/discovery.service';
import { rankTier } from '../discovery/rank';
import { isOnlineAt } from '../profile/profile.utils';
import {
  FEED_SCOPE_OPTIONS,
  POST_AUDIENCES,
  POST_AUDIENCE_DESCRIPTIONS,
  POST_AUDIENCE_LABELS,
  POST_REPORT_REASONS,
  SOCIAL_LIMITS,
} from './social.constants';
import {
  PostMediaInput,
  audienceLabel,
  buildShareText,
  canViewPostAudience,
  mediaTypeFromUrl,
  normalizeAudience,
  normalizeFeedScope,
  normalizeHashtags,
  normalizePostMedia,
  normalizePostText,
  normalizeSearchQuery,
  parseHashtagFilter,
  parsePageNumber,
  postEngagementScore,
  scoreRecommended,
  scoreTrending,
  sharedInterestCount,
  validateCommentText,
  validateReportDetails,
  validateReportReason,
} from './social.utils';

const POST_AUTHOR_SELECT = {
  id: true,
  username: true,
  fullName: true,
  lastActiveAt: true,
  profile: {
    select: {
      displayName: true,
      avatarUrl: true,
      isVerified: true,
      rank: true,
      interests: true,
    },
  },
} as const;

const POST_INCLUDE = {
  author: { select: POST_AUTHOR_SELECT },
  media: { orderBy: { sortOrder: 'asc' } },
  _count: { select: { likes: true, comments: true, saves: true } },
} as const;

const COMMENT_INCLUDE = {
  author: { select: POST_AUTHOR_SELECT },
  likes: { select: { userId: true } },
} as const;

const SOCIAL_USER_SELECT = {
  id: true,
  username: true,
  fullName: true,
  country: true,
  status: true,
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

type PostWithRelations = Prisma.PostGetPayload<{ include: typeof POST_INCLUDE }>;
type SocialUserRow = Prisma.UserGetPayload<{ select: typeof SOCIAL_USER_SELECT }>;

interface ViewerGraph {
  followingIds: Set<string>;
  blockedIds: Set<string>;
  viewerInterests: string[];
}

interface ShapePostContext {
  viewerId: string;
  followingIds: Set<string>;
  likedPostIds: Set<string>;
  savedPostIds: Set<string>;
  now: Date;
}

@Injectable()
export class SocialService {
  constructor(private readonly prisma: PrismaService) {}

  // ---------------------------------------------------------------------------
  // Legacy helpers (kept working for older clients)
  // ---------------------------------------------------------------------------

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
      orderBy:
        sort === 'new'
          ? { createdAt: 'desc' }
          : sort === 'recommended'
            ? [{ status: 'asc' }, { createdAt: 'desc' }]
            : { createdAt: 'desc' },
      take,
      skip,
    });
  }

  /** Legacy raw feed: unchanged shape for old clients. */
  feed() {
    return this.prisma.post.findMany({
      include: { author: { include: { profile: true } }, comments: true, likes: true },
      orderBy: { createdAt: 'desc' },
      take: 100,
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

  private async ensurePost(postId: string) {
    if (!(await this.prisma.post.findUnique({ where: { id: postId } }))) {
      throw new NotFoundException('Post not found');
    }
  }

  private async ensureUser(userId: string) {
    if (!(await this.prisma.user.findUnique({ where: { id: userId } }))) {
      throw new NotFoundException('User not found');
    }
  }

  // ---------------------------------------------------------------------------
  // Module 8: options, feed, posts
  // ---------------------------------------------------------------------------

  options() {
    return {
      audiences: POST_AUDIENCES.map((value) => ({
        value,
        label: POST_AUDIENCE_LABELS[value],
        description: POST_AUDIENCE_DESCRIPTIONS[value],
      })),
      feedScopes: FEED_SCOPE_OPTIONS,
      reportReasons: POST_REPORT_REASONS,
      limits: {
        maxTextLength: SOCIAL_LIMITS.maxTextLength,
        maxCaptionLength: SOCIAL_LIMITS.maxCaptionLength,
        maxMedia: SOCIAL_LIMITS.maxMedia,
        photoMaxMb: SOCIAL_LIMITS.photoMaxMb,
        videoMaxMb: SOCIAL_LIMITS.videoMaxMb,
        maxTotalMediaMb: SOCIAL_LIMITS.maxTotalMediaMb,
        maxHashtags: SOCIAL_LIMITS.maxHashtags,
        maxHashtagLength: SOCIAL_LIMITS.maxHashtagLength,
        maxCommentLength: SOCIAL_LIMITS.maxCommentLength,
        maxReportDetailsLength: SOCIAL_LIMITS.maxReportDetailsLength,
        feedPageSize: SOCIAL_LIMITS.feedPageSize,
        commentPageSize: SOCIAL_LIMITS.commentPageSize,
        peoplePageSize: SOCIAL_LIMITS.peoplePageSize,
      },
    };
  }

  private async loadViewerGraph(viewerId: string): Promise<ViewerGraph> {
    const [followingRows, blockedRows, viewerProfile] = await Promise.all([
      this.prisma.follow.findMany({
        where: { followerId: viewerId },
        select: { followingId: true },
      }),
      this.prisma.block.findMany({
        where: { OR: [{ blockerId: viewerId }, { blockedId: viewerId }] },
        select: { blockerId: true, blockedId: true },
      }),
      this.prisma.profile.findUnique({
        where: { userId: viewerId },
        select: { interests: true },
      }),
    ]);
    const followingIds = new Set(followingRows.map((row) => row.followingId));
    const blockedIds = new Set<string>();
    for (const row of blockedRows) {
      blockedIds.add(row.blockerId === viewerId ? row.blockedId : row.blockerId);
    }
    return {
      followingIds,
      blockedIds,
      viewerInterests: Array.isArray(viewerProfile?.interests) ? viewerProfile!.interests : [],
    };
  }

  /** Posts the viewer may see: own posts, public posts, followers-only posts of followed users, never blocked authors. */
  private visiblePostWhere(
    viewerId: string,
    graph: ViewerGraph,
    tag: string | null,
  ): Prisma.PostWhereInput {
    const following = Array.from(graph.followingIds);
    const blocked = Array.from(graph.blockedIds);
    const visibility: Prisma.PostWhereInput[] = [{ authorId: viewerId }, { audience: 'PUBLIC' }];
    if (following.length) {
      visibility.push({ audience: 'FOLLOWERS', authorId: { in: following } });
    }
    const and: Prisma.PostWhereInput[] = [{ OR: visibility }];
    if (blocked.length) and.push({ authorId: { notIn: blocked } });
    if (tag) and.push({ hashtags: { has: tag } });
    return { AND: and };
  }

  private shapeAuthor(author: any, now: Date) {
    const profile = author?.profile ?? {};
    const username = author?.username ?? 'unknown';
    const rank = typeof profile.rank === 'number' ? profile.rank : 0;
    return {
      id: author?.id ?? '',
      username,
      displayName: profile.displayName ?? author?.fullName ?? username,
      avatarUrl: profile.avatarUrl ?? null,
      isVerified: profile.isVerified === true,
      rank,
      rankTier: rankTier(rank),
      isOnline: isOnlineAt(author?.lastActiveAt ?? null, ONLINE_WINDOW_MS, now),
    };
  }

  private shapePost(post: any, ctx: ShapePostContext) {
    const now = ctx.now;
    const author = post.author ?? {};
    const profile = author.profile ?? {};
    const media = Array.isArray(post.media) && post.media.length
      ? post.media.map((item: any) => ({
          id: item.id,
          type: item.type === 'VIDEO' ? 'VIDEO' : 'PHOTO',
          url: item.url,
          caption: item.caption ?? null,
        }))
      : (Array.isArray(post.mediaUrls) ? post.mediaUrls : []).map((url: string, index: number) => ({
          id: `legacy-${post.id}-${index}`,
          type: mediaTypeFromUrl(url),
          url,
          caption: null,
        }));
    const counts = post._count ?? {};
    const likeCount = typeof counts.likes === 'number' ? counts.likes : post.likes?.length ?? 0;
    const commentCount =
      typeof counts.comments === 'number' ? counts.comments : post.comments?.length ?? 0;
    const saveCount = typeof counts.saves === 'number' ? counts.saves : 0;
    const rank = typeof profile.rank === 'number' ? profile.rank : 0;
    const audience = typeof post.audience === 'string' ? post.audience : 'PUBLIC';
    return {
      id: post.id,
      authorId: post.authorId,
      text: post.text ?? '',
      audience,
      audienceLabel: audienceLabel(audience),
      hashtags: Array.isArray(post.hashtags) ? post.hashtags : [],
      media,
      mediaUrls: media.map((item: any) => item.url),
      createdAt: post.createdAt,
      updatedAt: post.updatedAt ?? post.createdAt,
      author: {
        id: author.id ?? post.authorId,
        username: author.username ?? 'unknown',
        displayName: profile.displayName ?? author.fullName ?? author.username ?? 'Pulse member',
        avatarUrl: profile.avatarUrl ?? null,
        isVerified: profile.isVerified === true,
        rank,
        rankTier: rankTier(rank),
        isOnline: isOnlineAt(author.lastActiveAt ?? null, ONLINE_WINDOW_MS, now),
      },
      likeCount,
      commentCount,
      shareCount: typeof post.shareCount === 'number' ? post.shareCount : 0,
      saveCount,
      likedByViewer: ctx.likedPostIds.has(post.id),
      savedByViewer: ctx.savedPostIds.has(post.id),
      isOwnPost: post.authorId === ctx.viewerId,
      isFollowingAuthor:
        post.authorId !== ctx.viewerId && ctx.followingIds.has(post.authorId),
    };
  }

  private async shapePostsForViewer(
    posts: PostWithRelations[],
    viewerId: string,
    graph: ViewerGraph,
    now: Date,
  ) {
    if (!posts.length) return [];
    const ids = posts.map((post) => post.id);
    const [likes, saves] = await Promise.all([
      this.prisma.like.findMany({
        where: { userId: viewerId, postId: { in: ids } },
        select: { postId: true },
      }),
      this.prisma.postSave.findMany({
        where: { userId: viewerId, postId: { in: ids } },
        select: { postId: true },
      }),
    ]);
    const likedPostIds = new Set(likes.map((row) => row.postId));
    const savedPostIds = new Set(saves.map((row) => row.postId));
    return posts.map((post) =>
      this.shapePost(post, { viewerId, followingIds: graph.followingIds, likedPostIds, savedPostIds, now }),
    );
  }

  async getFeed(
    viewerId: string,
    query: { scope?: unknown; tag?: unknown; take?: unknown; skip?: unknown },
  ) {
    const scope = normalizeFeedScope(query.scope);
    const tag = parseHashtagFilter(query.tag);
    const take = parsePageNumber(
      query.take,
      SOCIAL_LIMITS.feedPageSize,
      1,
      SOCIAL_LIMITS.maxFeedPageSize,
    );
    const skip = parsePageNumber(query.skip, 0, 0, 1_000_000);
    const graph = await this.loadViewerGraph(viewerId);
    const now = new Date();

    if (scope === 'recommended' || scope === 'trending') {
      const windowStart = new Date(
        now.getTime() - SOCIAL_LIMITS.trendingWindowDays * 24 * 60 * 60 * 1000,
      );
      const candidates = await this.prisma.post.findMany({
        where:
          scope === 'trending'
            ? {
                AND: [
                  this.visiblePostWhere(viewerId, graph, tag),
                  { createdAt: { gte: windowStart } },
                ],
              }
            : this.visiblePostWhere(viewerId, graph, tag),
        include: POST_INCLUDE,
        orderBy: { createdAt: 'desc' },
        take:
          scope === 'trending'
            ? SOCIAL_LIMITS.trendingCandidates
            : SOCIAL_LIMITS.recommendedCandidates,
      });
      const scored = candidates.map((post) => {
        const engagement = postEngagementScore({
          likeCount: post._count?.likes ?? 0,
          commentCount: post._count?.comments ?? 0,
          shareCount: post.shareCount ?? 0,
          saveCount: post._count?.saves ?? 0,
        });
        const score =
          scope === 'trending'
            ? scoreTrending(engagement, post.createdAt, now)
            : scoreRecommended(
                engagement,
                post.createdAt,
                now,
                sharedInterestCount(graph.viewerInterests, post.author?.profile?.interests),
              );
        return { post, engagement, score };
      });
      const ranked = (scope === 'trending'
        ? scored.filter((entry) => entry.engagement > 0)
        : scored
      ).sort(
        (left, right) =>
          right.score - left.score ||
          right.post.createdAt.getTime() - left.post.createdAt.getTime() ||
          left.post.id.localeCompare(right.post.id),
      );
      const total = ranked.length;
      const page = ranked.slice(skip, skip + take).map((entry) => entry.post);
      const items = await this.shapePostsForViewer(page, viewerId, graph, now);
      return {
        scope,
        tag: tag ?? null,
        take,
        skip,
        total,
        hasMore: skip + items.length < total,
        items,
      };
    }

    let where: Prisma.PostWhereInput;
    if (scope === 'following') {
      const authorIds = [viewerId, ...Array.from(graph.followingIds)].filter(
        (id, index, all) => all.indexOf(id) === index && !graph.blockedIds.has(id),
      );
      const and: Prisma.PostWhereInput[] = [
        { authorId: { in: authorIds } },
        { OR: [{ authorId: viewerId }, { audience: 'PUBLIC' }, { audience: 'FOLLOWERS' }] },
      ];
      if (tag) and.push({ hashtags: { has: tag } });
      where = { AND: and };
    } else {
      where = this.visiblePostWhere(viewerId, graph, tag);
    }

    const [total, rows] = await Promise.all([
      this.prisma.post.count({ where }),
      this.prisma.post.findMany({
        where,
        include: POST_INCLUDE,
        orderBy: { createdAt: 'desc' },
        skip,
        take,
      }),
    ]);
    const items = await this.shapePostsForViewer(rows, viewerId, graph, now);
    return {
      scope,
      tag: tag ?? null,
      take,
      skip,
      total,
      hasMore: skip + items.length < total,
      items,
    };
  }

  /** Loads a post only when the viewer is allowed to see it (404 otherwise). */
  private async loadVisiblePost(viewerId: string, postId: string) {
    const graph = await this.loadViewerGraph(viewerId);
    const post = await this.prisma.post.findUnique({
      where: { id: postId },
      include: POST_INCLUDE,
    });
    if (!post || graph.blockedIds.has(post.authorId)) {
      throw new NotFoundException('Post not found');
    }
    const isOwner = post.authorId === viewerId;
    if (!canViewPostAudience(post.audience, isOwner, graph.followingIds.has(post.authorId))) {
      throw new NotFoundException('Post not found');
    }
    return { post, graph };
  }

  async getPost(viewerId: string, postId: string) {
    const { post, graph } = await this.loadVisiblePost(viewerId, postId);
    const now = new Date();
    const [shaped] = await this.shapePostsForViewer([post], viewerId, graph, now);
    return shaped;
  }

  async createPost(authorId: string, body: any) {
    const input = body && typeof body === 'object' ? body : {};
    const text = normalizePostText(input.text);
    const media: PostMediaInput[] = normalizePostMedia(input.media, input.mediaUrls);
    if (!text && media.length === 0) {
      throw new BadRequestException('Write something or add a photo or video to post');
    }
    const hashtags = normalizeHashtags(input.hashtags, [
      text,
      ...media.map((item) => item.caption ?? ''),
    ]);
    const audience = normalizeAudience(input.audience);

    const created = await this.prisma.post.create({
      data: {
        authorId,
        text,
        audience,
        hashtags,
        media: {
          create: media.map((item, index) => ({
            type: item.type,
            url: item.url,
            caption: item.caption,
            sortOrder: index,
          })),
        },
      },
    });
    const post = await this.prisma.post.findUnique({
      where: { id: created.id },
      include: POST_INCLUDE,
    });
    if (!post) throw new NotFoundException('Post not found');
    const graph = await this.loadViewerGraph(authorId);
    return this.shapePost(post, {
      viewerId: authorId,
      followingIds: graph.followingIds,
      likedPostIds: new Set(),
      savedPostIds: new Set(),
      now: new Date(),
    });
  }

  async likePost(userId: string, postId: string) {
    await this.loadVisiblePost(userId, postId);
    await this.prisma.like.upsert({
      where: { postId_userId: { postId, userId } },
      create: { postId, userId },
      update: {},
    });
    const likeCount = await this.prisma.like.count({ where: { postId } });
    return { postId, liked: true, likeCount };
  }

  async unlikePost(userId: string, postId: string) {
    await this.loadVisiblePost(userId, postId);
    await this.prisma.like.deleteMany({ where: { postId, userId } });
    const likeCount = await this.prisma.like.count({ where: { postId } });
    return { postId, liked: false, likeCount };
  }

  async savePost(userId: string, postId: string) {
    await this.loadVisiblePost(userId, postId);
    await this.prisma.postSave.upsert({
      where: { postId_userId: { postId, userId } },
      create: { postId, userId },
      update: {},
    });
    const saveCount = await this.prisma.postSave.count({ where: { postId } });
    return { postId, saved: true, saveCount };
  }

  async unsavePost(userId: string, postId: string) {
    await this.loadVisiblePost(userId, postId);
    await this.prisma.postSave.deleteMany({ where: { postId, userId } });
    const saveCount = await this.prisma.postSave.count({ where: { postId } });
    return { postId, saved: false, saveCount };
  }

  async savedPosts(
    viewerId: string,
    query: { take?: unknown; skip?: unknown },
  ) {
    const take = parsePageNumber(
      query.take,
      SOCIAL_LIMITS.feedPageSize,
      1,
      SOCIAL_LIMITS.maxSavedPageSize,
    );
    const skip = parsePageNumber(query.skip, 0, 0, 1_000_000);
    const graph = await this.loadViewerGraph(viewerId);
    const where: Prisma.PostSaveWhereInput = {
      userId: viewerId,
      post: this.visiblePostWhere(viewerId, graph, null),
    };
    const [total, saves] = await Promise.all([
      this.prisma.postSave.count({ where }),
      this.prisma.postSave.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        skip,
        take,
        include: { post: { include: POST_INCLUDE } },
      }),
    ]);
    const items = await this.shapePostsForViewer(
      saves.map((save) => save.post),
      viewerId,
      graph,
      new Date(),
    );
    return { take, skip, total, hasMore: skip + items.length < total, items };
  }

  async sharePost(viewerId: string, postId: string) {
    const { post } = await this.loadVisiblePost(viewerId, postId);
    const updated = await this.prisma.post.update({
      where: { id: postId },
      data: { shareCount: { increment: 1 } },
      select: { shareCount: true },
    });
    const mediaCount = (post.media?.length ?? 0) || (post.mediaUrls?.length ?? 0);
    const shareText = buildShareText({
      displayName:
        post.author?.profile?.displayName ??
        post.author?.fullName ??
        post.author?.username ??
        'Pulse member',
      username: post.author?.username ?? 'unknown',
      text: post.text ?? '',
      hashtags: Array.isArray(post.hashtags) ? post.hashtags : [],
      mediaCount,
    });
    return { postId, shareCount: updated.shareCount, shareText };
  }

  async reportPost(viewerId: string, postId: string, body: any) {
    const input = body && typeof body === 'object' ? body : {};
    const { post } = await this.loadVisiblePost(viewerId, postId);
    if (post.authorId === viewerId) {
      throw new BadRequestException('You cannot report your own post');
    }
    const reason = validateReportReason(input.reason);
    const details = validateReportDetails(input.details);
    const existing = await this.prisma.report.findFirst({
      where: { reporterId: viewerId, postId, status: 'OPEN' },
    });
    if (existing) {
      throw new ConflictException('You have already reported this post. Our team will review it.');
    }
    const report = await this.prisma.report.create({
      data: {
        reporterId: viewerId,
        reportedUserId: post.authorId,
        postId,
        reason,
        details,
      },
    });
    return { reported: true, reportId: report.id, status: report.status };
  }

  // ---------------------------------------------------------------------------
  // Comments (Page 33)
  // ---------------------------------------------------------------------------

  private shapeComment(comment: any, viewerId: string) {
    const isDeleted = comment.deletedAt != null;
    const likes: any[] = Array.isArray(comment.likes) ? comment.likes : [];
    const likerIds = new Set(likes.map((like) => like.userId));
    return {
      id: comment.id,
      postId: comment.postId,
      parentId: comment.parentId ?? null,
      text: isDeleted ? '' : comment.text ?? '',
      isDeleted,
      createdAt: comment.createdAt,
      author: this.shapeAuthor(comment.author, new Date()),
      likeCount: isDeleted ? 0 : likes.length,
      likedByViewer: isDeleted ? false : likerIds.has(viewerId),
      isOwn: comment.authorId === viewerId,
      canDelete: !isDeleted && comment.authorId === viewerId,
      replies: [] as any[],
    };
  }

  async listComments(
    viewerId: string,
    postId: string,
    query: { take?: unknown; skip?: unknown },
  ) {
    await this.loadVisiblePost(viewerId, postId);
    const take = parsePageNumber(
      query.take,
      SOCIAL_LIMITS.commentPageSize,
      1,
      SOCIAL_LIMITS.maxCommentPageSize,
    );
    const skip = parsePageNumber(query.skip, 0, 0, 1_000_000);
    const [threadTotal, commentCount, roots, descendants] = await Promise.all([
      this.prisma.comment.count({ where: { postId, parentId: null } }),
      this.prisma.comment.count({ where: { postId } }),
      this.prisma.comment.findMany({
        where: { postId, parentId: null },
        orderBy: { createdAt: 'desc' },
        skip,
        take,
        include: COMMENT_INCLUDE,
      }),
      this.prisma.comment.findMany({
        where: { postId, parentId: { not: null } },
        orderBy: { createdAt: 'asc' },
        include: COMMENT_INCLUDE,
      }),
    ]);

    const rawChildren = new Map<string, any[]>();
    for (const child of descendants) {
      if (!child.parentId) continue;
      const list = rawChildren.get(child.parentId) ?? [];
      list.push(child);
      rawChildren.set(child.parentId, list);
    }
    const attach = (comment: any): any => {
      const shaped = this.shapeComment(comment, viewerId);
      shaped.replies = (rawChildren.get(comment.id) ?? []).map(attach);
      return shaped;
    };
    const items = roots.map(attach);
    return {
      postId,
      total: threadTotal,
      commentCount,
      take,
      skip,
      hasMore: skip + items.length < threadTotal,
      items,
    };
  }

  async addComment(viewerId: string, postId: string, body: any) {
    await this.loadVisiblePost(viewerId, postId);
    const input = body && typeof body === 'object' ? body : {};
    const text = validateCommentText(input.text);
    let parentId: string | null = null;
    if (input.parentId !== undefined && input.parentId !== null && input.parentId !== '') {
      if (typeof input.parentId !== 'string') {
        throw new BadRequestException('Reply target is invalid');
      }
      const parent = await this.prisma.comment.findUnique({
        where: { id: input.parentId.trim() },
      });
      if (!parent || parent.postId !== postId) {
        throw new NotFoundException('Comment not found');
      }
      if (parent.deletedAt) {
        throw new BadRequestException('You cannot reply to a deleted comment');
      }
      parentId = parent.id;
    }
    const created = await this.prisma.comment.create({
      data: { postId, authorId: viewerId, parentId, text },
    });
    const withRelations = await this.prisma.comment.findUnique({
      where: { id: created.id },
      include: COMMENT_INCLUDE,
    });
    const comment = this.shapeComment(
      withRelations ?? { ...created, author: null, likes: [] },
      viewerId,
    );
    const commentCount = await this.prisma.comment.count({ where: { postId } });
    return { comment, commentCount };
  }

  async likeComment(userId: string, commentId: string) {
    return this.setCommentLike(userId, commentId, true);
  }

  async unlikeComment(userId: string, commentId: string) {
    return this.setCommentLike(userId, commentId, false);
  }

  private async setCommentLike(userId: string, commentId: string, liked: boolean) {
    const comment = await this.prisma.comment.findUnique({
      where: { id: commentId },
      select: { id: true, postId: true, deletedAt: true },
    });
    if (!comment) throw new NotFoundException('Comment not found');
    await this.loadVisiblePost(userId, comment.postId);
    if (comment.deletedAt) throw new BadRequestException('This comment was deleted');
    if (liked) {
      await this.prisma.commentLike.upsert({
        where: { commentId_userId: { commentId, userId } },
        create: { commentId, userId },
        update: {},
      });
    } else {
      await this.prisma.commentLike.deleteMany({ where: { commentId, userId } });
    }
    const likeCount = await this.prisma.commentLike.count({ where: { commentId } });
    return { commentId, liked, likeCount };
  }

  async deleteComment(userId: string, commentId: string) {
    const comment = await this.prisma.comment.findUnique({
      where: { id: commentId },
      select: { id: true, postId: true, authorId: true, deletedAt: true },
    });
    if (!comment) throw new NotFoundException('Comment not found');
    if (comment.authorId !== userId) {
      throw new ForbiddenException('You can only delete your own comments');
    }
    if (!comment.deletedAt) {
      await this.prisma.commentLike.deleteMany({ where: { commentId } });
      await this.prisma.comment.update({
        where: { id: commentId },
        data: { deletedAt: new Date(), text: '' },
      });
    }
    const commentCount = await this.prisma.comment.count({ where: { postId: comment.postId } });
    return { deleted: true, commentId, commentCount };
  }

  // ---------------------------------------------------------------------------
  // Followers & Following (Page 34)
  // ---------------------------------------------------------------------------

  private async resolveSocialUser(viewerId: string, userIdOrMe: string) {
    const id = userIdOrMe === 'me' ? viewerId : userIdOrMe;
    const user = await this.prisma.user.findUnique({
      where: { id },
      select: SOCIAL_USER_SELECT,
    });
    if (!user || user.status !== 'ACTIVE') throw new NotFoundException('User not found');
    return user;
  }

  private shapeSocialPerson(
    user: SocialUserRow,
    ctx: {
      viewerId: string;
      followingIds: Set<string>;
      followerIds: Set<string>;
      followedAt?: Date;
      now: Date;
    },
  ) {
    const profile = user.profile;
    const now = ctx.now;
    const rank = typeof profile?.rank === 'number' ? profile.rank : 0;
    const isSelf = user.id === ctx.viewerId;
    return {
      id: user.id,
      username: user.username,
      displayName: profile?.displayName ?? user.fullName ?? user.username,
      avatarUrl: profile?.avatarUrl ?? null,
      isVerified: profile?.isVerified === true,
      isOnline: isOnlineAt(user.lastActiveAt, ONLINE_WINDOW_MS, now),
      rank,
      rankTier: rankTier(rank),
      age: profile?.age ?? null,
      city: profile?.location ?? null,
      country: user.country ?? null,
      followedAt: ctx.followedAt ?? null,
      isSelf,
      isFollowing: !isSelf && ctx.followingIds.has(user.id),
      followsViewer: !isSelf && ctx.followerIds.has(user.id),
    };
  }

  followers(
    viewerId: string,
    userId: string,
    query: { take?: unknown; skip?: unknown; q?: unknown },
  ) {
    return this.followList(viewerId, userId, 'followers', query);
  }

  following(
    viewerId: string,
    userId: string,
    query: { take?: unknown; skip?: unknown; q?: unknown },
  ) {
    return this.followList(viewerId, userId, 'following', query);
  }

  private async followList(
    viewerId: string,
    userIdOrMe: string,
    list: 'followers' | 'following',
    query: { take?: unknown; skip?: unknown; q?: unknown },
  ) {
    const target = await this.resolveSocialUser(viewerId, userIdOrMe);
    const take = parsePageNumber(
      query.take,
      SOCIAL_LIMITS.peoplePageSize,
      1,
      SOCIAL_LIMITS.maxPeoplePageSize,
    );
    const skip = parsePageNumber(query.skip, 0, 0, 1_000_000);
    const q = normalizeSearchQuery(query.q);
    const personFilter: Prisma.UserWhereInput = q
      ? {
          OR: [
            { username: { contains: q, mode: 'insensitive' } },
            { profile: { displayName: { contains: q, mode: 'insensitive' } } },
          ],
        }
      : {};
    const where: Prisma.FollowWhereInput =
      list === 'followers'
        ? { followingId: target.id, ...(q ? { follower: personFilter } : {}) }
        : { followerId: target.id, ...(q ? { following: personFilter } : {}) };
    const include =
      list === 'followers'
        ? { follower: { select: SOCIAL_USER_SELECT } }
        : { following: { select: SOCIAL_USER_SELECT } };
    const [total, rows, followerCount, followingCount, viewerFollowing, viewerFollowers] =
      await Promise.all([
        this.prisma.follow.count({ where }),
        this.prisma.follow.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip,
          take,
          include,
        }) as Promise<any[]>,
        this.prisma.follow.count({ where: { followingId: target.id } }),
        this.prisma.follow.count({ where: { followerId: target.id } }),
        this.prisma.follow.findMany({
          where: { followerId: viewerId },
          select: { followingId: true },
        }),
        this.prisma.follow.findMany({
          where: { followingId: viewerId },
          select: { followerId: true },
        }),
      ]);
    const followingIds = new Set(viewerFollowing.map((row) => row.followingId));
    const followerIds = new Set(viewerFollowers.map((row) => row.followerId));
    const now = new Date();
    const items = rows.map((row) =>
      this.shapeSocialPerson(list === 'followers' ? row.follower : row.following, {
        viewerId,
        followingIds,
        followerIds,
        followedAt: row.createdAt,
        now,
      }),
    );
    return {
      userId: target.id,
      username: target.username,
      displayName: target.profile?.displayName ?? target.fullName ?? target.username,
      list,
      q,
      take,
      skip,
      total,
      hasMore: skip + items.length < total,
      counts: { followers: followerCount, following: followingCount },
      items,
    };
  }

  async followUser(viewerId: string, userId: string) {
    const target = await this.resolveSocialUser(viewerId, userId);
    if (target.id === viewerId) throw new BadRequestException('You cannot follow yourself');
    await this.prisma.follow.upsert({
      where: { followerId_followingId: { followerId: viewerId, followingId: target.id } },
      create: { followerId: viewerId, followingId: target.id },
      update: {},
    });
    const followersCount = await this.prisma.follow.count({ where: { followingId: target.id } });
    return { userId: target.id, following: true, followersCount };
  }

  async unfollowUser(viewerId: string, userId: string) {
    const target = await this.resolveSocialUser(viewerId, userId);
    await this.prisma.follow.deleteMany({
      where: { followerId: viewerId, followingId: target.id },
    });
    const followersCount = await this.prisma.follow.count({ where: { followingId: target.id } });
    return { userId: target.id, following: false, followersCount };
  }

  async removeFollower(viewerId: string, userIdOrMe: string, followerId: string) {
    const ownerId = userIdOrMe === 'me' ? viewerId : userIdOrMe;
    if (ownerId !== viewerId) {
      throw new ForbiddenException('You can only remove your own followers');
    }
    if (!followerId || followerId === viewerId) {
      throw new BadRequestException('Invalid follower');
    }
    const result = await this.prisma.follow.deleteMany({
      where: { followerId, followingId: viewerId },
    });
    if (result.count === 0) throw new NotFoundException('That user is not following you');
    const followersCount = await this.prisma.follow.count({ where: { followingId: viewerId } });
    return { removed: true, userId: followerId, followersCount };
  }
}
