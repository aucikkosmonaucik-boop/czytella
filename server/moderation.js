'use strict';

/**
 * Content moderation service for Czytella.
 * Blocks profanity (wulgaryzmy), insults/hate speech (wyzwiska),
 * and nudity / sexual / NSFW content (nagość, pornografia, treści 18+)
 * in both text and image URLs.
 */

const DIACRITICS_MAP = {
  'ą': 'a', 'ć': 'c', 'ę': 'e', 'ł': 'l', 'ń': 'n',
  'ó': 'o', 'ś': 's', 'ź': 'z', 'ż': 'z',
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ý': 'y', 'ÿ': 'y', 'ñ': 'n', 'ç': 'c',
};

const LEET_MAP = {
  '0': 'o',
  '1': 'i',
  '!': 'i',
  '|': 'i',
  '3': 'e',
  '4': 'a',
  '@': 'a',
  '5': 's',
  '$': 's',
  '7': 't',
  '+': 't',
  '8': 'b',
  '9': 'g',
};

function stripDiacritics(text) {
  return text.replace(/[^\u0000-\u007F]/g, (ch) => DIACRITICS_MAP[ch] || ch);
}

function normalizePlain(input) {
  if (!input || typeof input !== 'string') return '';
  return stripDiacritics(
    input.toLowerCase().replace(/[\u200B-\u200D\uFEFF]/g, '')
  );
}

/**
 * Normalizes text for standard word-boundary matching:
 * - lowercase
 * - strip zero-width chars
 * - strip diacritics
 * - replace leetspeak inside tokens
 */
function normalizeText(input) {
  const s = normalizePlain(input);
  if (!s) return '';
  return s.replace(/[01!|34@5$7+89]/g, (ch) => LEET_MAP[ch] || ch);
}

/**
 * Aggressive normalization for obfuscated profanity like "k.u.r.w.a", "k*rwa", "kuuuurwa".
 * Collapses repeated characters (3+ -> 1, or 2+ for certain checks) and removes
 * punctuation between letters.
 */
function normalizeObfuscated(input) {
  const base = normalizeText(input);
  // Collapse separators like k*u*r*w*a or k.u.r.w.a or k_u_r_w_a into kurwa
  const deSeparated = base.replace(/(?<=[a-z])[*._\-~]+(?=[a-z])/g, '');
  // Collapse 2+ consecutive identical letters (e.g. kuuurwa -> kurwa)
  return deSeparated.replace(/([a-z])\1+/g, '$1');
}

// Note: All patterns operate on diacritic-stripped, lowercase text.
// Use \b word boundaries or safe prefixes to avoid false positives on normal Polish words
// (e.g. "skup", "szukać", "kura", "duplikat", "komputer", "okupacja").

const PROFANITY_PATTERNS = [
  // Polish profanity
  /\bkurw\w*/i,
  /\bkurew\w*/i,
  /\bskurw\w*/i,
  /\bchuj\w*/i,
  /\bhuj\w*/i,
  /\bchuci\w*/i, // no, wait - chuj/huj only
  /\bpizd\w*/i,
  /\b(na|od|po|prze|przy|roz|s|u|w|wy|za|z)?pierd(ol|al)\w*/i,
  /\b(na|od|po|prze|przy|roz|u|w|wy|za|z)?jeb\w*/i,
  /\bjeb(ac|ie|al|an|ni|ak|ek|ny)\w*/i,
  /\bkutas\w*/i,
  /\bcip(a|e|y|o|ie|ka|ki|ke|ko|sk\w*)\b/i,
  /\bfiut\w*/i,
  /\bdziwk\w*/i,
  /\bdziwcz\w*/i,
  /\bszmat(a|o|y|e|om)\b/i,
  /\bsuk(a|o|i)\b/i,
  /\bsukinsyn\w*/i,
  /\bdupek\b/i,
  /\bdup(a|y|e|ie|o|sk\w*|cz\w*)\b/i,
  /\bgown(o|a|ie|em|iany\w*)\b/i,
  /\bsrac\b/i,
  /\bsrak(a|i|e)\b/i,
  /\bobsran\w*/i,
  /\bzesran\w*/i,
  /\bwyjeb\w*/i,
  /\bzjeb\w*/i,
  /\bpojeb\w*/i,
  /\bdojeb\w*/i,
  /\bujeb\w*/i,
  /\bwjeb\w*/i,
  /\bnajeb\w*/i,
  /\bkurde\b/i, // mild, maybe skip? Actually user asked for wulgaryzmy, let's keep strong ones and skip "kurde" to avoid annoyance.
  // English profanity
  /\bfuck\w*/i,
  /\bfuk\w*/i,
  /\bmotherfuck\w*/i,
  /\bshit+\w*/i,
  /\bbullshit\w*/i,
  /\bbitch\w*/i,
  /\bcunt\w*/i,
  /\basshole\w*/i,
  /\bdickhead\w*/i,
  /\bwhore\w*/i,
  /\bslut\w*/i,
  /\bbastard\w*/i,
].filter((re) => re.source !== '\\bkurde\\b' && re.source !== '\\bchuci\\w*');

