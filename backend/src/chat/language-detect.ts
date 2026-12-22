/**
 * Lightweight, offline language detection used to tag messages and decide
 * whether a message needs translating. It is deliberately dependency-free:
 * script ranges handle non-Latin languages, and a stopword + character
 * profile handles Latin-script languages. Unreliable guesses are reported
 * with a low confidence so the translation provider can auto-detect instead.
 */
export interface LanguageDetection {
  language: string | null;
  confidence: number;
}

const LATIN_STOPWORDS: Record<string, string[]> = {
  en: [
    'the', 'and', 'you', 'are', 'how', 'hello', 'hi', 'hey', 'thanks', 'thank', 'please', 'good',
    'morning', 'night', 'what', 'is', 'this', 'love', 'friend', 'nice', 'meet', 'see', 'later',
    'yes', 'okay', 'sorry', 'want', 'have', 'with', 'for', 'from', 'not', 'can', 'will', 'today',
    'tomorrow', 'happy', 'birthday', 'where', 'when', 'who', 'why', 'my', 'your', 'am', 'do', 'we',
    'they', 'she', 'he', 'it', 'be', 'was', 'been', 'would', 'like', 'talk', 'chat', 'call',
    'message', 'welcome', 'about', 'just', 'really', 'great', 'hello', 'morning', 'evening',
  ],
  es: [
    'hola', 'gracias', 'cómo', 'como', 'estás', 'estas', 'qué', 'que', 'buenos', 'buenas', 'días',
    'dias', 'tardes', 'noches', 'por', 'favor', 'amigo', 'amiga', 'bien', 'bienvenido', 'hasta',
    'luego', 'pronto', 'te', 'quiero', 'mucho', 'sí', 'si', 'no', 'yo', 'tú', 'tu', 'usted',
    'nosotros', 'ellos', 'ella', 'él', 'el', 'la', 'los', 'las', 'un', 'una', 'es', 'soy', 'eres',
    'estoy', 'está', 'están', 'donde', 'dónde', 'cuando', 'cuándo', 'quién', 'quien', 'mañana',
    'hoy', 'feliz', 'cumpleaños', 'hablar', 'llamada', 'mensaje', 'gusta', 'encanta', 'perdón',
    'adios', 'adiós', 'bueno', 'vale', 'con', 'para', 'pero', 'muy', 'nada', 'todo', 'bienvenida',
  ],
  pt: [
    'olá', 'ola', 'obrigado', 'obrigada', 'como', 'está', 'estas', 'você', 'voce', 'não', 'nao',
    'sim', 'bom', 'boa', 'dia', 'tarde', 'noite', 'tudo', 'bem', 'que', 'de', 'e', 'oi', 'tchau',
    'até', 'ate', 'logo', 'amigo', 'amiga', 'favor', 'por', 'meu', 'minha', 'seu', 'sua', 'eu',
    'tu', 'ele', 'ela', 'nós', 'nos', 'eles', 'elas', 'estou', 'sou', 'é', 'são', 'sao', 'com',
    'para', 'muito', 'muita', 'onde', 'quando', 'amanhã', 'amanha', 'hoje', 'feliz', 'aniversário',
    'aniversario', 'falar', 'mensagem', 'gosto', 'amo', 'desculpa', 'desculpe', 'tudo', 'bem-vindo',
  ],
  fr: [
    'bonjour', 'salut', 'merci', 'beaucoup', 'comment', 'ça', 'ca', 'va', 'tu', 'vous', 'je', 'moi',
    'et', 'toi', 'le', 'la', 'les', 'des', 'est', 'sont', 'suis', 'es', 'pas', 'oui', 'non',
    'bien', 'bon', 'bonne', 'jour', 'soir', 'nuit', 'bienvenue', 'favor', 'plaisir', 'rencontrer',
    'voir', 'plus', 'tard', 'à', 'a', 'bientôt', 'bientot', 'ami', 'amie', 'avec', 'pour', 'mais',
    'très', 'tres', 'quoi', 'qui', 'où', 'ou', 'quand', 'aujourd', 'hui', 'demain', 'joyeux',
    'anniversaire', 'parler', 'message', 'appel', 'aime', 'encore', 'pardon', 'au', 'revoir', 'mon',
    'ton', 'son', 'notre', 'votre', 'cette', 'ce', 'il', 'elle', 'nous', 'ils', 'elles',
  ],
  de: [
    'hallo', 'guten', 'morgen', 'tag', 'abend', 'nacht', 'danke', 'bitte', 'wie', 'geht', 'gehts',
    'dir', 'ihnen', 'mir', 'ich', 'du', 'sie', 'er', 'es', 'wir', 'ihr', 'und', 'oder', 'aber',
    'ist', 'sind', 'bin', 'bist', 'nicht', 'kein', 'keine', 'ja', 'nein', 'doch', 'gut', 'schön',
    'schoen', 'sehr', 'viel', 'mehr', 'ich', 'liebe', 'dich', 'freund', 'freundin', 'willkommen',
    'tschüss', 'tschuess', 'bis', 'später', 'spaeter', 'wieder', 'sehen', 'was', 'wer', 'wo',
    'wann', 'warum', 'heute', 'morgen', 'übermorgen', 'uebermorgen', 'alles', 'gute', 'zum',
    'geburtstag', 'sprechen', 'nachricht', 'anruf', 'mein', 'dein', 'sein', 'ihre', 'unser', 'euer',
  ],
  it: [
    'ciao', 'buongiorno', 'buonasera', 'buonanotte', 'grazie', 'prego', 'come', 'stai', 'sta',
    'bene', 'male', 'che', 'cosa', 'chi', 'dove', 'quando', 'perché', 'perche', 'sono', 'sei', 'è',
    'e', 'siamo', 'siete', 'il', 'lo', 'la', 'gli', 'le', 'un', 'una', 'uno', 'di', 'del', 'della',
    'dei', 'a', 'al', 'alla', 'da', 'in', 'con', 'su', 'per', 'tra', 'fra', 'non', 'sì', 'si', 'no',
    'molto', 'poco', 'tutto', 'bello', 'bella', 'amico', 'amica', 'piacere', 'vedere', 'vediamo',
    'dopo', 'più', 'piu', 'tardi', 'oggi', 'domani', 'ieri', 'auguri', 'compleanno', 'parlare',
    'messaggio', 'chiamata', 'ti', 'amo', 'voglio', 'bene', 'benvenuto', 'benvenuta', 'arrivederci',
  ],
  nl: [
    'hallo', 'hoi', 'goedemorgen', 'goedemiddag', 'goedenavond', 'goedenacht', 'dank', 'bedankt',
    'alsjeblieft', 'graag', 'hoe', 'gaat', 'het', 'met', 'jou', 'ik', 'jij', 'je', 'u', 'hij', 'zij',
    'wij', 'jullie', 'en', 'of', 'maar', 'is', 'zijn', 'ben', 'bent', 'niet', 'geen', 'ja', 'nee',
    'goed', 'slecht', 'heel', 'veel', 'weinig', 'alles', 'vriend', 'vriendin', 'welkom', 'tot',
    'ziens', 'straks', 'later', 'wat', 'wie', 'waar', 'wanneer', 'waarom', 'vandaag', 'morgen',
    'gisteren', 'gefeliciteerd', 'verjaardag', 'praten', 'bericht', 'bellen', 'mijn', 'jouw', 'zijn',
    'hou', 'van', 'leuk', 'fijn', 'oké', 'oke',
  ],
  id: [
    'halo', 'hai', 'selamat', 'pagi', 'siang', 'sore', 'malam', 'terima', 'kasih', 'sama', 'apa',
    'kabar', 'bagaimana', 'saya', 'aku', 'kamu', 'anda', 'dia', 'kami', 'kita', 'mereka', 'dan',
    'atau', 'tapi', 'tidak', 'nggak', 'gak', 'ya', 'tidak', 'baik', 'bagus', 'sangat', 'sekali',
    'senang', 'bertemu', 'kenal', 'teman', 'selamat', 'datang', 'sampai', 'jumpa', 'lagi', 'nanti',
    'besok', 'hari', 'ini', 'kemarin', 'siapa', 'dimana', 'mana', 'kapan', 'kenapa', 'mengapa',
    'semua', 'bisa', 'mau', 'ingin', 'cinta', 'sayang', 'maaf', 'permisi', 'tolong', 'bicara',
    'pesan', 'telepon', 'ulang', 'tahun', 'selamat', 'ulang', 'tahun',
  ],
  vi: [
    'xin', 'chào', 'chao', 'cảm', 'cam', 'ơn', 'on', 'bạn', 'ban', 'khỏe', 'khoe', 'không', 'khong',
    'có', 'co', 'tôi', 'toi', 'em', 'anh', 'chị', 'chi', 'vâng', 'vang', 'được', 'duoc', 'rồi',
    'roi', 'này', 'nay', 'hôm', 'hom', 'mai', 'yêu', 'yeu', 'nhau', 'nhiều', 'nhieu', 'lắm', 'lam',
    'rất', 'rat', 'vui', 'gặp', 'gap', 'lại', 'lai', 'nhé', 'nhe', 'ạ', 'dạ', 'da', 'gì', 'gi',
    'sao', 'nào', 'nao', 'bây', 'giờ', 'gio', 'đang', 'dang', 'sẽ', 'se', 'đi', 'di', 'đến', 'den',
    'từ', 'tu', 'với', 'voi', 'của', 'cua', 'cho', 'một', 'mot', 'người', 'nguoi', 'bạn', 'tên',
    'tôi', 'là', 'la', 'cũng', 'cung', 'thích', 'thich', 'muốn', 'muon', 'nói', 'noi', 'nghe',
  ],
  tr: [
    'merhaba', 'selam', 'günaydın', 'gunaydin', 'iyi', 'akşamlar', 'aksamlar', 'geceler', 'teşekkür',
    'tesekkur', 'ederim', 'lütfen', 'lutfen', 'nasılsın', 'nasilsin', 'nasıl', 'nasil', 'sen', 'ben',
    'biz', 'siz', 'onlar', 'o', 've', 'veya', 'ama', 'değil', 'degil', 'evet', 'hayır', 'hayir',
    'çok', 'cok', 'az', 'güzel', 'guzel', 'iyiyim', 'tanıştığımıza', 'tanistigimiza', 'memnun',
    'oldum', 'arkadaş', 'arkadas', 'hoş', 'hos', 'geldin', 'görüşürüz', 'gorusuruz', 'sonra',
    'yarın', 'yarin', 'bugün', 'bugun', 'dün', 'dun', 'ne', 'kim', 'nerede', 'nere', 'neden',
    'niçin', 'nicin', 'her', 'şey', 'sey', 'doğum', 'dogum', 'günün', 'gunun', 'kutlu', 'olsun',
    'konuşmak', 'konusmak', 'mesaj', 'aramak', 'seviyorum', 'seni', 'özledim', 'ozledim', 'affedersin',
  ],
  pl: [
    'cześć', 'czesc', 'hej', 'dzień', 'dzien', 'dobry', 'dobry', 'wieczór', 'wieczor', 'dziękuję',
    'dziekuje', 'dzięki', 'dzieki', 'proszę', 'prosze', 'jak', 'się', 'sie', 'masz', 'mam', 'co',
    'kto', 'gdzie', 'kiedy', 'dlaczego', 'i', 'lub', 'ale', 'nie', 'tak', 'bardzo', 'dobrze', 'źle',
    'zle', 'jest', 'są', 'sa', 'być', 'byc', 'jestem', 'jesteś', 'jestes', 'przyjaciel', 'przyjaciółka',
    'witamy', 'do', 'zobaczenia', 'później', 'pozniej', 'dzisiaj', 'jutro', 'wczoraj', 'wszystko',
    'urodziny', 'sto', 'lat', 'rozmawiać', 'rozmawiac', 'wiadomość', 'wiadomosc', 'kocham', 'cię',
    'cie', 'przepraszam', 'cześć',
  ],
  sv: [
    'hej', 'hallå', 'halla', 'god', 'morgon', 'kväll', 'kvall', 'natt', 'tack', 'så', 'sa', 'mycket',
    'snälla', 'snalla', 'hur', 'mår', 'mar', 'du', 'jag', 'han', 'hon', 'vi', 'ni', 'de', 'och',
    'eller', 'men', 'är', 'ar', 'inte', 'ja', 'nej', 'bra', 'dålig', 'dalig', 'vän', 'van', 'väninna',
    'välkommen', 'valkommen', 'vi', 'ses', 'senare', 'idag', 'imorgon', 'igår', 'igar', 'vad', 'vem',
    'var', 'när', 'nar', 'varför', 'varfor', 'allt', 'grattis', 'födelsedag', 'fodelsedag', 'prata',
    'meddelande', 'ringa', 'älskar', 'alskar', 'dig', 'förlåt', 'forlat', 'min', 'din', 'hans', 'hennes',
  ],
  ro: [
    'salut', 'bună', 'buna', 'bună', 'dimineața', 'dimineata', 'seara', 'noapte', 'mulțumesc',
    'multumesc', 'mersi', 'te', 'rog', 'cum', 'ești', 'esti', 'sunt', 'este', 'suntem', 'și', 'si',
    'sau', 'dar', 'nu', 'da', 'bine', 'foarte', 'mult', 'puțin', 'putin', 'prieten', 'prietenă',
    'prietena', 'bun', 'venit', 'bună', 'la', 'vedere', 'mai', 'târziu', 'tarziu', 'azi', 'mâine',
    'maine', 'ieri', 'tot', 'ce', 'cine', 'unde', 'când', 'cand', 'de', 'ce', 'la', 'mulți', 'ani',
    'vorbi', 'mesaj', 'sun', 'iubesc', 'îmi', 'imi', 'place', 'scuze', 'pardon', 'eu', 'tu', 'el',
    'ea', 'noi', 'voi', 'ei', 'ele', 'meu', 'mea', 'tău', 'tau', 'cu', 'pentru', 'din', 'pe', 'o',
  ],
  sw: [
    'habari', 'jambo', 'salama', 'asante', 'sana', 'karibu', 'tafadhali', 'vipi', 'hujambo',
    'sijambo', 'mimi', 'wewe', 'yeye', 'sisi', 'ninyi', 'wao', 'na', 'au', 'lakini', 'si', 'ndiyo',
    'hapana', 'nzuri', 'vizuri', 'vibaya', 'rafiki', 'mvulana', 'msichana', 'habari', 'za', 'leo',
    'kesho', 'jana', 'nini', 'nani', 'wapi', 'lini', 'kwa', 'nini', 'kila', 'kitu', 'nina', 'una',
    'ana', 'tuna', 'mna', 'wana', 'kupenda', 'nakupenda', 'samahani', 'kusema', 'ujumbe', 'simu',
    'heri', 'ya', 'kuzaliwa', 'na', 'kukuona', 'baadaye', 'tafadhali', 'moja', 'mbili', 'tatu',
  ],
};

