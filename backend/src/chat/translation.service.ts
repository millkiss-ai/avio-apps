import { Injectable, Logger } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { languageLabel, normalizeLanguage } from './languages';

export interface TranslationResult {
  text: string;
  provider: string;
  detectedLanguage?: string | null;
}

export interface MessageTranslationResult {
  language: string;
  text: string;
  provider: string;
  /** True when the provider returned the original text unchanged. */
  unchanged?: boolean;
}

const TIMEOUT_MS = Number(process.env.TRANSLATION_TIMEOUT_MS ?? 6000);
const MAX_MEMORY_CACHE = 500;

// ---------------------------------------------------------------------------
// Offline phrasebook fallback
// ---------------------------------------------------------------------------
// Used when no network translation provider is reachable (or when network
// translation is disabled). It only covers common chat phrases; anything else
// returns null so callers can honestly report "translation unavailable".

type PhraseRow = Partial<Record<string, string>>;

const PHRASES: PhraseRow[] = [
  {
    en: 'Hello', es: 'Hola', fr: 'Bonjour', de: 'Hallo', pt: 'Olá', it: 'Ciao', nl: 'Hallo',
    ru: 'Привет', uk: 'Привіт', pl: 'Cześć', tr: 'Merhaba', id: 'Halo', vi: 'Xin chào',
    th: 'สวัสดี', ja: 'こんにちは', ko: '안녕하세요', zh: '你好', ar: 'مرحبا', hi: 'नमस्ते',
    he: 'שלום', sv: 'Hej', ro: 'Salut', el: 'Γεια σου', fa: 'سلام', bn: 'হ্যালো', sw: 'Habari',
  },
  {
    en: 'Hi', es: 'Hola', fr: 'Salut', de: 'Hi', pt: 'Oi', it: 'Ciao', nl: 'Hoi', ru: 'Привет',
    uk: 'Привіт', pl: 'Hej', tr: 'Selam', id: 'Hai', vi: 'Chào', ja: 'やあ', ko: '안녕', zh: '嗨',
    ar: 'أهلا', hi: 'नमस्ते', sv: 'Hej', ro: 'Bună', el: 'Γεια', sw: 'Jambo',
  },
  {
    en: 'How are you?', es: '¿Cómo estás?', fr: 'Comment ça va ?', de: "Wie geht's?",
    pt: 'Como você está?', it: 'Come stai?', nl: 'Hoe gaat het?', ru: 'Как дела?', uk: 'Як справи?',
    pl: 'Jak się masz?', tr: 'Nasılsın?', id: 'Apa kabar?', vi: 'Bạn khỏe không?',
    th: 'สบายดีไหม', ja: '元気ですか？', ko: '잘 지내세요?', zh: '你好吗？', ar: 'كيف حالك؟',
    hi: 'आप कैसे हैं?', sv: 'Hur mår du?', ro: 'Ce faci?', el: 'Τι κάνεις;', sw: 'Habari yako?',
  },
  {
    en: 'Thank you', es: 'Gracias', fr: 'Merci', de: 'Danke', pt: 'Obrigado', it: 'Grazie',
    nl: 'Bedankt', ru: 'Спасибо', uk: 'Дякую', pl: 'Dziękuję', tr: 'Teşekkürler', id: 'Terima kasih',
    vi: 'Cảm ơn', th: 'ขอบคุณ', ja: 'ありがとう', ko: '감사합니다', zh: '谢谢', ar: 'شكرا',
    hi: 'धन्यवाद', he: 'תודה', sv: 'Tack', ro: 'Mulțumesc', el: 'Ευχαριστώ', fa: 'متشکرم',
    bn: 'ধন্যবাদ', sw: 'Asante',
  },
  {
    en: 'You are welcome', es: 'De nada', fr: 'De rien', de: 'Bitte schön', pt: 'De nada',
    it: 'Prego', nl: 'Graag gedaan', ru: 'Пожалуйста', uk: 'Будь ласка', pl: 'Proszę',
    tr: 'Rica ederim', id: 'Sama-sama', vi: 'Không có gì', ja: 'どういたしまして', ko: '천만에요',
    zh: '不客气', ar: 'عفوا', hi: 'आपका स्वागत है', sv: 'Varsågod', ro: 'Cu plăcere',
    el: 'Παρακαλώ', sw: 'Karibu',
  },
  {
    en: 'Good morning', es: 'Buenos días', fr: 'Bonjour', de: 'Guten Morgen', pt: 'Bom dia',
    it: 'Buongiorno', nl: 'Goedemorgen', ru: 'Доброе утро', uk: 'Доброго ранку', pl: 'Dzień dobry',
    tr: 'Günaydın', id: 'Selamat pagi', vi: 'Chào buổi sáng', ja: 'おはよう', ko: '좋은 아침',
    zh: '早上好', ar: 'صباح الخير', hi: 'सुप्रभात', sv: 'God morgon', ro: 'Bună dimineața',
    el: 'Καλημέρα', sw: 'Habari za asubuhi',
  },
  {
    en: 'Good night', es: 'Buenas noches', fr: 'Bonne nuit', de: 'Gute Nacht', pt: 'Boa noite',
    it: 'Buonanotte', nl: 'Goedenacht', ru: 'Спокойной ночи', uk: 'На добраніч', pl: 'Dobranoc',
    tr: 'İyi geceler', id: 'Selamat malam', vi: 'Chúc ngủ ngon', ja: 'おやすみ', ko: '잘 자요',
    zh: '晚安', ar: 'تصبح على خير', hi: 'शुभ रात्रि', sv: 'God natt', ro: 'Noapte bună',
    el: 'Καληνύχτα', sw: 'Usiku mwema',
  },
  {
    en: 'Nice to meet you', es: 'Mucho gusto', fr: 'Enchanté', de: 'Freut mich', pt: 'Prazer em conhecer',
    it: 'Piacere', nl: 'Leuk je te ontmoeten', ru: 'Приятно познакомиться', uk: 'Приємно познайомитися',
    pl: 'Miło cię poznać', tr: 'Tanıştığıma memnun oldum', id: 'Senang bertemu denganmu',
    vi: 'Rất vui được gặp bạn', ja: 'はじめまして', ko: '만나서 반가워요', zh: '很高兴认识你',
    ar: 'سعيد بلقائك', hi: 'आपसे मिलकर खुशी हुई', sv: 'Trevligt att träffas', ro: 'Îmi pare bine',
    el: 'Χάρηκα', sw: 'Nimefurahi kukutana nawe',
  },
  {
    en: 'How much is this?', es: '¿Cuánto cuesta esto?', fr: 'Combien ça coûte ?', de: 'Was kostet das?',
    pt: 'Quanto custa isso?', it: 'Quanto costa questo?', nl: 'Hoeveel kost dit?', ru: 'Сколько это стоит?',
    tr: 'Bu ne kadar?', id: 'Berapa harganya?', vi: 'Cái này bao nhiêu tiền?', ja: 'これはいくらですか？',
    ko: '이거 얼마예요?', zh: '这个多少钱？', ar: 'كم سعر هذا؟', hi: 'यह कितने का है?', sw: 'Hii ni bei gani?',
  },
  {
    en: 'Where are you from?', es: '¿De dónde eres?', fr: 'Tu viens d’où ?', de: 'Woher kommst du?',
    pt: 'De onde você é?', it: 'Di dove sei?', nl: 'Waar kom je vandaan?', ru: 'Откуда ты?',
    tr: 'Nerelisin?', id: 'Kamu dari mana?', vi: 'Bạn đến từ đâu?', ja: 'どこから来ましたか？',
    ko: '어디에서 왔어요?', zh: '你来自哪里？', ar: 'من أين أنت؟', hi: 'आप कहाँ से हैं?', sw: 'Unatoka wapi?',
  },
  {
    en: 'What is your name?', es: '¿Cómo te llamas?', fr: 'Comment tu t’appelles ?', de: 'Wie heißt du?',
    pt: 'Qual é o seu nome?', it: 'Come ti chiami?', nl: 'Hoe heet je?', ru: 'Как тебя зовут?',
    tr: 'Adın ne?', id: 'Siapa namamu?', vi: 'Bạn tên là gì?', ja: 'お名前は何ですか？',
    ko: '이름이 뭐예요?', zh: '你叫什么名字？', ar: 'ما اسمك؟', hi: 'आपका नाम क्या है?', sw: 'Jina lako nani?',
  },
  {
    en: 'My name is', es: 'Me llamo', fr: 'Je m’appelle', de: 'Ich heiße', pt: 'Meu nome é',
    it: 'Mi chiamo', nl: 'Ik heet', ru: 'Меня зовут', tr: 'Benim adım', id: 'Nama saya',
    vi: 'Tôi tên là', ja: '私の名前は', ko: '제 이름은', zh: '我叫', ar: 'اسمي', hi: 'मेरा नाम है', sw: 'Jina langu ni',
  },
  {
    en: 'I love you', es: 'Te quiero', fr: 'Je t’aime', de: 'Ich liebe dich', pt: 'Eu te amo',
    it: 'Ti amo', nl: 'Ik hou van je', ru: 'Я тебя люблю', uk: 'Я тебе кохаю', pl: 'Kocham cię',
    tr: 'Seni seviyorum', id: 'Aku cinta kamu', vi: 'Anh yêu em', ja: '愛してる', ko: '사랑해요',
    zh: '我爱你', ar: 'أحبك', hi: 'मैं तुमसे प्यार करता हूँ', sv: 'Jag älskar dig', ro: 'Te iubesc',
    el: 'Σ’ αγαπώ', sw: 'Nakupenda',
  },
  {
    en: 'See you later', es: 'Hasta luego', fr: 'À plus tard', de: 'Bis später', pt: 'Até logo',
    it: 'A dopo', nl: 'Tot later', ru: 'До встречи', uk: 'До зустрічі', pl: 'Do zobaczenia',
    tr: 'Görüşürüz', id: 'Sampai jumpa', vi: 'Hẹn gặp lại', ja: 'またね', ko: '나중에 봐요',
    zh: '回头见', ar: 'أراك لاحقا', hi: 'फिर मिलेंगे', sv: 'Vi ses senare', ro: 'Pe mai târziu',
    el: 'Τα λέμε αργότερα', sw: 'Tutaonana baadaye',
  },
  {
    en: 'Sorry', es: 'Lo siento', fr: 'Désolé', de: 'Entschuldigung', pt: 'Desculpe', it: 'Scusa',
    nl: 'Sorry', ru: 'Извини', uk: 'Вибач', pl: 'Przepraszam', tr: 'Üzgünüm', id: 'Maaf',
    vi: 'Xin lỗi', ja: 'ごめんなさい', ko: '미안해요', zh: '对不起', ar: 'آسف', hi: 'माफ़ करें',
    sv: 'Förlåt', ro: 'Îmi pare rău', el: 'Συγγνώμη', sw: 'Samahani',
  },
  {
    en: 'Happy birthday', es: 'Feliz cumpleaños', fr: 'Joyeux anniversaire', de: 'Alles Gute zum Geburtstag',
    pt: 'Feliz aniversário', it: 'Buon compleanno', nl: 'Gefeliciteerd met je verjaardag',
    ru: 'С днём рождения', uk: 'З днем народження', pl: 'Wszystkiego najlepszego z okazji urodzin',
    tr: 'Doğum günün kutlu olsun', id: 'Selamat ulang tahun', vi: 'Chúc mừng sinh nhật',
    ja: 'お誕生日おめでとう', ko: '생일 축하해요', zh: '生日快乐', ar: 'عيد ميلاد سعيد',
    hi: 'जन्मदिन मुबारक', sv: 'Grattis på födelsedagen', ro: 'La mulți ani', el: 'Χρόνια πολλά',
    sw: 'Heri ya kuzaliwa',
  },
  {
    en: 'Yes', es: 'Sí', fr: 'Oui', de: 'Ja', pt: 'Sim', it: 'Sì', nl: 'Ja', ru: 'Да', uk: 'Так',
    pl: 'Tak', tr: 'Evet', id: 'Ya', vi: 'Vâng', ja: 'はい', ko: '네', zh: '是', ar: 'نعم',
    hi: 'हाँ', sv: 'Ja', ro: 'Da', el: 'Ναι', sw: 'Ndiyo',
  },
  {
    en: 'No', es: 'No', fr: 'Non', de: 'Nein', pt: 'Não', it: 'No', nl: 'Nee', ru: 'Нет', uk: 'Ні',
    pl: 'Nie', tr: 'Hayır', id: 'Tidak', vi: 'Không', ja: 'いいえ', ko: '아니요', zh: '不', ar: 'لا',
    hi: 'नहीं', sv: 'Nej', ro: 'Nu', el: 'Όχι', sw: 'Hapana',
  },
];