// Obfuscated stems (matched on collapsed string where * . _ - are removed and double letters collapsed)
const OBFUSCATED_STEMS = [
  /\bkurw\w*/i,
  /\bkrw\w*/i, // e.g. k*rwa -> krwa
  /\bskurw\w*/i,
  /\bchuj\w*/i,
  /\bhuj\w*/i,
  /\bpizd\w*/i,
  /\bpierdol\w*/i,
  /\bpierdal\w*/i,
  /\bjebac\w*/i,
  /\bzjeb\w*/i,
  /\bpojeb\w*/i,
  /\bwypierdal\w*/i,
  /\bspierdal\w*/i,
  /\bfuck\w*/i,
  /\bbitch\w*/i,
  /\bcunt\w*/i,
  /\bnigga\w*/i,
  /\bnigger\w*/i,
];

const INSULT_PATTERNS = [
  // Polish insults & hate speech
  /\bdebil\w*/i,
  /\bidioci\w*/i,
  /\bidiot(a|o|y|e|ka|ki|ke|yczny\w*)\b/i,
  /\bkretyn\w*/i,
  /\bimbecyl\w*/i,
  /\bmatol\w*/i,
  /\bcymbal\w*/i,
  /\bfrajer\w*/i,
  /\blamus\w*/i,
  /\bsmieci(u|em|e|ach)?\b/i,
  /\bpedal(e|y|em|ow|stwo|ski\w*)?\b/i,
  /\bciot(a|o|y|e)\b/i,
  /\bcwel\w*/i,
  /\bczarnuch\w*/i,
  /\bbrudas\w*/i,
  /\bpsychol\w*/i,
  /\bswir(us|ze|y|ow|em)?\b/i,
  /\bpatol(us|ogia|og\w*)?\b/i,
  /\bgnid(a|o|y|e)\b/i,
  /\bmend(a|o|y|e)\b/i,
  /\btuman\w*/i,
  /\bglup(ku|ek|ia|olu)\b/i,
  /\bzabij\s+sie\b/i,
  /\bzdychaj\w*/i,
  /\bwypad\b/i,
  // English insults & hate speech
  /\bnigger\w*/i,
  /\bnigga\w*/i,
  /\bfaggot\w*/i,
  /\bretard\w*/i,
  /\bmoron\w*/i,
  /\bkys\b/i,
  /\bkill\s+yourself\b/i,
];

