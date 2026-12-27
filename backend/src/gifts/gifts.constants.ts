/**
 * TikTok LIVE gift catalogue for Pulse.
 *
 * TikTok does not publish an official machine-readable price list, so every
 * entry below records where its coin price was checked. To add or update a
 * gift:
 *   1. Add/replace the entry in GIFT_CATALOG (keep entries in a readable order;
 *      the API sorts them cheapest -> most expensive).
 *   2. Cross-check the coin price on at least two current public catalogues and
 *      list those sources. If sources disagree (or the gift is absent from
 *      current live catalogues), set verified: false, choose the right
 *      verificationStatus and explain why in verificationNote. Never guess.
 *   3. Put the official gift icon in mobile/assets/gifts/<code>.webp and set
 *      icon to "assets/gifts/<code>.webp" (leave null when no confirmed icon
 *      exists - the app then shows the emoji with an Unverified badge).
 *   4. Run `npm test` in backend/ (it validates ordering, required gifts,
 *      verification rules and that bundled icons exist).
 */

export type GiftCategoryId =
  | 'popular'
  | 'love'
  | 'animals'
  | 'fantasy'
  | 'luxury'
  | 'fanclub';

export type GiftVerificationStatus =
  | 'verified'
  | 'conflicting'
  | 'retired'
  | 'unlisted';

export type GiftSourceId =
  | 'livecade'
  | 'getlikes'
  | 'tokconnect'
  | 'scrollplay'
  | 'tikplay'
  | 'beetgames'
  | 'revenuelab'
  | 'whopaysinfluencers';

export type GiftSource = {
  name: string;
  url: string;
  checkedAt: string;
};

export type GiftCategory = {
  id: GiftCategoryId;
  label: string;
  description: string;
  icon: string;
};

export type GiftCatalogItem = {
  code: string;
  name: string;
  category: GiftCategoryId;
  categoryLabel: string;
  /** TikTok coin price. null when no public source confirms any price. */
  priceCoins: number | null;
  /** True only when at least two current public catalogues agree on the price. */
  verified: boolean;
  verificationStatus: GiftVerificationStatus;
  verificationNote: string | null;
  /** Human-readable names of the public catalogues checked for this gift. */
  sources: string[];
  /** Bundled Flutter asset path (mobile/assets/gifts/<code>.webp), or null. */
  icon: string | null;
  emoji: string;
  description: string;
  /** Full-screen live effect tier used by the Pulse live-room overlay. */
  animated: boolean;
};

export const GIFT_CATALOG_VERSION = '2026.12.27';
export const GIFT_CATALOG_CHECKED_AT = '2026-12-27';
export const GIFT_CATALOG_SOURCE_NOTE =
  'TikTok does not publish an official gift price list. Coin prices are cross-checked against the public catalogues below and can vary by region or change over time; the coin count shown in the TikTok app gift panel is always the final word.';

export const GIFT_SOURCES: Record<GiftSourceId, GiftSource> = {
  livecade: {
    name: 'Livecade',
    url: 'https://livecade.io/tiktok-gift-list',
    checkedAt: '2026-12-27',
  },
  getlikes: {
    name: 'GetLikes',
    url: 'https://getlikes.com/tiktok-coins-calculator/',
    checkedAt: '2026-11-16',
  },
  tokconnect: {
    name: 'TokConnect',
    url: 'https://tokconnect.com/gifts/',
    checkedAt: '2026-12-25',
  },
  scrollplay: {
    name: 'ScrollPlay',
    url: 'https://scrollplay.live/gifts',
    checkedAt: '2026-12-24',
  },
  tikplay: {
    name: 'TikPlay',
    url: 'https://tikplay.games/en/tiktok-gifts',
    checkedAt: '2026-12-27',
  },
  beetgames: {
    name: 'BeetGames',
    url: 'https://beetgames.com/tiktok-gifts/icons/',
    checkedAt: '2026-12-26',
  },
  revenuelab: {
    name: 'RevenueLab',
    url: 'https://www.revenuelab.fyi/tiktok-gift-prices',
    checkedAt: '2026-12-27',
  },
  whopaysinfluencers: {
    name: 'WhoPaysInfluencers',
    url: 'https://whopaysinfluencers.com/tiktok/gifts/',
    checkedAt: '2026-11-04',
  },
};

