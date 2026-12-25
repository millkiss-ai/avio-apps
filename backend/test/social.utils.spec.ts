import {
  audienceLabel,
  buildShareText,
  canViewPostAudience,
  mediaTypeFromUrl,
  normalizeAudience,
  normalizeCaption,
  normalizeFeedScope,
  normalizeHashtags,
  normalizePostMedia,
  normalizePostText,
  parseHashtagFilter,
  parsePageNumber,
  postEngagementScore,
  scoreRecommended,
  scoreTrending,
  sharedInterestCount,
  validateCommentText,
  validateReportReason,
} from '../src/social/social.utils';

function dataUrl(mime: string, bytes: number): string {
  return `data:${mime};base64,${Buffer.alloc(bytes, 1).toString('base64')}`;
}

describe('Social post validation', () => {
  it('trims post text and rejects empty/overlong/non-text values', () => {
    expect(normalizePostText(undefined)).toBe('');
    expect(normalizePostText('  hello \r\nworld  ')).toBe('hello \nworld');
    expect(() => normalizePostText(42)).toThrow('Post text must be text');
    expect(() => normalizePostText('a'.repeat(2001))).toThrow('2000 characters');
    expect(normalizePostText('a'.repeat(2000))).toHaveLength(2000);
  });

  it('normalizes captions and audience choices', () => {
    expect(normalizeCaption('  sunset ')).toBe('sunset');
    expect(normalizeCaption('   ')).toBeNull();
    expect(() => normalizeCaption('a'.repeat(201))).toThrow('200 characters');
    expect(() => normalizeCaption(7)).toThrow('Caption must be text');

    expect(normalizeAudience(undefined)).toBe('PUBLIC');
    expect(normalizeAudience(' followers ')).toBe('FOLLOWERS');
    expect(normalizeAudience('PRIVATE')).toBe('PRIVATE');
    expect(() => normalizeAudience('friends')).toThrow('Audience must be Everyone, Followers or Only me');
    expect(audienceLabel('FOLLOWERS')).toBe('Followers');
    expect(audienceLabel('unknown')).toBe('Everyone');
  });

  it('validates photo and video uploads with type, size and caption checks', () => {
    const photo = dataUrl('image/png', 120);
    const video = dataUrl('video/mp4', 240);
    const media = normalizePostMedia(
      [
        { type: 'PHOTO', dataUrl: photo, caption: '  my photo  ' },
        { type: 'VIDEO', dataUrl: video },
        { type: 'PHOTO', url: 'https://cdn.example.com/pic.jpg' },
      ],
      undefined,
    );
    expect(media).toHaveLength(3);
    expect(media[0]).toMatchObject({ type: 'PHOTO', url: photo, caption: 'my photo' });
    expect(media[0].sizeBytes).toBe(120);
    expect(media[1]).toMatchObject({ type: 'VIDEO', url: video, caption: null });
    expect(media[1].sizeBytes).toBe(240);
    expect(media[2]).toMatchObject({ type: 'PHOTO', url: 'https://cdn.example.com/pic.jpg', sizeBytes: 0 });

    expect(() => normalizePostMedia([{ type: 'PHOTO', dataUrl: 'data:text/plain;base64,AAAA' }], undefined)).toThrow(
      'Photo 1 must be a PNG, JPEG, WebP or GIF image',
    );
    expect(() => normalizePostMedia([{ type: 'VIDEO', dataUrl: photo }], undefined)).toThrow(
      'Video 1 must be an MP4, WebM, MOV, OGG or MKV video',
    );
    expect(() => normalizePostMedia([{ type: 'AUDIO', dataUrl: photo }], undefined)).toThrow(
      'Media type must be PHOTO or VIDEO',
    );
    expect(() => normalizePostMedia([{ type: 'PHOTO', dataUrl: 'data:image/png;base64,A' }], undefined)).toThrow(
      'not valid base64',
    );
    expect(() => normalizePostMedia([{ type: 'PHOTO', dataUrl: dataUrl('image/png', 5 * 1024 * 1024 + 1) }], undefined)).toThrow(
      'Photo 1 is too large (max 5 MB)',
    );
    expect(() => normalizePostMedia([{ type: 'VIDEO', dataUrl: dataUrl('video/mp4', 12 * 1024 * 1024 + 1) }], undefined)).toThrow(
      'Video 1 is too large (max 12 MB)',
    );
    expect(() => normalizePostMedia(Array.from({ length: 7 }, () => ({ type: 'PHOTO', dataUrl: photo })), undefined)).toThrow(
      'up to 6 photos or videos',
    );
    expect(() => normalizePostMedia('not-a-list', undefined)).toThrow('Media must be a list');
  });

  it('rejects combined attachments over the 14 MB per-post budget', () => {
    const photo = dataUrl('image/png', 5 * 1024 * 1024);
    const video = dataUrl('video/mp4', 10 * 1024 * 1024);
    expect(() =>
      normalizePostMedia(
        [
          { type: 'PHOTO', dataUrl: photo },
          { type: 'VIDEO', dataUrl: video },
        ],
        undefined,
      ),
    ).toThrow('Attachments are too large together (max 14 MB per post)');
    expect(() =>
      normalizePostMedia(undefined, [photo, video]),
    ).toThrow('Attachments are too large together (max 14 MB per post)');
  });

  it('accepts legacy mediaUrls and infers video items', () => {
    const legacy = normalizePostMedia(undefined, [
      dataUrl('image/jpeg', 10),
      dataUrl('video/webm', 10),
      'https://cdn.example.com/clip.mp4',
    ]);
    expect(legacy.map((item) => item.type)).toEqual(['PHOTO', 'VIDEO', 'VIDEO']);
    expect(mediaTypeFromUrl('data:image/png;base64,AA==')).toBe('PHOTO');
    expect(mediaTypeFromUrl('https://x.test/a.mov?x=1')).toBe('VIDEO');
  });

  it('combines explicit and in-text hashtags, de-duplicates and rejects invalid ones', () => {
    const tags = normalizeHashtags(
      ['#Travel', 'food', 'travel'],
      ['Hello #World from #travel', 'Caption #Food #LA_2026'],
    );
    expect(tags).toEqual(['travel', 'food', 'world', 'la_2026']);
    expect(() => normalizeHashtags(['good tag'], [])).toThrow('letters, numbers and underscores');
    expect(() => normalizeHashtags('travel', [])).toThrow('Hashtags must be a list');
    expect(() =>
      normalizeHashtags(
        Array.from({ length: 11 }, (_, i) => `tag${i}`),
        [],
      ),
    ).toThrow('up to 10 hashtags');
    // Overlong in-text tokens are ignored rather than rejected.
    expect(normalizeHashtags(undefined, ['#' + 'a'.repeat(31)])).toEqual([]);
  });
});

