export const MESSAGE_TYPES = ['TEXT', 'IMAGE', 'VIDEO', 'AUDIO', 'FILE', 'STICKER', 'GIFT'] as const;

export const MESSAGE_TYPE_LABELS: Record<string, string> = {
  TEXT: 'Text',
  IMAGE: 'Photo',
  VIDEO: 'Video',
  AUDIO: 'Voice message',
  FILE: 'File',
  STICKER: 'Sticker',
  GIFT: 'Gift',
};

export const CHAT_LIMITS = {
  maxTextLength: 4000,
  maxImageBytes: 5 * 1024 * 1024,
  maxImageMb: 5,
  maxVideoBytes: 12 * 1024 * 1024,
  maxVideoMb: 12,
  maxAudioBytes: 8 * 1024 * 1024,
  maxAudioMb: 8,
  maxAudioMs: 5 * 60 * 1000,
  maxFileBytes: 10 * 1024 * 1024,
  maxFileMb: 10,
  maxFileNameLength: 120,
  maxMessages: 500,
  maxSearchResults: 50,
  maxReportDetails: 500,
  maxReportDetailsLength: 500,
  maxSearchLength: 100,
  newMessageWindowMs: 24 * 60 * 60 * 1000,
};

export const REACTION_EMOJIS = ['❤️', '😂', '😮', '😢', '😡', '👍', '🔥', '👏', '🥰', '💯'];

export const REPORT_REASONS = [
  'Harassment or bullying',
  'Spam',
  'Scam or fraud',
  'Inappropriate content',
  'Impersonation',
  'Other',
];

export interface Sticker {
  id: string;
  emoji: string;
  label: string;
  packId: string;
}

export interface StickerPack {
  id: string;
  name: string;
  stickers: Sticker[];
}

const CLASSIC_STICKERS: Array<Omit<Sticker, 'packId'>> = [
  { id: 'pulse-wave', emoji: '👋', label: 'Hello' },
  { id: 'pulse-smile', emoji: '😊', label: 'Smile' },
  { id: 'pulse-heart', emoji: '❤️', label: 'Love' },
  { id: 'pulse-laugh', emoji: '😂', label: 'LOL' },
  { id: 'pulse-cool', emoji: '😎', label: 'Cool' },
  { id: 'pulse-party', emoji: '🥳', label: 'Party' },
  { id: 'pulse-nice', emoji: '👍', label: 'Nice' },
  { id: 'pulse-sad', emoji: '😢', label: 'Sad' },
];

const MOOD_STICKERS: Array<Omit<Sticker, 'packId'>> = [
  { id: 'pulse-fire', emoji: '🔥', label: 'Fire' },
  { id: 'pulse-star', emoji: '⭐', label: 'Star' },
  { id: 'pulse-coffee', emoji: '☕', label: 'Coffee' },
  { id: 'pulse-vibes', emoji: '🎧', label: 'Vibes' },
  { id: 'pulse-rocket', emoji: '🚀', label: "Let's go" },
  { id: 'pulse-sleepy', emoji: '😴', label: 'Sleepy' },
  { id: 'pulse-hmm', emoji: '🤔', label: 'Hmm' },
  { id: 'pulse-bloom', emoji: '🌸', label: 'Bloom' },
];

export const STICKER_PACKS: StickerPack[] = [
  {
    id: 'pulse-classic',
    name: 'Pulse Classics',
    stickers: CLASSIC_STICKERS.map((sticker) => ({ ...sticker, packId: 'pulse-classic' })),
  },
  {
    id: 'pulse-mood',
    name: 'Pulse Mood',
    stickers: MOOD_STICKERS.map((sticker) => ({ ...sticker, packId: 'pulse-mood' })),
  },
];

export const STICKERS: Sticker[] = STICKER_PACKS.flatMap((pack) => pack.stickers);

export function findSticker(id: string | null | undefined): Sticker | null {
  if (!id) return null;
  return STICKERS.find((sticker) => sticker.id === id) ?? null;
}
