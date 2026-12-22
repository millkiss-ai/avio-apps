import { BadRequestException } from '@nestjs/common';
import { CHAT_LIMITS, findSticker, REACTION_EMOJIS, STICKER_PACKS, STICKERS } from '../src/chat/chat.constants';
import {
  decodedBase64Size,
  previewText,
  sanitizeFileName,
  validateChatMedia,
} from '../src/chat/chat.utils';
import { detectLanguage } from '../src/chat/language-detect';
import { LANGUAGES, languageLabel, normalizeLanguage } from '../src/chat/languages';
import { TranslationService } from '../src/chat/translation.service';

const TINY_PNG =
  'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
const TINY_MP4 = 'data:video/mp4;base64,AAAAIGZ0eXBpc29tAAACAGlzb21pc28yYXZjMW1wNDE=';

describe('Language normalisation', () => {
  it('maps codes, names and locales to supported language codes', () => {
    expect(normalizeLanguage('en')).toBe('en');
    expect(normalizeLanguage('EN')).toBe('en');
    expect(normalizeLanguage('es-MX')).toBe('es');
    expect(normalizeLanguage('Spanish')).toBe('es');
    expect(normalizeLanguage('Español')).toBe('es');
    expect(normalizeLanguage('Bahasa Indonesia')).toBe('id');
    expect(normalizeLanguage('zh_CN')).toBe('zh');
    expect(languageLabel('fr')).toBe('French');
  });

  it('rejects unsupported or empty input', () => {
    expect(normalizeLanguage('klingon')).toBeNull();
    expect(normalizeLanguage('')).toBeNull();
    expect(normalizeLanguage(null)).toBeNull();
    expect(normalizeLanguage(42)).toBeNull();
  });

  it('has unique codes and an English entry', () => {
    const codes = LANGUAGES.map((language) => language.code);
    expect(new Set(codes).size).toBe(codes.length);
    expect(codes).toContain('en');
  });
});

describe('Language detection', () => {
  it('detects common Latin-script phrases', () => {
    expect(detectLanguage('Hola, ¿cómo estás? Muchas gracias amigo').language).toBe('es');
    expect(detectLanguage('Bonjour, comment ça va ? Merci beaucoup').language).toBe('fr');
    expect(detectLanguage('Guten Morgen, wie geht es dir? Danke schön').language).toBe('de');
    expect(detectLanguage('Olá, tudo bem? Muito obrigado pela mensagem').language).toBe('pt');
    expect(detectLanguage('Ciao, come stai? Grazie mille, amico').language).toBe('it');
    expect(detectLanguage('Hello, how are you? Thank you so much my friend').language).toBe('en');
  });

  it('detects non-Latin scripts', () => {
    expect(detectLanguage('Привет, как дела?').language).toBe('ru');
    expect(detectLanguage('Привіт, як справи? Дякую').language).toBe('uk');
    expect(detectLanguage('こんにちは、元気ですか？').language).toBe('ja');
    expect(detectLanguage('안녕하세요, 잘 지내세요?').language).toBe('ko');
    expect(detectLanguage('你好，你好吗？谢谢').language).toBe('zh');
    expect(detectLanguage('مرحبا كيف حالك').language).toBe('ar');
    expect(detectLanguage('سلام، حال شما چطور است؟').language).toBe('fa');
    expect(detectLanguage('नमस्ते, आप कैसे हैं?').language).toBe('hi');
    expect(detectLanguage('สวัสดีครับ สบายดีไหม').language).toBe('th');
  });

  it('returns a low-confidence guess for ambiguous Latin text and null for symbols', () => {
    const ambiguous = detectLanguage('xkcd');
    expect(ambiguous.language).toBe('en');
    expect(ambiguous.confidence).toBeLessThan(0.5);
    expect(detectLanguage('😀😀 123 !!!').language).toBeNull();
    expect(detectLanguage('   ').language).toBeNull();
    expect(detectLanguage(null).language).toBeNull();
  });
});

