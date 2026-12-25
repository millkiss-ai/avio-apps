import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { SocialService } from '../src/social/social.service';

type Row = Record<string, any>;

const isPlainObject = (value: any): value is Row =>
  value !== null && typeof value === 'object' && !Array.isArray(value) && !(value instanceof Date);

function createFakeDb() {
  const tables: Record<string, Row[]> = {
    user: [],
    profile: [],
    follow: [],
    block: [],
    post: [],
    postMedia: [],
    like: [],
    postSave: [],
    comment: [],
    commentLike: [],
    report: [],
  };
  let seq = 0;
  const nextId = (prefix: string) => `${prefix}_${++seq}`;
  // Monotonic timestamps so rows created in the same millisecond still order by createdAt.
  let tick = Date.now();
  const stamp = () => new Date(++tick);

  const relations: Record<string, Record<string, { table: string; key?: string; byUserId?: boolean }>> = {
    follow: {
      follower: { table: 'user', key: 'followerId' },
      following: { table: 'user', key: 'followingId' },
    },
    postSave: { post: { table: 'post', key: 'postId' } },
    user: { profile: { table: 'profile', byUserId: true } },
  };

  function relatedRows(table: string, row: Row, key: string): Row[] {
    const relation = relations[table]?.[key];
    if (!relation) return [];
    if (relation.byUserId) return tables[relation.table].filter((item) => item.userId === row.id);
    return tables[relation.table].filter((item) => item.id === row[relation.key!]);
  }

  function matchesValue(actual: any, cond: any): boolean {
    if (cond instanceof Date) {
      return actual instanceof Date && actual.getTime() === cond.getTime();
    }
    if (isPlainObject(cond)) {
      if ('in' in cond) return (cond.in as any[]).includes(actual);
      if ('notIn' in cond) return !(cond.notIn as any[]).includes(actual);
      if ('has' in cond) return Array.isArray(actual) && actual.includes(cond.has);
      if ('contains' in cond) {
        const haystack = String(actual ?? '');
        const needle = String(cond.contains ?? '');
        return cond.mode === 'insensitive'
          ? haystack.toLowerCase().includes(needle.toLowerCase())
          : haystack.includes(needle);
      }
      if ('gte' in cond) return actual != null && new Date(actual).getTime() >= new Date(cond.gte).getTime();
      if ('gt' in cond) return actual != null && new Date(actual).getTime() > new Date(cond.gt).getTime();
      if ('lte' in cond) return actual != null && new Date(actual).getTime() <= new Date(cond.lte).getTime();
      if ('lt' in cond) return actual != null && new Date(actual).getTime() < new Date(cond.lt).getTime();
      if ('not' in cond) return !matchesValue(actual, cond.not);
      return false;
    }
    return actual === cond;
  }

  function matches(row: Row, where: any, table: string): boolean {
    if (!where) return true;
    for (const [key, cond] of Object.entries(where)) {
      if (cond === undefined) continue;
      if (key === 'AND') {
        const parts = Array.isArray(cond) ? cond : [cond];
        if (!parts.every((part) => matches(row, part, table))) return false;
      } else if (key === 'OR') {
        const parts = Array.isArray(cond) ? cond : [cond];
        if (!parts.some((part) => matches(row, part, table))) return false;
      } else if (key === 'NOT') {
        const parts = Array.isArray(cond) ? cond : [cond];
        if (parts.some((part) => matches(row, part, table))) return false;
      } else if (relations[table]?.[key]) {
        const related = relatedRows(table, row, key);
        if (!related.some((item) => matches(item, cond, relations[table][key].table))) return false;
      } else if (!matchesValue(row[key], cond)) {
        return false;
      }
    }
    return true;
  }

  function applyOrder(rows: Row[], orderBy: any): Row[] {
    if (!orderBy) return rows;
    const order = Array.isArray(orderBy) ? orderBy[0] : orderBy;
    const entries = Object.entries(order);
    return [...rows].sort((left, right) => {
      for (const [field, direction] of entries) {
        const a = left[field] instanceof Date ? left[field].getTime() : left[field];
        const b = right[field] instanceof Date ? right[field].getTime() : right[field];
        if (a === b) continue;
        const cmp = a > b ? 1 : -1;
        return direction === 'desc' ? -cmp : cmp;
      }
      return 0;
    });
  }

  function paginate(rows: Row[], skip = 0, take?: number): Row[] {
    return take === undefined ? rows.slice(skip) : rows.slice(skip, skip + take);
  }

  function hydrateUser(row: Row): Row {
    return { ...row, profile: tables.profile.find((item) => item.userId === row.id) ?? null };
  }

  function hydratePost(row: Row, include?: any): Row {
    const post: Row = {
      text: '',
      mediaUrls: [],
      audience: 'PUBLIC',
      hashtags: [],
      shareCount: 0,
      createdAt: new Date(),
      updatedAt: new Date(),
      ...row,
    };
    if (!include) return post;
    const author = tables.user.find((item) => item.id === post.authorId);
    return {
      ...post,
      author: author ? hydrateUser(author) : null,
      media: tables.postMedia
        .filter((item) => item.postId === post.id)
        .sort((a, b) => a.sortOrder - b.sortOrder)
        .map((item) => ({ ...item })),
      _count: {
        likes: tables.like.filter((item) => item.postId === post.id).length,
        comments: tables.comment.filter((item) => item.postId === post.id).length,
        saves: tables.postSave.filter((item) => item.postId === post.id).length,
      },
    };
  }

  function hydrateComment(row: Row, include?: any): Row {
    const comment: Row = { parentId: null, deletedAt: null, createdAt: new Date(), ...row };
    if (!include) return comment;
    const author = tables.user.find((item) => item.id === comment.authorId);
    return {
      ...comment,
      author: author ? hydrateUser(author) : null,
      likes: tables.commentLike
        .filter((item) => item.commentId === comment.id)
        .map((item) => ({ userId: item.userId })),
    };
  }

  function hydrateFollow(row: Row, include?: any): Row {
    const follow: Row = { ...row };
    if (include?.follower) {
      const user = tables.user.find((item) => item.id === follow.followerId);
      follow.follower = user ? hydrateUser(user) : null;
    }
    if (include?.following) {
      const user = tables.user.find((item) => item.id === follow.followingId);
      follow.following = user ? hydrateUser(user) : null;
    }
    return follow;
  }

  function findCompound(table: string, where: any): Row | undefined {
    const keys = Object.values(where ?? {})[0] as Row | undefined;
    if (!keys || typeof keys !== 'object') return undefined;
    return tables[table].find((row) =>
      Object.entries(keys).every(([key, value]) => row[key] === value),
    );
  }

  function removeWhere(table: string, where: any) {
    const before = tables[table].length;
    tables[table] = tables[table].filter((row) => !matches(row, where, table));
    return { count: before - tables[table].length };
  }

  function upsertCompound(table: string, args: any) {
    const existing = findCompound(table, args.where);
    if (existing) return { ...existing };
    const keys = Object.values(args.where ?? {})[0] as Row;
    const row = { id: nextId(table), createdAt: stamp(), ...keys, ...(args.create ?? {}) };
    tables[table].push(row);
    return { ...row };
  }

  const prisma: any = {
    follow: {
      async findMany(args: any = {}) {
        const rows = tables.follow
          .filter((row) => matches(row, args.where, 'follow'))
          .map((row) => hydrateFollow(row, args.include));
        return paginate(applyOrder(rows, args.orderBy), args.skip, args.take);
      },
      async count(args: any = {}) {
        return tables.follow.filter((row) => matches(row, args.where, 'follow')).length;
      },
      async upsert(args: any) {
        return upsertCompound('follow', args);
      },
      async deleteMany(args: any = {}) {
        return removeWhere('follow', args.where);
      },
    },
    block: {
      async findMany(args: any = {}) {
        return tables.block.filter((row) => matches(row, args.where, 'block')).map((row) => ({ ...row }));
      },
    },
    profile: {
      async findUnique(args: any) {
        const profile = tables.profile.find((row) => row.userId === args.where.userId);
        return profile ? { ...profile } : null;
      },
    },
    user: {
      async findUnique(args: any) {
        const user = tables.user.find((row) => matches(row, args.where, 'user'));
        return user ? hydrateUser(user) : null;
      },
    },
    post: {
      async findMany(args: any = {}) {
        const rows = tables.post
          .filter((row) => matches(row, args.where, 'post'))
          .map((row) => hydratePost(row, args.include));
        return paginate(applyOrder(rows, args.orderBy), args.skip, args.take);
      },
      async count(args: any = {}) {
        return tables.post.filter((row) => matches(row, args.where, 'post')).length;
      },
      async findUnique(args: any) {
        const row = tables.post.find((item) => matches(item, args.where, 'post'));
        return row ? hydratePost(row, args.include) : null;
      },
      async create(args: any) {
        const { media, ...rest } = args.data;
        const post: Row = {
          id: nextId('post'),
          text: '',
          mediaUrls: [],
          audience: 'PUBLIC',
          hashtags: [],
          shareCount: 0,
          createdAt: stamp(),
          updatedAt: stamp(),
          ...rest,
        };
        tables.post.push(post);
        for (const item of media?.create ?? []) {
          tables.postMedia.push({
            id: nextId('pm'),
            postId: post.id,
            caption: null,
            sortOrder: 0,
            createdAt: new Date(),
            ...item,
          });
        }
        return { ...post };
      },
      async update(args: any) {
        const row = tables.post.find((item) => matches(item, args.where, 'post'));
        if (!row) throw new Error('Post not found in fake db');
        for (const [key, value] of Object.entries(args.data ?? {})) {
          if (isPlainObject(value) && 'increment' in value) {
            row[key] = (row[key] ?? 0) + Number(value.increment);
          } else {
            row[key] = value;
          }
        }
        row.updatedAt = new Date();
        return { ...row };
      },
    },
    like: {
      async findMany(args: any = {}) {
        return tables.like.filter((row) => matches(row, args.where, 'like')).map((row) => ({ ...row }));
      },
      async upsert(args: any) {
        return upsertCompound('like', args);
      },
      async deleteMany(args: any = {}) {
        return removeWhere('like', args.where);
      },
      async count(args: any = {}) {
        return tables.like.filter((row) => matches(row, args.where, 'like')).length;
      },
    },
    postSave: {
      async findMany(args: any = {}) {
        const rows = tables.postSave
          .filter((row) => matches(row, args.where, 'postSave'))
          .map((row) => {
            if (!args.include?.post) return { ...row };
            const post = tables.post.find((item) => item.id === row.postId);
            return { ...row, post: post ? hydratePost(post, args.include.post.include) : null };
          });
        return paginate(applyOrder(rows, args.orderBy), args.skip, args.take);
      },
      async count(args: any = {}) {
        return tables.postSave.filter((row) => matches(row, args.where, 'postSave')).length;
      },
      async upsert(args: any) {
        return upsertCompound('postSave', args);
      },
      async deleteMany(args: any = {}) {
        return removeWhere('postSave', args.where);
      },
    },
    comment: {
      async findMany(args: any = {}) {
        const rows = tables.comment
          .filter((row) => matches(row, args.where, 'comment'))
          .map((row) => hydrateComment(row, args.include));
        return paginate(applyOrder(rows, args.orderBy), args.skip, args.take);
      },
      async findUnique(args: any) {
        const row = tables.comment.find((item) => matches(item, args.where, 'comment'));
        return row ? hydrateComment(row, args.include) : null;
      },
      async count(args: any = {}) {
        return tables.comment.filter((row) => matches(row, args.where, 'comment')).length;
      },
      async create(args: any) {
        const row: Row = {
          id: nextId('comment'),
          parentId: null,
          deletedAt: null,
          createdAt: stamp(),
          ...args.data,
        };
        tables.comment.push(row);
        return { ...row };
      },
      async update(args: any) {
        const row = tables.comment.find((item) => matches(item, args.where, 'comment'));
        if (!row) throw new Error('Comment not found in fake db');
        Object.assign(row, args.data);
        return { ...row };
      },
    },
    commentLike: {
      async upsert(args: any) {
        return upsertCompound('commentLike', args);
      },
      async deleteMany(args: any = {}) {
        return removeWhere('commentLike', args.where);
      },
      async count(args: any = {}) {
        return tables.commentLike.filter((row) => matches(row, args.where, 'commentLike')).length;
      },
    },
    report: {
      async findFirst(args: any = {}) {
        const row = tables.report.find((item) => matches(item, args.where, 'report'));
        return row ? { ...row } : null;
      },
      async create(args: any) {
        const row: Row = {
          id: nextId('report'),
          status: 'OPEN',
          details: null,
          createdAt: new Date(),
          ...args.data,
        };
        tables.report.push(row);
        return { ...row };
      },
    },
  };

  function addUser(username: string, profile: Row = {}) {
    const id = `user_${username}`;
    tables.user.push({
      id,
      username,
      fullName: null,
      country: 'NG',
      status: 'ACTIVE',
      lastActiveAt: new Date(),
      createdAt: new Date(),
      ...(profile.user ?? {}),
    });
    tables.profile.push({
      id: `profile_${username}`,
      userId: id,
      displayName: username.charAt(0).toUpperCase() + username.slice(1),
      avatarUrl: null,
      isVerified: false,
      rank: 60,
      interests: [],
      location: 'Lagos',
      age: 25,
      ...profile,
    });
    return id;
  }

  function addFollow(followerId: string, followingId: string) {
    tables.follow.push({ id: nextId('follow'), followerId, followingId, createdAt: stamp() });
  }

  function addBlock(blockerId: string, blockedId: string) {
    tables.block.push({ id: nextId('block'), blockerId, blockedId, createdAt: new Date() });
  }

  function seedPost(partial: Row) {
    const post: Row = {
      id: nextId('seedpost'),
      authorId: '',
      text: '',
      mediaUrls: [],
      audience: 'PUBLIC',
      hashtags: [],
      shareCount: 0,
      createdAt: new Date(),
      updatedAt: new Date(),
      ...partial,
    };
    tables.post.push(post);
    return post;
  }

  return { prisma, tables, addUser, addFollow, addBlock, seedPost };
}

