export interface LanguageOption {
  code: string;
  label: string;
  nativeLabel: string;
}

/** Languages Pulse can detect and translate between (Page 23). */
export const LANGUAGES: LanguageOption[] = [
  { code: 'en', label: 'English', nativeLabel: 'English' },
  { code: 'es', label: 'Spanish', nativeLabel: 'Español' },
  { code: 'fr', label: 'French', nativeLabel: 'Français' },
  { code: 'de', label: 'German', nativeLabel: 'Deutsch' },
  { code: 'pt', label: 'Portuguese', nativeLabel: 'Português' },
  { code: 'it', label: 'Italian', nativeLabel: 'Italiano' },
  { code: 'nl', label: 'Dutch', nativeLabel: 'Nederlands' },
  { code: 'ru', label: 'Russian', nativeLabel: 'Русский' },
  { code: 'uk', label: 'Ukrainian', nativeLabel: 'Українська' },
  { code: 'pl', label: 'Polish', nativeLabel: 'Polski' },
  { code: 'tr', label: 'Turkish', nativeLabel: 'Türkçe' },
  { code: 'id', label: 'Indonesian', nativeLabel: 'Bahasa Indonesia' },
  { code: 'vi', label: 'Vietnamese', nativeLabel: 'Tiếng Việt' },
  { code: 'th', label: 'Thai', nativeLabel: 'ไทย' },
  { code: 'ja', label: 'Japanese', nativeLabel: '日本語' },
  { code: 'ko', label: 'Korean', nativeLabel: '한국어' },
  { code: 'zh', label: 'Chinese', nativeLabel: '中文' },
  { code: 'ar', label: 'Arabic', nativeLabel: 'العربية' },
  { code: 'hi', label: 'Hindi', nativeLabel: 'हिन्दी' },
  { code: 'he', label: 'Hebrew', nativeLabel: 'עברית' },
  { code: 'sv', label: 'Swedish', nativeLabel: 'Svenska' },
  { code: 'ro', label: 'Romanian', nativeLabel: 'Română' },
  { code: 'el', label: 'Greek', nativeLabel: 'Ελληνικά' },
  { code: 'fa', label: 'Persian', nativeLabel: 'فارسی' },
  { code: 'bn', label: 'Bengali', nativeLabel: 'বাংলা' },
  { code: 'sw', label: 'Swahili', nativeLabel: 'Kiswahili' },
];

const LANGUAGE_ALIASES: Record<string, string> = {
  english: 'en',
  spanish: 'es',
  espanol: 'es',
  español: 'es',
  french: 'fr',
  francais: 'fr',
  français: 'fr',
  german: 'de',
  deutsch: 'de',
  portuguese: 'pt',
  portugues: 'pt',
  português: 'pt',
  italian: 'it',
  italiano: 'it',
  dutch: 'nl',
  nederlands: 'nl',
  russian: 'ru',
  ukrainian: 'uk',
  polish: 'pl',
  turkish: 'tr',
  indonesian: 'id',
  'bahasa indonesia': 'id',
  vietnamese: 'vi',
  thai: 'th',
  japanese: 'ja',
  korean: 'ko',
  chinese: 'zh',
  mandarin: 'zh',
  cantonese: 'zh',
  arabic: 'ar',
  hindi: 'hi',
  hebrew: 'he',
  swedish: 'sv',
  romanian: 'ro',
  greek: 'el',
  persian: 'fa',
  farsi: 'fa',
  bengali: 'bn',
  bangla: 'bn',
  swahili: 'sw',
  filipino: 'tl',
  tagalog: 'tl',
};

/**
 * Maps user-supplied language values (codes like `es`, names like `Spanish`,
 * legacy onboarding names like `English`, or locales like `es-MX`) to a
 * supported language code. Returns null when the value is not supported.
 */
export function normalizeLanguage(input: unknown): string | null {
  if (typeof input !== 'string') return null;
  const value = input.trim().toLowerCase();
  if (!value) return null;
  const base = value.split(/[-_]/)[0];
  if (LANGUAGES.some((language) => language.code === base)) return base;
  const alias = LANGUAGE_ALIASES[value] ?? LANGUAGE_ALIASES[base];
  if (alias && LANGUAGES.some((language) => language.code === alias)) return alias;
  return null;
}

export function languageLabel(code: string | null | undefined): string {
  const language = LANGUAGES.find((item) => item.code === code);
  return language?.label ?? 'Unknown';
}