const CHAR_HINTS: Record<string, RegExp> = {
  es: /[ñ¿¡]/g,
  pt: /[ãõ]/g,
  fr: /[œ]/g,
  de: /[ß]/g,
  pl: /[ąćęłńśźż]/g,
  tr: /[ğış]/g,
  vi: /[ơưđăâêôạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ]/g,
  ro: /[șțăî]/g,
  sv: /[å]/g,
  cs: /[řěů]/g,
};

const LATIN_LANGUAGES = Object.keys(LATIN_STOPWORDS);

// Script-based detection ------------------------------------------------------

const SCRIPT_TESTS: Array<{ language: string; regex: RegExp }> = [
  { language: 'ko', regex: /[\uac00-\ud7af\u1100-\u11ff]/g },
  { language: 'ja', regex: /[\u3040-\u309f\u30a0-\u30ff]/g },
  { language: 'zh', regex: /[\u4e00-\u9fff]/g },
  { language: 'th', regex: /[\u0e00-\u0e7f]/g },
  { language: 'he', regex: /[\u0590-\u05ff]/g },
  { language: 'ar', regex: /[\u0600-\u06ff]/g },
  { language: 'hi', regex: /[\u0900-\u097f]/g },
  { language: 'bn', regex: /[\u0980-\u09ff]/g },
  { language: 'el', regex: /[\u0370-\u03ff]/g },
  { language: 'ru', regex: /[\u0400-\u04ff]/g },
];

