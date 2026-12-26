export type GiftCategoryId =
  | 'flowers'
  | 'hearts'
  | 'romantic'
  | 'luxury'
  | 'animated'
  | 'special';

export type GiftCatalogItem = {
  code: string;
  name: string;
  category: GiftCategoryId;
  categoryLabel: string;
  emoji: string;
  priceCoins: number;
  animated: boolean;
  description: string;
};

export const GIFT_CATEGORIES: Array<{
  id: GiftCategoryId;
  label: string;
  description: string;
  icon: string;
}> = [
  { id: 'flowers', label: 'Flowers', description: 'Fresh blooms for a warm first impression.', icon: 'local_florist' },
  { id: 'hearts', label: 'Hearts', description: 'Simple, sweet ways to show you care.', icon: 'favorite' },
  { id: 'romantic', label: 'Romantic gifts', description: 'Classic gifts for a romantic moment.', icon: 'volunteer_activism' },
  { id: 'luxury', label: 'Luxury gifts', description: 'Big gestures that really stand out.', icon: 'diamond' },
  { id: 'animated', label: 'Animated gifts', description: 'Lively gifts with extra sparkle.', icon: 'auto_awesome' },
  { id: 'special', label: 'Special occasion gifts', description: 'Celebrate milestones and special days.', icon: 'celebration' },
];

export const GIFT_CATALOG: GiftCatalogItem[] = [
  { code: 'rose', name: 'Rose', category: 'flowers', categoryLabel: 'Flowers', emoji: '🌹', priceCoins: 10, animated: false, description: 'A classic red rose.' },
  { code: 'bouquet', name: 'Bouquet', category: 'flowers', categoryLabel: 'Flowers', emoji: '💐', priceCoins: 25, animated: false, description: 'A bright bouquet of flowers.' },
  { code: 'tulips', name: 'Tulips', category: 'flowers', categoryLabel: 'Flowers', emoji: '🌷', priceCoins: 15, animated: false, description: 'Soft tulips with a gentle touch.' },
  { code: 'sunflower', name: 'Sunflower', category: 'flowers', categoryLabel: 'Flowers', emoji: '🌻', priceCoins: 20, animated: false, description: 'A sunny, cheerful pick.' },
  { code: 'heart', name: 'Heart', category: 'hearts', categoryLabel: 'Hearts', emoji: '❤️', priceCoins: 5, animated: false, description: 'A simple heart.' },
  { code: 'sparkling_heart', name: 'Sparkling Heart', category: 'hearts', categoryLabel: 'Hearts', emoji: '💖', priceCoins: 20, animated: false, description: 'A heart with extra sparkle.' },
  { code: 'heart_box', name: 'Heart Box', category: 'hearts', categoryLabel: 'Hearts', emoji: '💝', priceCoins: 35, animated: false, description: 'A wrapped heart-shaped gift.' },
  { code: 'two_hearts', name: 'Two Hearts', category: 'hearts', categoryLabel: 'Hearts', emoji: '💕', priceCoins: 15, animated: false, description: 'Two hearts, one message.' },
  { code: 'love_letter', name: 'Love Letter', category: 'romantic', categoryLabel: 'Romantic gifts', emoji: '💌', priceCoins: 15, animated: false, description: 'A sweet note from the heart.' },
  { code: 'teddy_bear', name: 'Teddy Bear', category: 'romantic', categoryLabel: 'Romantic gifts', emoji: '🧸', priceCoins: 40, animated: false, description: 'A cuddly teddy bear.' },
  { code: 'chocolate', name: 'Chocolate', category: 'romantic', categoryLabel: 'Romantic gifts', emoji: '🍫', priceCoins: 30, animated: false, description: 'A box of chocolate treats.' },
  { code: 'kiss', name: 'Kiss', category: 'romantic', categoryLabel: 'Romantic gifts', emoji: '💋', priceCoins: 25, animated: false, description: 'A playful romantic gesture.' },
  { code: 'diamond', name: 'Diamond', category: 'luxury', categoryLabel: 'Luxury gifts', emoji: '💎', priceCoins: 200, animated: false, description: 'A dazzling diamond.' },
  { code: 'crown', name: 'Crown', category: 'luxury', categoryLabel: 'Luxury gifts', emoji: '👑', priceCoins: 350, animated: false, description: 'A royal crown.' },
  { code: 'sports_car', name: 'Sports Car', category: 'luxury', categoryLabel: 'Luxury gifts', emoji: '🏎️', priceCoins: 500, animated: false, description: 'A luxury sports car.' },
  { code: 'ring', name: 'Ring', category: 'luxury', categoryLabel: 'Luxury gifts', emoji: '💍', priceCoins: 250, animated: false, description: 'A stunning ring.' },
  { code: 'fireworks', name: 'Fireworks', category: 'animated', categoryLabel: 'Animated gifts', emoji: '🎆', priceCoins: 60, animated: true, description: 'A burst of celebration.' },
  { code: 'shooting_star', name: 'Shooting Star', category: 'animated', categoryLabel: 'Animated gifts', emoji: '🌠', priceCoins: 80, animated: true, description: 'A wish on a shooting star.' },
  { code: 'party_popper', name: 'Party Popper', category: 'animated', categoryLabel: 'Animated gifts', emoji: '🎉', priceCoins: 45, animated: true, description: 'A pop of confetti and fun.' },
  { code: 'sparkles', name: 'Sparkles', category: 'animated', categoryLabel: 'Animated gifts', emoji: '✨', priceCoins: 35, animated: true, description: 'A shower of sparkles.' },
  { code: 'birthday_cake', name: 'Birthday Cake', category: 'special', categoryLabel: 'Special occasion gifts', emoji: '🎂', priceCoins: 50, animated: false, description: 'Make their birthday sweeter.' },
  { code: 'balloon', name: 'Celebration Balloon', category: 'special', categoryLabel: 'Special occasion gifts', emoji: '🎈', priceCoins: 25, animated: false, description: 'A balloon for the moment.' },
  { code: 'gift_box', name: 'Gift Box', category: 'special', categoryLabel: 'Special occasion gifts', emoji: '🎁', priceCoins: 70, animated: false, description: 'A wrapped surprise.' },
  { code: 'trophy', name: 'Trophy', category: 'special', categoryLabel: 'Special occasion gifts', emoji: '🏆', priceCoins: 90, animated: false, description: 'Celebrate a big win.' },
];

export const GIFT_BY_CODE = new Map(GIFT_CATALOG.map((gift) => [gift.code, gift]));

export const GIFT_LIMITS = { defaultTake: 30, maxTake: 50 };