const NUDITY_NSFW_PATTERNS = [
  // Polish nudity / sexual / 18+
  /\bnagosc\w*/i,
  /\bnago\b/i,
  /\bnagi(e|ch|m|mi)?\b/i,
  /\bnaga\b/i,
  /\brozebran(a|y|e|ych|ia)\b/i,
  /\bbez\s+ubran\w*/i,
  /\bporn(o|ograf\w*)?\b/i,
  /\berotyk\w*/i,
  /\berotyczn\w*/i,
  /\bseks(ik|em|u)?\b/i,
  /\bsex(y|cam|chat|shop|tape|ting)?\b/i,
  /\bxxx+\b/i,
  /\bnsfw\b/i,
  /\bonlyfans\b/i,
  /\bcamgirl\w*/i,
  /\bstriptiz\w*/i,
  /\bpenis\w*/i,
  /\bwagin(a|y|e|o)\b/i,
  /\bcyck(i|ow|ami|ach)\b/i,
  /\bcyce\b/i,
  /\bsutk(i|ow|ami)\b/i,
  /\borgazm\w*/i,
  /\bmasturb\w*/i,
  /\bfetysz\w*/i,
  /\bbdsm\b/i,
  /\bhentai\b/i,
  /\bnude(s)?\b/i,
  /\bnaked\b/i,
  /\bboobs?\b/i,
  /\btits?\b/i,
  /\btitties\b/i,
  /\bpussy\b/i,
  /\bcock\b/i,
  /\bdick\b/i,
  /\bblowjob\w*/i,
  /\banal(ny|na|ne|nego)?\b/i,
  /\broksa\b/i,
  /\bodloty\b/i,
  /\bsponsoring\b/i,
  /\bmilf\b/i,
  /\bincest\w*/i,
  /\bpedofil\w*/i,
  /\bgwalt\w*/i,
  /\brape\b/i,
  /\b18\+(?!\d)/i,
  /\btresci\s+dla\s+doroslych\b/i,
  /\badult\s+content\b/i,
];

const BLOCKED_IMAGE_DOMAINS = [
  'pornhub.com',
  'xvideos.com',
  'xnxx.com',
  'redtube.com',
  'youporn.com',
  'xhamster.com',
  'onlyfans.com',
  'chaturbate.com',
  'stripchat.com',
  'bongacams.com',
  'livejasmin.com',
  'rule34.xxx',
  'e621.net',
  'nhentai.net',
  'gelbooru.com',
  'danbooru.donmai.us',
  'redgifs.com',
  'roksa.pl',
  'odloty.pl',
  'erodate.pl',
  'zbiornik.com',
];

const CATEGORY_LABELS = {
  profanity: 'wulgaryzmy',
  insult: 'wyzwiska lub mowa nienawiści',
  nudity: 'treści erotyczne, nagość lub materiały 18+',
  image: 'niedozwolony link lub obraz (treści 18+ / nagość)',
};

/**
 * Checks a single text string for profanity, insults, or nudity/NSFW keywords.
 * @param {string} text
 * @returns {{ ok: boolean, category?: string, reason?: string, match?: string }}
 */
function checkText(text) {
  if (!text || typeof text !== 'string' || !text.trim()) {
    return { ok: true };
  }

  const plain = normalizePlain(text);
  const normalized = normalizeText(text);
  const obfuscated = normalizeObfuscated(text);

  const checks = [
    { category: 'profanity', patterns: PROFANITY_PATTERNS, target: normalized },
    { category: 'profanity', patterns: OBFUSCATED_STEMS, target: obfuscated },
    { category: 'insult', patterns: INSULT_PATTERNS, target: normalized },
    { category: 'nudity', patterns: NUDITY_NSFW_PATTERNS, target: plain },
    { category: 'nudity', patterns: NUDITY_NSFW_PATTERNS, target: normalized },
  ];

  for (const { category, patterns, target } of checks) {
    for (const pattern of patterns) {
      const m = target.match(pattern);
      if (m) {
        return {
          ok: false,
          category,
          reason: `Wykryto niedozwolone treści (${CATEGORY_LABELS[category]}). Prosimy o zachowanie kultury i publikowanie wyłącznie bezpiecznych treści.`,
          match: m[0],
        };
      }
    }
  }

  return { ok: true };
}

/**
 * Checks an image URL (or data:image URI) for NSFW domains or keywords.
 * @param {string} url
 * @returns {{ ok: boolean, category?: string, reason?: string }}
 */