export const GIFT_CATEGORIES: GiftCategory[] = [
  {
    id: 'popular',
    label: 'Popular',
    description: 'The most-sent TikTok LIVE gifts, from 1-coin Roses to the TikTok Universe.',
    icon: 'local_fire_department',
  },
  {
    id: 'love',
    label: 'Love & hearts',
    description: 'Hearts, roses and wishes for someone special.',
    icon: 'favorite',
  },
  {
    id: 'animals',
    label: 'Animals',
    description: 'Cute creatures and giant full-screen animal animations.',
    icon: 'pets',
  },
  {
    id: 'fantasy',
    label: 'Fantasy & space',
    description: 'Dragons, phoenixes, galaxies and other big-screen spectacles.',
    icon: 'auto_awesome',
  },
  {
    id: 'luxury',
    label: 'Luxury',
    description: 'Cars, jets, yachts and other show-off gifts.',
    icon: 'diamond',
  },
  {
    id: 'fanclub',
    label: 'Fan Club',
    description: 'Fan Club votes that add Popular points for the host.',
    icon: 'volunteer_activism',
  },
];

type RawGift = {
  code: string;
  name: string;
  category: GiftCategoryId;
  priceCoins: number | null;
  verified: boolean;
  verificationStatus: GiftVerificationStatus;
  verificationNote?: string | null;
  sources: GiftSourceId[];
  icon: string | null;
  emoji: string;
  description: string;
};

const CATEGORY_LABELS = new Map(GIFT_CATEGORIES.map((category) => [category.id, category.label]));

// ---------------------------------------------------------------------------
// Catalogue data. Keep verified gifts sorted cheap -> expensive for review.
// ---------------------------------------------------------------------------