function normalizePhrase(value: string): string {
  return value
    .toLowerCase()
    .normalize('NFKC')
    .replace(/[^\p{L}\p{N}\s']/gu, '')
    .replace(/\s+/g, ' ')
    .trim();
}

let phraseIndex: Map<string, { row: PhraseRow; language: string }> | null = null;

function phrasebookTranslate(text: string, target: string): string | null {
  if (!phraseIndex) {
    phraseIndex = new Map();
    for (const row of PHRASES) {
      for (const [language, phrase] of Object.entries(row)) {
        if (typeof phrase === 'string') {
          phraseIndex.set(`${language}|${normalizePhrase(phrase)}`, { row, language });
        }
      }
    }
  }
  const source = normalizePhrase(text);
  if (!source) return null;
  for (const language of Object.keys(PHRASES[0] ?? {})) {
    const entry = phraseIndex.get(`${language}|${source}`);
    if (entry && typeof entry.row[target] === 'string') return entry.row[target] as string;
  }
  return null;
}

@Injectable()
export class TranslationService {
  private readonly logger = new Logger(TranslationService.name);
  private readonly memoryCache = new Map<string, TranslationResult | null>();

  constructor(private readonly prisma: PrismaService) {}

  /** Providers to attempt, in order, based on environment configuration. */
  private providers(): string[] {
    const mode = (process.env.TRANSLATION_PROVIDER ?? 'auto').trim().toLowerCase();
    if (mode === 'offline' || process.env.TRANSLATION_DISABLE_NETWORK === 'true') return ['phrasebook'];
    if (mode === 'google' || mode === 'mymemory' || mode === 'phrasebook') return [mode];
    return ['google', 'mymemory', 'phrasebook'];
  }

  private async fetchJson(url: string): Promise<any | null> {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
    try {
      const response = await fetch(url, {
        signal: controller.signal,
        headers: { 'User-Agent': 'Pulse/1.0 (chat translation)' },
      });
      if (!response.ok) return null;
      return await response.json();
    } catch {
      return null;
    } finally {
      clearTimeout(timer);
    }
  }

  private async translateWithGoogle(text: string, source: string | null, target: string): Promise<TranslationResult | null> {
    const url =
      'https://translate.googleapis.com/translate_a/single?client=gtx&dt=t' +
      `&sl=${encodeURIComponent(source ?? 'auto')}&tl=${encodeURIComponent(target)}` +
      `&q=${encodeURIComponent(text)}`;
    const data = await this.fetchJson(url);
    const segments = Array.isArray(data?.[0]) ? data[0] : [];
    const translated = segments
      .map((segment: any) => (Array.isArray(segment) && typeof segment[0] === 'string' ? segment[0] : ''))
      .join('')
      .trim();
    if (!translated) return null;
    const detected = typeof data?.[2] === 'string' ? normalizeLanguage(data[2]) : null;
    return { text: translated, provider: 'google', detectedLanguage: detected };
  }

  private async translateWithMyMemory(text: string, source: string | null, target: string): Promise<TranslationResult | null> {
    const url =
      'https://api.mymemory.translated.net/get?q=' +
      encodeURIComponent(text) +
      `&langpair=${encodeURIComponent(source ?? 'en')}%7C${encodeURIComponent(target)}`;
    const data = await this.fetchJson(url);
    const translated = data?.responseData?.translatedText;
    if (typeof translated !== 'string' || !translated.trim()) return null;
    if (/MYMEMORY WARNING|QUERY LENGTH LIMIT/i.test(translated)) return null;
    return { text: translated.trim(), provider: 'mymemory' };
  }

  private async translateTextUncached(
    text: string,
    source: string | null,
    target: string,
  ): Promise<TranslationResult | null> {
    for (const provider of this.providers()) {
      let result: TranslationResult | null = null;
      try {
        if (provider === 'google') result = await this.translateWithGoogle(text, source, target);
        else if (provider === 'mymemory') result = await this.translateWithMyMemory(text, source, target);
        else if (provider === 'phrasebook') {
          const phrase = phrasebookTranslate(text, target);
          result = phrase ? { text: phrase, provider: 'phrasebook' } : null;
        }
      } catch (error) {
        this.logger.warn(`Translation provider ${provider} failed: ${error}`);
        result = null;
      }
      if (result?.text) return result;
    }
    return null;
  }

  /**
   * Translates `text` into `target`, trying configured providers in order.
   * Returns null when every provider fails (for example offline and the text
   * is not covered by the built-in phrasebook).
   */
  async translateText(text: string, source: string | null, target: string): Promise<TranslationResult | null> {
    const clean = text.trim();
    if (!clean) return null;
    const targetCode = normalizeLanguage(target);
    if (!targetCode) return null;
    const sourceCode = source ? normalizeLanguage(source) : null;
    if (sourceCode && sourceCode === targetCode) return { text: clean, provider: 'none', detectedLanguage: sourceCode };

    const key = `${sourceCode ?? 'auto'}|${targetCode}|${clean}`;
    if (this.memoryCache.has(key)) return this.memoryCache.get(key) ?? null;

    const result = await this.translateTextUncached(clean, sourceCode, targetCode);
    if (this.memoryCache.size >= MAX_MEMORY_CACHE) {
      const oldest = this.memoryCache.keys().next().value;
      if (oldest !== undefined) this.memoryCache.delete(oldest);
    }
    this.memoryCache.set(key, result);
    return result;
  }

  /**
   * Returns the cached or freshly computed translation of a stored message
   * for `language`, persisting successful results in MessageTranslation so
   * the same message is not sent to the provider again.
   */
  async translateMessageText(
    messageId: string,
    text: string,
    source: string | null,
    target: string,
  ): Promise<MessageTranslationResult | null> {
    const targetCode = normalizeLanguage(target);
    if (!targetCode) return null;
    const sourceCode = source ? normalizeLanguage(source) : null;
    if (sourceCode && sourceCode === targetCode) return null;
    const clean = text.trim();
    if (!clean) return null;

    const cached = await this.prisma.messageTranslation.findUnique({
      where: { messageId_language: { messageId, language: targetCode } },
    });
    if (cached) {
      return { language: targetCode, text: cached.translatedText, provider: cached.provider };
    }

    const result = await this.translateText(clean, sourceCode, targetCode);
    if (!result) return null;
    const unchanged = result.text.trim().toLowerCase() === clean.toLowerCase();
    if (!unchanged && result.provider !== 'none') {
      try {
        await this.prisma.messageTranslation.create({
          data: {
            messageId,
            language: targetCode,
            translatedText: result.text,
            provider: result.provider,
          },
        });
      } catch {
        // Another request cached the same translation first; that's fine.
      }
    }
    return { language: targetCode, text: result.text, provider: result.provider, unchanged };
  }

  describeTarget(language: string): string {
    return languageLabel(language);
  }
}