function checkImageUrl(url) {
  if (!url || typeof url !== 'string' || !url.trim()) {
    return { ok: true };
  }

  const trimmed = url.trim();

  // Allow safe data:image/* URIs (must be actual image mime types, not html/svg scripts)
  if (trimmed.startsWith('data:')) {
    if (!/^data:image\/(jpeg|jpg|png|webp|gif);base64,/i.test(trimmed)) {
      return {
        ok: false,
        category: 'image',
        reason: 'Niedozwolony format obrazu. Obsługiwane są tylko obrazy JPG, PNG, WEBP oraz GIF.',
      };
    }
    return { ok: true };
  }

  const lower = trimmed.toLowerCase();

  // Check blocked adult domains
  for (const domain of BLOCKED_IMAGE_DOMAINS) {
    if (lower.includes(domain)) {
      return {
        ok: false,
        category: 'image',
        reason: `Wykryto niedozwolony adres obrazu (${CATEGORY_LABELS.image}).`,
      };
    }
  }

  // Check URL path/query for NSFW keywords
  const textCheck = checkText(lower.replace(/[\/_\-?&=]+/g, ' '));
  if (!textCheck.ok) {
    return {
      ok: false,
      category: 'image',
      reason: `Wykryto niedozwolony adres obrazu (${CATEGORY_LABELS.image}).`,
    };
  }

  return { ok: true };
}

/**
 * Checks a dictionary of named text fields and optional image URL fields.
 * @param {Record<string, string|null|undefined>} textFields
 * @param {Record<string, string|null|undefined>} [imageFields]
 * @returns {{ ok: boolean, field?: string, category?: string, reason?: string }}
 */
function moderatePayload(textFields = {}, imageFields = {}) {
  for (const [field, value] of Object.entries(textFields)) {
    if (typeof value === 'string' && value.trim()) {
      const result = checkText(value);
      if (!result.ok) {
        return { ...result, field };
      }
    }
  }

  for (const [field, value] of Object.entries(imageFields)) {
    if (typeof value === 'string' && value.trim()) {
      const result = checkImageUrl(value);
      if (!result.ok) {
        return { ...result, field };
      }
    }
  }

  return { ok: true };
}

/**
 * Optional external image moderation (Sightengine) if env vars are configured.
 * Falls back to { ok: true } if not configured or if network error occurs.
 */
async function checkImageWithExternalApiIfConfigured(url) {
  const apiUser = process.env.SIGHTENGINE_USER;
  const apiSecret = process.env.SIGHTENGINE_SECRET;
  if (!apiUser || !apiSecret || !url || !/^https?:\/\//i.test(url)) {
    return { ok: true };
  }

  try {
    const endpoint = new URL('https://api.sightengine.com/1.0/check.json');
    endpoint.searchParams.set('url', url);
    endpoint.searchParams.set('models', 'nudity-2.1,offensive');
    endpoint.searchParams.set('api_user', apiUser);
    endpoint.searchParams.set('api_secret', apiSecret);

    const response = await fetch(endpoint.toString(), { signal: AbortSignal.timeout(4000) });
    if (!response.ok) return { ok: true };
    const data = await response.json();

    const nudity = data.nudity || {};
    const offensive = data.offensive || {};
    const nudityScore = Math.max(
      nudity.sexual_activity || 0,
      nudity.sexual_display || 0,
      nudity.erotica || 0,
      nudity.very_suggestive || 0
    );
    const offensiveScore = offensive.prob || 0;

    if (nudityScore > 0.6 || offensiveScore > 0.7) {
      return {
        ok: false,
        category: 'image',
        reason: 'Obraz został zablokowany przez automatyczny filtr bezpieczeństwa (nagość lub treści obraźliwe).',
      };
    }
  } catch (_) {
    // Fail open if external moderation API is unreachable
  }
  return { ok: true };
}

module.exports = {
  normalizeText,
  normalizeObfuscated,
  checkText,
  checkImageUrl,
  moderatePayload,
  checkImageWithExternalApiIfConfigured,
};