function countMatches(text: string, regex: RegExp): number {
  const matches = text.match(regex);
  return matches ? matches.length : 0;
}

function detectByScript(text: string): LanguageDetection | null {
  const counts = SCRIPT_TESTS.map(({ language, regex }) => ({
    language,
    count: countMatches(text, regex),
  })).filter((entry) => entry.count > 0);
  if (!counts.length) return null;
  counts.sort((a, b) => b.count - a.count);
  const { language, count } = counts[0];

  if (language === 'ar') {
    // Persian uses letters that Arabic does not (پ چ ژ گ) and tends to lack ة/ك.
    const persianHints = countMatches(text, /[پچژگ]/g);
    const arabicHints = countMatches(text, /[ةك]/g);
    if (persianHints > 0 && persianHints >= arabicHints) return { language: 'fa', confidence: 0.92 };
    return { language: 'ar', confidence: 0.92 };
  }
  if (language === 'ru') {
    // Ukrainian has і, ї, є, ґ; Russian has ы, э, ъ.
    const ukrainian = countMatches(text, /[іїєґ]/g);
    const russian = countMatches(text, /[ыэъ]/g);
    if (ukrainian > 0 && ukrainian >= russian) return { language: 'uk', confidence: 0.92 };
    return { language: 'ru', confidence: 0.92 };
  }
  if (language === 'zh' && countMatches(text, /[\u3040-\u30ff]/g) > 0) {
    return { language: 'ja', confidence: 0.9 };
  }
  return { language, confidence: Math.min(0.99, 0.75 + count * 0.03) };
}