const RAW_GIFTS: RawGift[] = [
  // --- Popular -------------------------------------------------------------
  {
    code: 'rose',
    name: 'Rose',
    category: 'popular',
    priceCoins: 1,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/rose.webp',
    emoji: '🌹',
    description: "The classic single rose — TikTok LIVE's most-sent 1-coin gift.",
  },
  {
    code: 'tiktok',
    name: 'TikTok',
    category: 'popular',
    priceCoins: 1,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/tiktok.webp',
    emoji: '🎵',
    description: 'The TikTok note icon, a 1-coin staple of the gift panel.',
  },
  {
    code: 'heart_me',
    name: 'Heart Me',
    category: 'popular',
    priceCoins: 1,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/heart_me.webp',
    emoji: '❤️',
    description: 'A 1-coin heart that also joins the host’s Fan Club.',
  },
  {
    code: 'gg',
    name: 'GG',
    category: 'popular',
    priceCoins: 1,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/gg.webp',
    emoji: '🎮',
    description: 'A 1-coin “good game” cheer.',
  },
  {
    code: 'ice_cream_cone',
    name: 'Ice Cream Cone',
    category: 'popular',
    priceCoins: 1,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/ice_cream_cone.webp',
    emoji: '🍦',
    description: 'A sweet 1-coin ice cream cone.',
  },
  {
    code: 'finger_heart',
    name: 'Finger Heart',
    category: 'popular',
    priceCoins: 5,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/finger_heart.webp',
    emoji: '🫰',
    description: 'The finger-heart sign, a 5-coin favourite.',
  },
  {
    code: 'perfume',
    name: 'Perfume',
    category: 'popular',
    priceCoins: 20,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/perfume.webp',
    emoji: '🧴',
    description: 'A spritz of perfume for 20 coins.',
  },
  {
    code: 'doughnut',
    name: 'Doughnut',
    category: 'popular',
    priceCoins: 30,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/doughnut.webp',
    emoji: '🍩',
    description: 'A sprinkled doughnut for 30 coins.',
  },
  {
    code: 'confetti',
    name: 'Confetti',
    category: 'popular',
    priceCoins: 100,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/confetti.webp',
    emoji: '🎊',
    description: 'A burst of confetti to celebrate the moment.',
  },
  {
    code: 'sunglasses',
    name: 'Sunglasses',
    category: 'popular',
    priceCoins: 199,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/sunglasses.webp',
    emoji: '😎',
    description: 'Cool sunglasses for the host.',
  },
  {
    code: 'corgi',
    name: 'Corgi',
    category: 'popular',
    priceCoins: 299,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/corgi.webp',
    emoji: '🐶',
    description: 'A cheerful corgi puppy.',
  },
  {
    code: 'money_gun',
    name: 'Money Gun',
    category: 'popular',
    priceCoins: 500,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/money_gun.webp',
    emoji: '💸',
    description: 'A money gun that showers the stream.',
  },
  {
    code: 'galaxy',
    name: 'Galaxy',
    category: 'popular',
    priceCoins: 1000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/galaxy.webp',
    emoji: '🌌',
    description: 'A spinning 1,000-coin galaxy.',
  },
  {
    code: 'drama_queen',
    name: 'Drama Queen',
    category: 'popular',
    priceCoins: 5000,
    verified: false,
    verificationStatus: 'retired',
    verificationNote:
      '5,000 coins is widely reported by 2026 gift trackers, but Drama Queen is missing from current live catalogues (Livecade, TokConnect, ScrollPlay) and GetLikes marks it as retired from the current US gift panel. Its current price cannot be verified, so sending is disabled here until it is confirmed.',
    sources: ['revenuelab', 'whopaysinfluencers'],
    icon: null,
    emoji: '👑',
    description: 'Retired full-screen crown gift. Listed at 5,000 coins on older trackers — verify in-app before sending.',
  },
  {
    code: 'lion',
    name: 'Lion',
    category: 'popular',
    priceCoins: 29999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/lion.webp',
    emoji: '🦁',
    description: "A full-screen lion roar — one of TikTok LIVE's biggest standard gifts.",
  },
  {
    code: 'tiktok_universe',
    name: 'TikTok Universe',
    category: 'popular',
    priceCoins: 44999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/tiktok_universe.webp',
    emoji: '💫',
    description: "A full-screen universe animation — TikTok LIVE's top-priced regular gift. Not the same as TikTok Universe+ (34,999 coins).",
  },

  // --- Fan Club ------------------------------------------------------------
  {
    code: 'go_popular',
    name: 'Go Popular',
    category: 'fanclub',
    priceCoins: 1,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/go_popular.webp',
    emoji: '📈',
    description: 'A 1-coin Fan Club vote that adds Popular points for the host.',
  },
  {
    code: 'super_popular',
    name: 'Super Popular',
    category: 'fanclub',
    priceCoins: 9,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/super_popular.webp',
    emoji: '🌟',
    description: 'A 9-coin Fan Club vote that adds extra Popular points.',
  },

  // --- Love & hearts -------------------------------------------------------
  {
    code: 'rosa',
    name: 'Rosa',
    category: 'love',
    priceCoins: 10,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/rosa.webp',
    emoji: '🌹',
    description: 'A single Rosa bloom for 10 coins.',
  },
  {
    code: 'paper_crane',
    name: 'Paper Crane',
    category: 'love',
    priceCoins: 99,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/paper_crane.webp',
    emoji: '🕊️',
    description: 'A folded paper crane wish.',
  },
  {
    code: 'hand_heart',
    name: 'Hand Heart',
    category: 'love',
    priceCoins: 100,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/hand_heart.webp',
    emoji: '🫶',
    description: 'Hands forming a heart. Some lists call it “Hand Hearts”.',
  },
  {
    code: 'love_balloon',
    name: 'Love Balloon',
    category: 'love',
    priceCoins: 500,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'scrollplay', 'beetgames'],
    icon: 'assets/gifts/love_balloon.webp',
    emoji: '🎈',
    description: 'A balloon of love hearts.',
  },

  // --- Animals -------------------------------------------------------------
  {
    code: 'swan',
    name: 'Swan',
    category: 'animals',
    priceCoins: 699,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/swan.webp',
    emoji: '🦢',
    description: 'Elegant swans gliding across the screen.',
  },
  {
    code: 'whale_diving',
    name: 'Whale Diving',
    category: 'animals',
    priceCoins: 2150,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/whale_diving.webp',
    emoji: '🐋',
    description: 'A whale diving through the stream.',
  },
  {
    code: 'leon_the_kitten',
    name: 'Leon the Kitten',
    category: 'animals',
    priceCoins: 4888,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/leon_the_kitten.webp',
    emoji: '🐱',
    description: 'Leon the kitten pounces into the stream.',
  },
  {
    code: 'leopard',
    name: 'Leopard',
    category: 'animals',
    priceCoins: 15000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/leopard.webp',
    emoji: '🐆',
    description: 'A leopard leaps across the screen.',
  },
  {
    code: 'gorilla',
    name: 'Gorilla',
    category: 'animals',
    priceCoins: 30000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'scrollplay', 'tikplay', 'beetgames'],
    icon: 'assets/gifts/gorilla.webp',
    emoji: '🦍',
    description: 'A giant gorilla takes over the stream.',
  },
  {
    code: 'sam_the_whale',
    name: 'Sam the Whale',
    category: 'animals',
    priceCoins: 30000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/sam_the_whale.webp',
    emoji: '🐳',
    description: 'Sam the Whale makes a splash.',
  },
  {
    code: 'leon_and_lion',
    name: 'Leon and Lion',
    category: 'animals',
    priceCoins: 34000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/leon_and_lion.webp',
    emoji: '🦁',
    description: 'Leon the cub and the adult lion together. Different from Lion (29,999 coins).',
  },
  {
    code: 'baby_lion',
    name: 'Baby Lion',
    category: 'animals',
    priceCoins: null,
    verified: false,
    verificationStatus: 'unlisted',
    verificationNote:
      'Baby Lion does not appear in any current public TikTok LIVE gift catalogue checked (Livecade, TokConnect, ScrollPlay, GetLikes, TikPlay, BeetGames, RevenueLab). Only unverified social posts mention the name, so neither its coin price nor an official icon could be confirmed. No price is shown and sending is disabled.',
    sources: [],
    icon: null,
    emoji: '🦁',
    description: 'Reported lion-themed gift. No public catalogue confirms its price or icon — unverified.',
  },

  // --- Fantasy & space -----------------------------------------------------
  {
    code: 'rocket',
    name: 'Rocket',
    category: 'fantasy',
    priceCoins: 5,
    verified: false,
    verificationStatus: 'conflicting',
    verificationNote:
      'Sources disagree: current live catalogues (Livecade, TikPlay, ScrollPlay, BeetGames) list a 5-coin Rocket, while other trackers list 15,000- or 20,000-coin Rockets, likely a different gift or region. 5 coins is shown only as an unconfirmed reference, and sending is disabled until the price is verified.',
    sources: ['livecade', 'tikplay', 'scrollplay', 'whopaysinfluencers'],
    icon: 'assets/gifts/rocket.webp',
    emoji: '🚀',
    description: 'Live catalogues list a 5-coin Rocket; other trackers list much larger Rockets. Unverified.',
  },
  {
    code: 'meteor_shower',
    name: 'Meteor Shower',
    category: 'fantasy',
    priceCoins: 3000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/meteor_shower.webp',
    emoji: '☄️',
    description: 'A meteor shower streaks across the screen.',
  },
  {
    code: 'future_city',
    name: 'Future City',
    category: 'fantasy',
    priceCoins: 6000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/future_city.webp',
    emoji: '🏙️',
    description: 'A futuristic city rises over the stream.',
  },
  {
    code: 'interstellar',
    name: 'Interstellar',
    category: 'fantasy',
    priceCoins: 10000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/interstellar.webp',
    emoji: '🌠',
    description: 'An interstellar flight for 10,000 coins.',
  },
  {
    code: 'falcon',
    name: 'Falcon',
    category: 'fantasy',
    priceCoins: 10999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/falcon.webp',
    emoji: '🦅',
    description: 'A falcon swoops across the screen.',
  },
  {
    code: 'rosa_nebula',
    name: 'Rosa Nebula',
    category: 'fantasy',
    priceCoins: 15000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/rosa_nebula.webp',
    emoji: '🌺',
    description: 'A rose-shaped nebula in space. Different from Rosa (10 coins).',
  },
  {
    code: 'castle_fantasy',
    name: 'Castle Fantasy',
    category: 'fantasy',
    priceCoins: 20000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/castle_fantasy.webp',
    emoji: '🏰',
    description: 'A fantasy castle appears for 20,000 coins.',
  },
  {
    code: 'phoenix',
    name: 'Phoenix',
    category: 'fantasy',
    priceCoins: 25999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/phoenix.webp',
    emoji: '🔥',
    description: 'A phoenix rises in flames. Different from Fire Phoenix (41,999 coins).',
  },
  {
    code: 'dragon_flame',
    name: 'Dragon Flame',
    category: 'fantasy',
    priceCoins: 26999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/dragon_flame.webp',
    emoji: '🐉',
    description: 'A dragon breathes flame across the screen.',
  },
  {
    code: 'tiktok_universe_plus',
    name: 'TikTok Universe+',
    category: 'fantasy',
    priceCoins: 34999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/tiktok_universe_plus.webp',
    emoji: '💫',
    description: 'The 34,999-coin Universe+ animation — a different gift from TikTok Universe (44,999 coins).',
  },
  {
    code: 'tiktok_stars',
    name: 'TikTok Stars',
    category: 'fantasy',
    priceCoins: 39999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/tiktok_stars.webp',
    emoji: '🌟',
    description: 'A 39,999-coin star-filled TikTok spectacle.',
  },
  {
    code: 'thunder_falcon',
    name: 'Thunder Falcon',
    category: 'fantasy',
    priceCoins: 39999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/thunder_falcon.webp',
    emoji: '🦅',
    description: 'A thunder falcon strikes for 39,999 coins.',
  },
  {
    code: 'fire_phoenix',
    name: 'Fire Phoenix',
    category: 'fantasy',
    priceCoins: 41999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/fire_phoenix.webp',
    emoji: '🔥',
    description: 'A blazing fire phoenix for 41,999 coins.',
  },
  {
    code: 'pegasus',
    name: 'Pegasus',
    category: 'fantasy',
    priceCoins: 42999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/pegasus.webp',
    emoji: '🦄',
    description: 'A winged pegasus flies across the stream.',
  },
  {
    code: 'tiktok_wonderland',
    name: 'TikTok Wonderland',
    category: 'fantasy',
    priceCoins: 44999,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/tiktok_wonderland.webp',
    emoji: '🎠',
    description: 'A 44,999-coin wonderland spectacle.',
  },

  // --- Luxury --------------------------------------------------------------
  {
    code: 'little_crown',
    name: 'Little Crown',
    category: 'luxury',
    priceCoins: 99,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/little_crown.webp',
    emoji: '👑',
    description: 'A small crown for 99 coins.',
  },
  {
    code: 'train',
    name: 'Train',
    category: 'luxury',
    priceCoins: 899,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/train.webp',
    emoji: '🚂',
    description: 'A train rolls across the stream.',
  },
  {
    code: 'disco_ball',
    name: 'Disco ball',
    category: 'luxury',
    priceCoins: 1000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'scrollplay', 'tikplay', 'beetgames'],
    icon: 'assets/gifts/disco_ball.webp',
    emoji: '🪩',
    description: 'A sparkling disco ball for 1,000 coins.',
  },
  {
    code: 'motorcycle',
    name: 'Motorcycle',
    category: 'luxury',
    priceCoins: 2988,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'tokconnect'],
    icon: 'assets/gifts/motorcycle.webp',
    emoji: '🏍️',
    description: 'A motorcycle rides across the screen.',
  },
  {
    code: 'private_jet',
    name: 'Private Jet',
    category: 'luxury',
    priceCoins: 4888,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/private_jet.webp',
    emoji: '✈️',
    description: 'A private jet for 4,888 coins.',
  },
  {
    code: 'flying_jets',
    name: 'Flying Jets',
    category: 'luxury',
    priceCoins: 5000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/flying_jets.webp',
    emoji: '🛩️',
    description: 'Jets fly over the stream.',
  },
  {
    code: 'sports_car',
    name: 'Sports Car',
    category: 'luxury',
    priceCoins: 7000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'getlikes', 'tokconnect'],
    icon: 'assets/gifts/sports_car.webp',
    emoji: '🏎️',
    description: 'A 7,000-coin sports car. A second Sports Car gift exists at 4,999 coins in some regions.',
  },
  {
    code: 'diamond_flight',
    name: 'Diamond flight',
    category: 'luxury',
    priceCoins: 18000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'scrollplay', 'beetgames'],
    icon: 'assets/gifts/diamond_flight.webp',
    emoji: '💎',
    description: 'A diamond-studded flight for 18,000 coins.',
  },
  {
    code: 'yacht',
    name: 'Yacht',
    category: 'luxury',
    priceCoins: 20000,
    verified: true,
    verificationStatus: 'verified',
    sources: ['livecade', 'scrollplay', 'beetgames'],
    icon: 'assets/gifts/yacht.webp',
    emoji: '🛥️',
    description: 'A luxury yacht sails across the stream.',
  },
];