describe('Attachment validation', () => {
  it('accepts inline photos, videos, voice notes and files', () => {
    const image = validateChatMedia('IMAGE', TINY_PNG, 'photo.png');
    expect(image.mime).toBe('image/png');
    expect(image.size).toBeGreaterThan(0);
    expect(image.name).toBe('photo.png');
    expect(image.remote).toBe(false);

    const video = validateChatMedia('VIDEO', TINY_MP4, undefined);
    expect(video.mime).toBe('video/mp4');
    expect(video.name).toMatch(/^video\./);
  });

  it('rejects mismatched mime types and bad data URLs', () => {
    expect(() => validateChatMedia('IMAGE', TINY_MP4)).toThrow(BadRequestException);
    expect(() => validateChatMedia('VIDEO', TINY_PNG)).toThrow(BadRequestException);
    expect(() => validateChatMedia('IMAGE', 'not-a-data-url')).toThrow(BadRequestException);
    expect(() => validateChatMedia('FILE', 'data:text/plain;base64,@@@@')).toThrow(BadRequestException);
    expect(() => validateChatMedia('AUDIO', 'https://example.com/voice.webm')).toThrow(BadRequestException);
  });

  it('enforces per-type size limits', () => {
    const mib = 1024 * 1024;
    const oversizedImage = `data:image/png;base64,${'A'.repeat(Math.ceil(((CHAT_LIMITS.maxImageBytes + 10) * 4) / 3))}`;
    expect(() => validateChatMedia('IMAGE', oversizedImage)).toThrow(/5 MB/);
    const smallFile = `data:application/pdf;base64,${Buffer.from('%PDF-1.4 test').toString('base64')}`;
    const file = validateChatMedia('FILE', smallFile, '../../secret/report.pdf');
    expect(file.name).toBe('report.pdf');
    expect(file.mime).toBe('application/pdf');
    const oversizedVoice = `data:audio/webm;base64,${'A'.repeat(Math.ceil(((CHAT_LIMITS.maxAudioBytes + 10) * 4) / 3))}`;
    expect(() => validateChatMedia('AUDIO', oversizedVoice)).toThrow(/8 MB/);
    expect(mib).toBeGreaterThan(0);
  });

  it('computes decoded base64 sizes and sanitises metadata', () => {
    expect(decodedBase64Size(Buffer.from('hello').toString('base64'))).toBe(5);
    expect(decodedBase64Size('aGVsbG8')).toBe(5);
    expect(() => decodedBase64Size('abcde')).toThrow(BadRequestException);
    expect(sanitizeFileName('C:\\Users\\me\\holiday photo.jpg')).toBe('holiday photo.jpg');
    expect(sanitizeFileName('bad\u0000name\u0007.txt')).toBe('badname.txt');
    expect(sanitizeFileName('x'.repeat(200))).toHaveLength(CHAT_LIMITS.maxFileNameLength);
    expect(previewText('  hello   world  ', 20)).toBe('hello world');
    expect(previewText('a'.repeat(30), 10)).toBe(`${'a'.repeat(9)}…`);
  });
});

describe('Sticker and reaction catalog', () => {
  it('exposes two named packs whose stickers are findable', () => {
    expect(STICKER_PACKS.length).toBeGreaterThanOrEqual(2);
    expect(STICKERS).toHaveLength(STICKER_PACKS.reduce((sum, pack) => sum + pack.stickers.length, 0));
    for (const sticker of STICKERS) {
      expect(findSticker(sticker.id)?.emoji).toBe(sticker.emoji);
    }
    expect(findSticker('missing-sticker')).toBeNull();
    expect(findSticker(null)).toBeNull();
  });

  it('keeps the reaction allowlist stable', () => {
    expect(REACTION_EMOJIS).toContain('❤️');
    expect(REACTION_EMOJIS).toContain('😂');
    expect(new Set(REACTION_EMOJIS).size).toBe(REACTION_EMOJIS.length);
  });
});

describe('Translation service phrasebook', () => {
  const originalProvider = process.env.TRANSLATION_PROVIDER;
  const originalDisable = process.env.TRANSLATION_DISABLE_NETWORK;

  beforeAll(() => {
    process.env.TRANSLATION_PROVIDER = 'offline';
    process.env.TRANSLATION_DISABLE_NETWORK = 'true';
  });

  afterAll(() => {
    if (originalProvider === undefined) delete process.env.TRANSLATION_PROVIDER;
    else process.env.TRANSLATION_PROVIDER = originalProvider;
    if (originalDisable === undefined) delete process.env.TRANSLATION_DISABLE_NETWORK;
    else process.env.TRANSLATION_DISABLE_NETWORK = originalDisable;
  });

  function service() {
    const prisma = {
      messageTranslation: {
        findUnique: jest.fn().mockResolvedValue(null),
        create: jest.fn().mockResolvedValue({}),
      },
    };
    return new TranslationService(prisma as any);
  }

  it('translates common phrases offline', async () => {
    const result = await service().translateText('Hello', 'en', 'es');
    expect(result?.text).toBe('Hola');
    expect(result?.provider).toBe('phrasebook');
    const question = await service().translateText('  how are you  ', 'en', 'fr');
    expect(question?.text).toBe('Comment ça va ?');
  });

  it('returns null for text outside the phrasebook and for the same language', async () => {
    expect(await service().translateText('The quick brown fox', 'en', 'de')).toBeNull();
    const same = await service().translateText('Hello', 'en', 'en');
    expect(same?.provider).toBe('none');
    expect(same?.text).toBe('Hello');
  });

  it('caches translations per message and language', async () => {
    const svc = service();
    const prisma = (svc as any).prisma;
    const first = await svc.translateMessageText('msg-1', 'Thank you', 'en', 'es');
    expect(first?.text).toBe('Gracias');
    expect(prisma.messageTranslation.create).toHaveBeenCalledWith({
      data: { messageId: 'msg-1', language: 'es', translatedText: 'Gracias', provider: 'phrasebook' },
    });
    prisma.messageTranslation.findUnique.mockResolvedValueOnce({
      messageId: 'msg-1',
      language: 'es',
      translatedText: 'Gracias',
      provider: 'phrasebook',
    });
    const cached = await svc.translateMessageText('msg-1', 'Thank you', 'en', 'es');
    expect(cached?.text).toBe('Gracias');
  });
});