describe('Social pagination, filters and visibility', () => {
  it('normalizes feed scope, hashtag filter and page numbers', () => {
    expect(normalizeFeedScope(undefined)).toBe('recommended');
    expect(normalizeFeedScope(' Following ')).toBe('following');
    expect(() => normalizeFeedScope('latest')).toThrow('Unknown feed scope "latest"');
    expect(parseHashtagFilter('#Travel')).toBe('travel');
    expect(parseHashtagFilter('  ')).toBeNull();
    expect(() => parseHashtagFilter('bad tag')).toThrow('Invalid hashtag filter');
    expect(parsePageNumber(undefined, 20, 1, 50)).toBe(20);
    expect(parsePageNumber('999', 20, 1, 50)).toBe(50);
    expect(parsePageNumber('-4', 0, 0, 100)).toBe(0);
    expect(parsePageNumber('abc', 20, 1, 50)).toBe(20);
    expect(parsePageNumber(7, 20, 1, 50)).toBe(7);
  });

  it('applies audience visibility rules', () => {
    expect(canViewPostAudience('PUBLIC', false, false)).toBe(true);
    expect(canViewPostAudience('FOLLOWERS', false, false)).toBe(false);
    expect(canViewPostAudience('FOLLOWERS', false, true)).toBe(true);
    expect(canViewPostAudience('PRIVATE', false, true)).toBe(false);
    expect(canViewPostAudience('PRIVATE', true, false)).toBe(true);
  });

  it('validates comments and report fields', () => {
    expect(validateCommentText('  hello  ')).toBe('hello');
    expect(() => validateCommentText('   ')).toThrow('Comment cannot be empty');
    expect(() => validateCommentText('a'.repeat(1001))).toThrow('1000 characters');
    expect(validateReportReason(' Spam ')).toBe('Spam');
    expect(() => validateReportReason('')).toThrow('Choose a reason for the report');
  });
});

describe('Social ranking, shared interests and share text', () => {
  const now = new Date('2026-12-25T12:00:00Z');

  it('weights likes, comments, shares and saves', () => {
    expect(postEngagementScore({ likeCount: 2, commentCount: 1, shareCount: 1, saveCount: 1 })).toBe(15);
    expect(postEngagementScore({ likeCount: 0, commentCount: 0, shareCount: 0, saveCount: 0 })).toBe(0);
  });

  it('ranks fresher and more engaging posts higher, with shared-interest boosts', () => {
    const hourAgo = new Date(now.getTime() - 3_600_000);
    const weekAgo = new Date(now.getTime() - 7 * 24 * 3_600_000);
    expect(scoreRecommended(10, hourAgo, now)).toBeGreaterThan(scoreRecommended(10, weekAgo, now));
    expect(scoreRecommended(20, hourAgo, now)).toBeGreaterThan(scoreRecommended(10, hourAgo, now));
    expect(scoreRecommended(10, hourAgo, now, 2)).toBeGreaterThan(scoreRecommended(10, hourAgo, now, 0));
    expect(scoreTrending(10, hourAgo, now)).toBeGreaterThan(scoreTrending(4, hourAgo, now));
    expect(scoreTrending(10, hourAgo, now)).toBeGreaterThan(scoreTrending(10, weekAgo, now));
    expect(scoreTrending(0, hourAgo, now)).toBe(0);
  });

  it('counts shared interests case-insensitively without duplicates', () => {
    expect(sharedInterestCount(['Music', 'travel', 'music', 'food', 3], ['music', 'Travel', 'art'])).toBe(2);
    expect(sharedInterestCount(null, ['music'])).toBe(0);
    expect(sharedInterestCount(['music'], null)).toBe(0);
  });

  it('builds honest clipboard share text for text, hashtags and media-only posts', () => {
    expect(
      buildShareText({
        displayName: 'Nova Reed',
        username: 'nova',
        text: 'Sunset walk',
        hashtags: ['lagos', 'sunset'],
        mediaCount: 0,
      }),
    ).toBe('Nova Reed (@nova) on Pulse\n\nSunset walk\n\n#lagos #sunset');

    expect(
      buildShareText({
        displayName: 'Kai Stone',
        username: 'kai',
        text: '',
        hashtags: [],
        mediaCount: 2,
      }),
    ).toBe('Kai Stone (@kai) on Pulse\n\n[Shared 2 attachments on Pulse]');
  });
});