function detectLatin(text: string): LanguageDetection {
  const lower = text.toLowerCase();
  const tokens = lower.match(/[\p{L}']+/gu) ?? [];
  if (!tokens.length) return { language: null, confidence: 0 };

  const scores = new Map<string, number>();
  for (const language of LATIN_LANGUAGES) {
    const words = LATIN_STOPWORDS[language];
    const wordSet = new Set(words);
    let hits = 0;
    for (const token of tokens) {
      if (wordSet.has(token)) hits += 1;
      // Apostrophe contractions like "don't" / "qu'est" still carry signal.
      else if (token.includes("'")) {
        const head = token.split("'")[0];
        if (wordSet.has(head)) hits += 0.7;
      }
    }
    let score = hits;
    const hint = CHAR_HINTS[language];
    if (hint) {
      const matches = countMatches(lower, hint);
      if (matches > 0) score += Math.min(3, matches * 1.5);
    }
    // Shared letters ä/ö/ü narrow things towards German or Swedish/Turkish.
    if (language === 'de' && /[äöü]/g.test(lower) && !/[å]/g.test(lower)) score += 0.5;
    if (score > 0) scores.set(language, score);
  }

  let best = 'en';
  let bestScore = 0;
  for (const language of LATIN_LANGUAGES) {
    const score = scores.get(language) ?? 0;
    if (score > bestScore) {
      best = language;
      bestScore = score;
    }
  }
  if (bestScore === 0) {
    // No stopword signal. Assume English for plain Latin text, but mark the
    // guess as low confidence so translation can auto-detect instead.
    return { language: 'en', confidence: 0.25 };
  }
  const confidence = bestScore >= 3 ? 0.95 : bestScore >= 2 ? 0.85 : bestScore >= 1 ? 0.7 : 0.5;
  return { language: best, confidence };
}

export function detectLanguage(text: string | null | undefined): LanguageDetection {
  if (typeof text !== 'string') return { language: null, confidence: 0 };
  const trimmed = text.trim();
  if (!trimmed) return { language: null, confidence: 0 };
  // Only emoji, numbers or punctuation carry no language signal.
  if (!/[\p{L}]/u.test(trimmed)) return { language: null, confidence: 0 };
  const byScript = detectByScript(trimmed);
  if (byScript) return byScript;
  return detectLatin(trimmed);
}