// ---------------------------------------------------------------------------
// Derived, validated, sorted exports
// ---------------------------------------------------------------------------

function sourceNames(ids: GiftSourceId[]): string[] {
  return ids.map((id) => GIFT_SOURCES[id].name);
}

export const GIFT_CATALOG: GiftCatalogItem[] = RAW_GIFTS.map((gift) => ({
  code: gift.code,
  name: gift.name,
  category: gift.category,
  categoryLabel: CATEGORY_LABELS.get(gift.category) ?? gift.category,
  priceCoins: gift.priceCoins,
  verified: gift.verified,
  verificationStatus: gift.verificationStatus,
  verificationNote: gift.verificationNote ?? null,
  sources: sourceNames(gift.sources),
  icon: gift.icon,
  emoji: gift.emoji,
  description: gift.description,
  animated: gift.priceCoins !== null && gift.priceCoins >= 100,
}))
  // Verified gifts first, cheapest -> most expensive; unverified gifts follow
  // (unconfirmed prices never get mixed into the verified price ordering).
  .sort((a, b) => {
    if (a.verified !== b.verified) return a.verified ? -1 : 1;
    const aPrice = a.priceCoins ?? Number.POSITIVE_INFINITY;
    const bPrice = b.priceCoins ?? Number.POSITIVE_INFINITY;
    if (aPrice !== bPrice) return aPrice - bPrice;
    return a.name.localeCompare(b.name);
  });

export const GIFT_BY_CODE = new Map(GIFT_CATALOG.map((gift) => [gift.code, gift]));

export const GIFT_LIMITS = { defaultTake: 30, maxTake: 50 };

/** Public reference list returned with the catalogue for auditability. */
export const GIFT_CATALOG_REFERENCES = Object.entries(GIFT_SOURCES).map(([id, source]) => ({
  id,
  name: source.name,
  url: source.url,
  checkedAt: source.checkedAt,
}));
