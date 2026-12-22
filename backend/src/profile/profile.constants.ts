export const RELATIONSHIP_STATUSES = [
  'Single',
  'Dating',
  'In a Relationship',
  'Engaged',
  'Married',
  'Prefer Not to Say',
] as const;

export const RELATIONSHIP_INTENTS = [
  'Looking for Love',
  'Looking for Friendship',
  'Looking for a Serious Relationship',
  'Looking for Marriage',
  'Not Looking for a Relationship',
] as const;

export const GENDERS = ['Woman', 'Man', 'Non-binary'] as const;

export const GALLERY_VISIBILITIES = [
  { value: 'PUBLIC', label: 'Everyone', description: 'Anyone who views your profile can see your gallery.' },
  { value: 'FOLLOWERS', label: 'My followers', description: 'Only people who follow you can see your gallery.' },
  { value: 'PRIVATE', label: 'Only me', description: 'Your gallery is hidden from everyone else.' },
] as const;

export const GALLERY_LIMITS = {
  maxItems: 12,
  photoMaxBytes: 5 * 1024 * 1024,
  videoMaxBytes: 12 * 1024 * 1024,
  maxPhotoMb: 5,
  maxVideoMb: 12,
};

export const PROFILE_INTERESTS = [
  'Art',
  'Coffee',
  'Dancing',
  'Fashion',
  'Fitness',
  'Food',
  'Gaming',
  'Movies',
  'Music',
  'Photography',
  'Reading',
  'Sports',
  'Travel',
];

export const COUNTRIES = [
  { code: 'US', name: 'United States' },
  { code: 'GB', name: 'United Kingdom' },
  { code: 'CA', name: 'Canada' },
  { code: 'AU', name: 'Australia' },
  { code: 'NG', name: 'Nigeria' },
  { code: 'GH', name: 'Ghana' },
  { code: 'ZA', name: 'South Africa' },
  { code: 'KE', name: 'Kenya' },
  { code: 'FR', name: 'France' },
  { code: 'DE', name: 'Germany' },
];

export const CITIES_BY_COUNTRY: Record<string, string[]> = {
  US: ['New York', 'Austin', 'Seattle'],
  GB: ['London', 'Manchester', 'Bristol'],
  CA: ['Toronto', 'Vancouver', 'Montreal'],
  AU: ['Sydney', 'Melbourne', 'Brisbane'],
  NG: ['Lagos', 'Abuja', 'Port Harcourt'],
  GH: ['Accra', 'Kumasi'],
  ZA: ['Cape Town', 'Johannesburg', 'Durban'],
  KE: ['Nairobi', 'Mombasa'],
  FR: ['Paris', 'Lyon', 'Marseille'],
  DE: ['Berlin', 'Munich', 'Hamburg'],
};

export const PROFILE_TEXT_LIMITS = {
  maxDisplayName: 60,
  maxBiography: 500,
  maxInterests: 10,
  maxInterestLength: 30,
  maxCityLength: 60,
  minUsername: 3,
  maxUsername: 24,
  minAge: 18,
  maxAge: 100,
};