const PHOTO_DATA_URL = `data:image/png;base64,${Buffer.from([1, 2, 3, 4]).toString('base64')}`;
const VIDEO_DATA_URL = `data:video/mp4;base64,${Buffer.from([5, 6, 7, 8, 9]).toString('base64')}`;

describe('SocialService (Module 8)', () => {
  let db: ReturnType<typeof createFakeDb>;
  let service: SocialService;
  let nova: string;
  let kai: string;

  beforeEach(() => {
    db = createFakeDb();
    service = new SocialService(db.prisma);
    nova = db.addUser('nova', { displayName: 'Nova Reed', interests: ['music', 'travel'] });
    kai = db.addUser('kai', { displayName: 'Kai Stone', interests: ['music'] });
  });

  describe('creating posts and feed scopes', () => {
    it('creates a post with photo, caption, hashtags and audience', async () => {
      const post = await service.createPost(nova, {
        text: 'Sunset at the beach #Lagos',
        media: [{ type: 'PHOTO', dataUrl: PHOTO_DATA_URL, caption: 'Golden hour #sunset' }],
        hashtags: ['#Beach'],
        audience: 'followers',
      });

      expect(post).toMatchObject({
        authorId: nova,
        text: 'Sunset at the beach #Lagos',
        audience: 'FOLLOWERS',
        audienceLabel: 'Followers',
        hashtags: ['beach', 'lagos', 'sunset'],
        likeCount: 0,
        commentCount: 0,
        shareCount: 0,
        saveCount: 0,
        likedByViewer: false,
        savedByViewer: false,
        isOwnPost: true,
        isFollowingAuthor: false,
      });
      expect(post.media).toHaveLength(1);
      expect(post.media[0]).toMatchObject({
        type: 'PHOTO',
        url: PHOTO_DATA_URL,
        caption: 'Golden hour #sunset',
      });
      expect(post.mediaUrls).toEqual([PHOTO_DATA_URL]);
      expect(post.author).toMatchObject({
        id: nova,
        username: 'nova',
        displayName: 'Nova Reed',
        rank: 60,
        rankTier: 'Silver',
      });
      expect(db.tables.postMedia).toHaveLength(1);
      expect(db.tables.postMedia[0]).toMatchObject({ type: 'PHOTO', sortOrder: 0 });
    });

    it('supports media-only posts, videos and legacy mediaUrls', async () => {
      const videoOnly = await service.createPost(nova, {
        media: [{ type: 'VIDEO', dataUrl: VIDEO_DATA_URL, caption: '  clip  ' }],
      });
      expect(videoOnly.text).toBe('');
      expect(videoOnly.media[0]).toMatchObject({ type: 'VIDEO', caption: 'clip' });

      const legacy = await service.createPost(nova, {
        text: 'From an old client',
        mediaUrls: [PHOTO_DATA_URL, VIDEO_DATA_URL],
      });
      expect(legacy.media.map((item: any) => item.type)).toEqual(['PHOTO', 'VIDEO']);
    });

    it('rejects empty posts and invalid input', async () => {
      await expect(service.createPost(nova, {})).rejects.toThrow(BadRequestException);
      await expect(service.createPost(nova, { text: '   ' })).rejects.toThrow(
        'Write something or add a photo or video to post',
      );
      await expect(service.createPost(nova, { text: 'x', audience: 'friends' })).rejects.toThrow(
        'Audience must be Everyone, Followers or Only me',
      );
      await expect(
        service.createPost(nova, { text: 'x', media: [{ type: 'PHOTO', dataUrl: 'data:audio/mp3;base64,AAAA' }] }),
      ).rejects.toThrow('Photo 1 must be a PNG, JPEG, WebP or GIF image');
      await expect(
        service.createPost(nova, { text: '#a #b #c #d #e #f #g #h #i #j #k' }),
      ).rejects.toThrow('up to 10 hashtags');
    });

    it('reports feed options and limits', () => {
      const options = service.options();
      expect(options.audiences.map((item: any) => item.value)).toEqual(['PUBLIC', 'FOLLOWERS', 'PRIVATE']);
      expect(options.feedScopes.map((item: any) => item.value)).toEqual([
        'recommended',
        'following',
        'new',
        'trending',
      ]);
      expect(options.reportReasons).toContain('Spam');
      expect(options.limits).toMatchObject({
        maxMedia: 6,
        photoMaxMb: 5,
        videoMaxMb: 12,
        maxTotalMediaMb: 14,
        maxHashtags: 10,
      });
    });

    it('filters posts by audience and follow relationship', async () => {
      const publicPost = await service.createPost(nova, { text: 'public post #Lagos' });
      const followersPost = await service.createPost(nova, {
        text: 'followers only',
        audience: 'FOLLOWERS',
      });
      const privatePost = await service.createPost(nova, {
        text: 'just me',
        audience: 'PRIVATE',
      });

      // Kai does not follow Nova yet: only the public post is visible.
      expect((await service.getFeed(kai, { scope: 'new' })).items.map((item: any) => item.id)).toEqual([
        publicPost.id,
      ]);
      expect(
        (await service.getFeed(kai, { scope: 'recommended' })).items.map((item: any) => item.id),
      ).toEqual([publicPost.id]);
      expect((await service.getFeed(kai, { scope: 'following' })).items).toEqual([]);
      await expect(service.getPost(kai, followersPost.id)).rejects.toThrow(NotFoundException);
      await expect(service.getPost(kai, privatePost.id)).rejects.toThrow(NotFoundException);

      // Once Kai follows Nova, followers-only posts become visible.
      db.addFollow(kai, nova);
      expect(
        (await service.getFeed(kai, { scope: 'new' })).items.map((item: any) => item.id).sort(),
      ).toEqual([publicPost.id, followersPost.id].sort());
      const following = await service.getFeed(kai, { scope: 'following' });
      expect(following.items.map((item: any) => item.id).sort()).toEqual(
        [publicPost.id, followersPost.id].sort(),
      );
      expect(
        following.items.find((item: any) => item.id === followersPost.id)?.isFollowingAuthor,
      ).toBe(true);
      expect((await service.getPost(kai, followersPost.id)).id).toBe(followersPost.id);
      await expect(service.getPost(kai, privatePost.id)).rejects.toThrow(NotFoundException);

      // Nova always sees her own private post.
      expect(
        (await service.getFeed(nova, { scope: 'new' })).items.map((item: any) => item.id).sort(),
      ).toEqual([publicPost.id, followersPost.id, privatePost.id].sort());
      expect((await service.getPost(nova, privatePost.id)).isOwnPost).toBe(true);

      // Hashtag filter is case-insensitive and strips '#'.
      const tagged = await service.getFeed(kai, { scope: 'new', tag: '#LAGOS' });
      expect(tagged.items.map((item: any) => item.id)).toEqual([publicPost.id]);
      expect(tagged.tag).toBe('lagos');
    });

    it('hides posts from blocked users and lets authors block visibility', async () => {
      const publicPost = await service.createPost(nova, { text: 'blocked soon' });
      db.addBlock(nova, kai);
      expect((await service.getFeed(kai, { scope: 'new' })).items).toEqual([]);
      await expect(service.getPost(kai, publicPost.id)).rejects.toThrow(NotFoundException);
    });

    it('ranked recommended posts boost shared interests and freshness, trending ranks engagement only', async () => {
      const now = Date.now();
      const zed = db.addUser('zed', { displayName: 'Zed Young', interests: ['food'] });
      db.seedPost({
        id: 'fresh-music',
        authorId: nova,
        text: 'Fresh track #music',
        hashtags: ['music'],
        createdAt: new Date(now - 5 * 60_000),
      });
      db.seedPost({
        id: 'older-engaged',
        authorId: zed,
        text: 'Older post',
        hashtags: [],
        createdAt: new Date(now - 5 * 3_600_000),
      });
      db.tables.like.push(
        { id: 'lk1', postId: 'older-engaged', userId: 'other1', createdAt: new Date() },
        { id: 'lk2', postId: 'older-engaged', userId: 'other2', createdAt: new Date() },
      );

      const recommended = await service.getFeed(kai, { scope: 'recommended' });
      expect(recommended.items.map((item: any) => item.id)).toEqual([
        'fresh-music',
        'older-engaged',
      ]);

      const trending = await service.getFeed(kai, { scope: 'trending' });
      expect(trending.items.map((item: any) => item.id)).toEqual(['older-engaged']);
      expect(trending.items[0].likeCount).toBe(2);

      const newest = await service.getFeed(kai, { scope: 'new' });
      expect(newest.items.map((item: any) => item.id)).toEqual(['fresh-music', 'older-engaged']);
    });
  });

  describe('post actions: like, save, share, report', () => {
    it('likes and unlikes idempotently with real counts', async () => {
      const post = await service.createPost(nova, { text: 'like me' });
      expect(await service.likePost(kai, post.id)).toEqual({ postId: post.id, liked: true, likeCount: 1 });
      expect(await service.likePost(kai, post.id)).toEqual({ postId: post.id, liked: true, likeCount: 1 });
      expect(await service.likePost(nova, post.id)).toEqual({ postId: post.id, liked: true, likeCount: 2 });
      expect((await service.getPost(kai, post.id)).likedByViewer).toBe(true);
      expect((await service.getPost(kai, post.id)).likeCount).toBe(2);
      expect(await service.unlikePost(kai, post.id)).toEqual({ postId: post.id, liked: false, likeCount: 1 });
      expect((await service.getPost(kai, post.id)).likedByViewer).toBe(false);
      await expect(service.likePost(kai, 'missing')).rejects.toThrow(NotFoundException);
    });

    it('saves posts and lists saved posts for the viewer only', async () => {
      const first = await service.createPost(nova, { text: 'first' });
      const second = await service.createPost(nova, { text: 'second' });
      expect(await service.savePost(kai, first.id)).toEqual({ postId: first.id, saved: true, saveCount: 1 });
      expect(await service.savePost(kai, second.id)).toEqual({ postId: second.id, saved: true, saveCount: 1 });

      const saved = await service.savedPosts(kai, {});
      expect(saved.total).toBe(2);
      expect(saved.items.map((item: any) => item.id)).toEqual([second.id, first.id]);
      expect(saved.items.every((item: any) => item.savedByViewer === true)).toBe(true);
      expect((await service.savedPosts(nova, {})).items).toEqual([]);

      expect(await service.unsavePost(kai, first.id)).toEqual({ postId: first.id, saved: false, saveCount: 0 });
      expect((await service.savedPosts(kai, {})).items.map((item: any) => item.id)).toEqual([second.id]);
      expect((await service.getPost(kai, second.id)).saveCount).toBe(1);
    });

    it('increments the share count and returns honest clipboard text', async () => {
      const post = await service.createPost(nova, {
        text: 'Share this #Pulse',
        hashtags: ['community'],
      });
      const first = await service.sharePost(kai, post.id);
      expect(first.shareCount).toBe(1);
      expect(first.shareText).toBe(
        'Nova Reed (@nova) on Pulse\n\nShare this #Pulse\n\n#community #pulse',
      );
      const second = await service.sharePost(kai, post.id);
      expect(second.shareCount).toBe(2);

      const mediaOnly = await service.createPost(nova, {
        media: [{ type: 'PHOTO', dataUrl: PHOTO_DATA_URL }],
      });
      expect((await service.sharePost(kai, mediaOnly.id)).shareText).toBe(
        'Nova Reed (@nova) on Pulse\n\n[Shared 1 attachment on Pulse]',
      );
    });

    it('reports other users posts once and rejects own or duplicate reports', async () => {
      const post = await service.createPost(nova, { text: 'reported post' });
      const report = await service.reportPost(kai, post.id, {
        reason: 'Spam',
        details: '  repeated links  ',
      });
      expect(report).toMatchObject({ reported: true, status: 'OPEN' });
      expect(db.tables.report[0]).toMatchObject({
        reporterId: kai,
        reportedUserId: nova,
        postId: post.id,
        reason: 'Spam',
        details: 'repeated links',
        status: 'OPEN',
      });
      await expect(service.reportPost(kai, post.id, { reason: 'Spam' })).rejects.toThrow(
        ConflictException,
      );
      await expect(service.reportPost(nova, post.id, { reason: 'Spam' })).rejects.toThrow(
        'You cannot report your own post',
      );
      await expect(service.reportPost(kai, post.id, { reason: '   ' })).rejects.toThrow(
        BadRequestException,
      );
      const other = await service.createPost(nova, { text: 'another' });
      await expect(service.reportPost(kai, other.id, { reason: '  ' })).rejects.toThrow(
        'Choose a reason for the report',
      );
    });
  });

  describe('comments, replies, likes and deletes', () => {
    it('creates comments and nested replies and returns a thread tree', async () => {
      const post = await service.createPost(nova, { text: 'discuss' });
      const first = await service.addComment(kai, post.id, { text: '  First comment  ' });
      expect(first.commentCount).toBe(1);
      expect(first.comment).toMatchObject({
        postId: post.id,
        parentId: null,
        text: 'First comment',
        isDeleted: false,
        likeCount: 0,
        likedByViewer: false,
        isOwn: true,
        canDelete: true,
        replies: [],
      });
      expect(first.comment.author).toMatchObject({ username: 'kai', displayName: 'Kai Stone' });

      const reply = await service.addComment(nova, post.id, {
        text: 'Reply to first',
        parentId: first.comment.id,
      });
      expect(reply.comment.parentId).toBe(first.comment.id);
      const nested = await service.addComment(kai, post.id, {
        text: 'Reply to reply',
        parentId: reply.comment.id,
      });
      expect(nested.comment.parentId).toBe(reply.comment.id);
      expect(nested.commentCount).toBe(3);

      const thread = await service.listComments(kai, post.id, {});
      expect(thread.total).toBe(1);
      expect(thread.commentCount).toBe(3);
      expect(thread.items).toHaveLength(1);
      expect(thread.items[0]).toMatchObject({ id: first.comment.id, text: 'First comment' });
      expect(thread.items[0].replies).toHaveLength(1);
      expect(thread.items[0].replies[0]).toMatchObject({
        id: reply.comment.id,
        text: 'Reply to first',
      });
      expect(thread.items[0].replies[0].replies[0]).toMatchObject({
        id: nested.comment.id,
        text: 'Reply to reply',
      });
      expect((await service.getPost(kai, post.id)).commentCount).toBe(3);
    });

    it('rejects empty comments and replies to missing/deleted/other-post comments', async () => {
      const post = await service.createPost(nova, { text: 'post' });
      const otherPost = await service.createPost(nova, { text: 'other' });
      await expect(service.addComment(kai, post.id, { text: '  ' })).rejects.toThrow(
        'Comment cannot be empty',
      );
      await expect(service.addComment(kai, post.id, { text: 'a'.repeat(1001) })).rejects.toThrow(
        '1000 characters',
      );
      await expect(
        service.addComment(kai, post.id, { text: 'hi', parentId: 'missing' }),
      ).rejects.toThrow(NotFoundException);

      const onOther = await service.addComment(kai, otherPost.id, { text: 'other thread' });
      await expect(
        service.addComment(kai, post.id, { text: 'hi', parentId: onOther.comment.id }),
      ).rejects.toThrow('Comment not found');
    });

    it('likes and unlikes comments and blocks interactions on deleted comments', async () => {
      const post = await service.createPost(nova, { text: 'post' });
      const added = await service.addComment(kai, post.id, { text: 'like me' });
      const commentId = added.comment.id;

      expect(await service.likeComment(nova, commentId)).toEqual({
        commentId,
        liked: true,
        likeCount: 1,
      });
      expect((await service.listComments(nova, post.id, {})).items[0]).toMatchObject({
        likeCount: 1,
        likedByViewer: true,
      });
      expect(await service.unlikeComment(nova, commentId)).toEqual({
        commentId,
        liked: false,
        likeCount: 0,
      });

      await service.likeComment(nova, commentId);
      const deleted = await service.deleteComment(kai, commentId);
      expect(deleted).toEqual({ deleted: true, commentId, commentCount: 1 });
      expect(db.tables.commentLike.filter((like) => like.commentId === commentId)).toEqual([]);

      await expect(service.likeComment(nova, commentId)).rejects.toThrow('This comment was deleted');
      await expect(
        service.addComment(nova, post.id, { text: 'reply', parentId: commentId }),
      ).rejects.toThrow('You cannot reply to a deleted comment');
      await expect(service.deleteComment(nova, commentId)).rejects.toThrow(ForbiddenException);

      const thread = await service.listComments(nova, post.id, {});
      expect(thread.items[0]).toMatchObject({
        id: commentId,
        text: '',
        isDeleted: true,
        likeCount: 0,
        likedByViewer: false,
        canDelete: false,
      });
      // Deleting twice by the author is idempotent.
      expect(await service.deleteComment(kai, commentId)).toEqual({
        deleted: true,
        commentId,
        commentCount: 1,
      });
    });

    it('keeps replies readable after a parent comment is deleted', async () => {
      const post = await service.createPost(nova, { text: 'post' });
      const root = await service.addComment(kai, post.id, { text: 'parent' });
      await service.addComment(nova, post.id, { text: 'child', parentId: root.comment.id });
      await service.deleteComment(kai, root.comment.id);

      const thread = await service.listComments(nova, post.id, {});
      expect(thread.items[0]).toMatchObject({ isDeleted: true, text: '' });
      expect(thread.items[0].replies[0]).toMatchObject({ text: 'child', isDeleted: false });
    });

    it('paginates top-level threads newest first while keeping all replies', async () => {
      const post = await service.createPost(nova, { text: 'paged' });
      const first = await service.addComment(kai, post.id, { text: 'first thread' });
      await service.addComment(kai, post.id, { text: 'second thread' });
      await service.addComment(nova, post.id, { text: 'reply', parentId: first.comment.id });

      const page = await service.listComments(nova, post.id, { take: 1, skip: 0 });
      expect(page.total).toBe(2);
      expect(page.commentCount).toBe(3);
      expect(page.hasMore).toBe(true);
      expect(page.items).toHaveLength(1);
      expect(page.items[0].text).toBe('second thread');
      expect(page.items[0].replies).toEqual([]);

      const secondPage = await service.listComments(nova, post.id, { take: 1, skip: 1 });
      expect(secondPage.hasMore).toBe(false);
      expect(secondPage.items[0].text).toBe('first thread');
      expect(secondPage.items[0].replies).toHaveLength(1);
    });
  });

  describe('followers, following and profile lists', () => {
    it('follows and unfollows with real follower counts', async () => {
      expect(await service.followUser(kai, nova)).toEqual({
        userId: nova,
        following: true,
        followersCount: 1,
      });
      expect(await service.followUser(kai, nova)).toEqual({
        userId: nova,
        following: true,
        followersCount: 1,
      });
      expect(db.tables.follow).toHaveLength(1);
      expect(await service.unfollowUser(kai, nova)).toEqual({
        userId: nova,
        following: false,
        followersCount: 0,
      });
      await expect(service.followUser(nova, nova)).rejects.toThrow('You cannot follow yourself');
      await expect(service.followUser(kai, 'missing')).rejects.toThrow(NotFoundException);
    });

    it('lists followers and following with follow-state flags and counts', async () => {
      db.addFollow(kai, nova);
      db.addFollow(nova, kai);

      const followers = await service.followers(nova, 'me', {});
      expect(followers).toMatchObject({
        userId: nova,
        username: 'nova',
        displayName: 'Nova Reed',
        list: 'followers',
        total: 1,
        counts: { followers: 1, following: 1 },
      });
      expect(followers.items[0]).toMatchObject({
        id: kai,
        username: 'kai',
        displayName: 'Kai Stone',
        isSelf: false,
        isFollowing: true,
        followsViewer: true,
        rankTier: 'Silver',
      });

      const following = await service.following(nova, 'me', {});
      expect(following.list).toBe('following');
      expect(following.total).toBe(1);
      expect(following.items[0]).toMatchObject({ id: kai, isFollowing: true, followsViewer: true });

      // Viewing someone else's list is allowed; flags stay viewer-relative.
      const otherView = await service.followers(kai, nova, {});
      expect(otherView.items[0]).toMatchObject({ id: kai, isSelf: true, isFollowing: false });
      expect(otherView.counts).toEqual({ followers: 1, following: 1 });
    });

    it('searches, paginates and only lets owners remove their own followers', async () => {
      const zed = db.addUser('zed', { displayName: 'Zed Young' });
      db.addFollow(kai, nova);
      db.addFollow(zed, nova);
      db.addFollow(nova, kai);

      const search = await service.followers(nova, 'me', { q: 'zed' });
      expect(search.total).toBe(1);
      expect(search.items.map((item: any) => item.id)).toEqual([zed]);

      const page = await service.followers(nova, 'me', { take: 1, skip: 0 });
      expect(page.total).toBe(2);
      expect(page.hasMore).toBe(true);
      expect(page.items).toHaveLength(1);
      const page2 = await service.followers(nova, 'me', { take: 1, skip: 1 });
      expect(page2.hasMore).toBe(false);

      await expect(service.removeFollower(kai, nova, zed)).rejects.toThrow(ForbiddenException);
      await expect(service.removeFollower(nova, 'me', kai)).resolves.toEqual({
        removed: true,
        userId: kai,
        followersCount: 1,
      });
      await expect(service.removeFollower(nova, 'me', kai)).rejects.toThrow(
        'That user is not following you',
      );
      await expect(service.removeFollower(nova, 'me', nova)).rejects.toThrow(BadRequestException);
      expect((await service.followers(nova, 'me', {})).total).toBe(1);
    });
  });
});
