export const POST_AUDIENCES = ['PUBLIC', 'FOLLOWERS', 'PRIVATE'] as const;
export type PostAudience = (typeof POST_AUDIENCES)[number];

export const POST_AUDIENCE_LABELS: Record<PostAudience, string> = {
  PUBLIC: 'Everyone',
  FOLLOWERS: 'Followers',
  PRIVATE: 'Only me',
};

export const POST_AUDIENCE_DESCRIPTIONS: Record<PostAudience, string> = {
  PUBLIC: 'Anyone on Pulse can see this post.',
  FOLLOWERS: 'Only people who follow you and you can see this post.',
  PRIVATE: 'Only you can see this post.',
};

export const FEED_SCOPES = ['recommended', 'following', 'new', 'trending'] as const;
export type FeedScope = (typeof FEED_SCOPES)[number];

export const FEED_SCOPE_OPTIONS: Array<{ value: FeedScope; label: string; description: string }> = [
  {
    value: 'recommended',
    label: 'Recommended',
    description: 'Posts ranked by engagement, freshness and shared interests.',
  },
  {
    value: 'following',
    label: 'Following',
    description: 'Posts from people you follow, plus your own posts.',
  },
  {
    value: 'new',
    label: 'New',
    description: 'Every visible post, newest first.',
  },
  {
    value: 'trending',
    label: 'Trending',
    description: 'Posts with likes, comments, shares or saves from the last 7 days.',
  },
];

export const POST_REPORT_REASONS = [
  'Spam',
  'Harassment or bullying',
  'Hate speech',
  'Nudity or sexual content',
  'Violence or dangerous content',
  'Misinformation',
  'Scam or fraud',
  'Something else',
];

export const SOCIAL_LIMITS = {
  maxTextLength: 2000,
  maxCaptionLength: 200,
  maxMedia: 6,
  photoMaxBytes: 5 * 1024 * 1024,
  photoMaxMb: 5,
  videoMaxBytes: 12 * 1024 * 1024,
  videoMaxMb: 12,
  // The API accepts 20 MB JSON bodies; base64 expands bytes by ~33%, so cap
  // the decoded total below that so oversized uploads fail with a clear error.
  maxTotalMediaBytes: 14 * 1024 * 1024,
  maxTotalMediaMb: 14,
  maxHashtags: 10,
  maxHashtagLength: 30,
  maxCommentLength: 1000,
  maxReportReasonLength: 120,
  maxReportDetailsLength: 500,
  feedPageSize: 20,
  maxFeedPageSize: 50,
  commentPageSize: 20,
  maxCommentPageSize: 50,
  peoplePageSize: 30,
  maxPeoplePageSize: 50,
  maxSavedPageSize: 50,
  recommendedCandidates: 400,
  trendingCandidates: 400,
  trendingWindowDays: 7,
  maxSearchLength: 60,
};
