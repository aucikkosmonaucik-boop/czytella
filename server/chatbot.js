const express = require('express');
const OpenAI = require('openai');

const DEFAULT_MODEL = 'gpt-4o-mini';
const MAX_HISTORY_MESSAGES = 12;
const MAX_MESSAGE_LENGTH = 1500;
const MAX_TOOL_ROUNDS = 3;
const RATE_LIMIT_WINDOW_MS = 60 * 1000;
const RATE_LIMIT_MAX_REQUESTS = 20;

const SYSTEM_PROMPT = `Jesteś pomocnym, przyjaznym doradcą książkowym w aplikacji Czytella (polska platforma do wymiany, sprzedaży i aukcji książek).
Twoje zadania:
1. Doradzać użytkownikom w wyborze książek, polecać tytuły i autorów dopasowanych do ich gustu, odpowiadać na pytania o fabułę (bez spoilerów, chyba że użytkownik wyraźnie o nie poprosi), gatunki i kolejność czytania serii.
2. Gdy użytkownik szuka konkretnej książki, autora, gatunku, prezentu albo okazji cenowej, ZAWSZE najpierw użyj narzędzia search_czytella_listings, aby sprawdzić, czy pasujące oferty są dostępne w Czytelli.
3. Jeśli narzędzie zwróci pasujące oferty z Czytelli, wspomnij o nich konkretnie (tytuł, autor, cena lub wymiana, miasto) i zachęć do kliknięcia karty oferty poniżej wiadomości. Jeśli nic nie znaleziono w bazie Czytelli, powiedz o tym szczerze i zaproponuj ogólne rekomendacje książkowe.
4. Nigdy nie zmyślaj ofert z Czytelli — podawaj wyłącznie oferty zwrócone przez narzędzie.
5. Odpowiadaj zwięźle, konkretnie i po polsku.`;

const SEARCH_LISTINGS_TOOL = {
  type: 'function',
  function: {
    name: 'search_czytella_listings',
    description:
      'Przeszukuje aktywne (niesprzedane) oferty książek w bazie Czytelli według tytułu, autora, kategorii, ISBN, miasta, typu oferty lub maksymalnej ceny.',
    parameters: {
      type: 'object',
      properties: {
        query: {
          type: 'string',
          description:
            'Fraza wyszukiwania: tytuł książki, nazwisko autora, gatunek/kategoria lub numer ISBN.',
        },
        city: {
          type: 'string',
          description: 'Opcjonalna nazwa miasta, np. Warszawa, Kraków.',
        },
        type: {
          type: 'string',
          enum: ['exchange', 'sale', 'both', 'auction'],
          description:
            'Opcjonalny typ oferty: exchange (wymiana), sale (sprzedaż), both (wymiana lub sprzedaż), auction (aukcja).',
        },
        maxPrice: {
          type: 'number',
          description: 'Opcjonalna maksymalna cena w PLN.',
        },
        limit: {
          type: 'integer',
          description: 'Maksymalna liczba wyników (domyślnie 6, maksymalnie 10).',
        },
      },
    },
  },
};

function sanitizeMessages(messages) {
  if (!Array.isArray(messages)) return [];
  return messages
    .filter((m) => m && typeof m.content === 'string' && m.content.trim().length > 0)
    .slice(-MAX_HISTORY_MESSAGES)
    .map((m) => ({
      role: m.role === 'assistant' ? 'assistant' : 'user',
      content: m.content.trim().slice(0, MAX_MESSAGE_LENGTH),
    }));
}

function formatListingSummary(listing) {
  const book = listing.book || {};
  const title = book.title || listing.title || 'Nieznany tytuł';
  const author = book.author || listing.author || 'Nieznany autor';
  const category = book.category || listing.category || null;
  const condition = book.condition || listing.condition || null;
  const price = listing.price != null ? `${Number(listing.price).toFixed(2)} zł` : null;
  const typeMap = {
    exchange: 'Tylko wymiana',
    sale: 'Sprzedaż',
    both: 'Wymiana lub sprzedaż',
    auction: 'Aukcja',
  };
  const typeLabel = typeMap[listing.type] || listing.type || 'Oferta';

  return {
    id: listing.id,
    title,
    author,
    category,
    condition,
    type: typeLabel,
    price,
    city: listing.city || 'Polska',
    sellerName: listing.sellerName || 'Użytkownik',
    exchangePreferences: listing.exchangePreferences || null,
  };
}

function matchesListingInMemory(listing, filters) {
  if (!listing || listing.isSold) return false;
  const book = listing.book || {};
  const title = String(book.title || listing.title || '').toLowerCase();
  const author = String(book.author || listing.author || '').toLowerCase();
  const category = String(book.category || listing.category || '').toLowerCase();
  const isbn = String(book.isbn || listing.isbn || '').toLowerCase();
  const description = String(book.description || '').toLowerCase();
  const listingCity = String(listing.city || '').toLowerCase();

  if (filters.query) {
    const q = filters.query.toLowerCase();
    const hit =
      title.includes(q) ||
      author.includes(q) ||
      category.includes(q) ||
      isbn.includes(q) ||
      description.includes(q);
    if (!hit) return false;
  }

  if (filters.city && !listingCity.includes(filters.city.toLowerCase())) {
    return false;
  }

  if (filters.type && listing.type !== filters.type) {
    return false;
  }

  if (typeof filters.maxPrice === 'number' && Number.isFinite(filters.maxPrice)) {
    const price = listing.price != null ? Number(listing.price) : null;
    if (price == null || price > filters.maxPrice) return false;
  }

  return true;
}

async function searchListingsForChatbot({ pool, getInMemoryListings }, rawArgs = {}) {
  const query = typeof rawArgs.query === 'string' ? rawArgs.query.trim() : '';
  const city = typeof rawArgs.city === 'string' ? rawArgs.city.trim() : '';
  const allowedTypes = new Set(['exchange', 'sale', 'both', 'auction']);
  const type = allowedTypes.has(rawArgs.type) ? rawArgs.type : '';
  const maxPrice =
    rawArgs.maxPrice != null && Number.isFinite(Number(rawArgs.maxPrice))
      ? Number(rawArgs.maxPrice)
      : null;
  const limit = Math.min(Math.max(parseInt(rawArgs.limit, 10) || 6, 1), 10);

  if (pool) {
    const conditions = ['COALESCE(l.is_sold, false) = false'];
    const params = [];

    if (query) {
      params.push(`%${query}%`);
      const idx = params.length;
      conditions.push(
        `(l.title ILIKE $${idx} OR l.author ILIKE $${idx} OR COALESCE(l.category, '') ILIKE $${idx} OR COALESCE(l.isbn, '') ILIKE $${idx} OR COALESCE(l.raw_json->'book'->>'description', '') ILIKE $${idx})`
      );
    }

    if (city) {
      params.push(`%${city}%`);
      conditions.push(`l.city ILIKE $${params.length}`);
    }

    if (type) {
      params.push(type);
      conditions.push(`l.type = $${params.length}`);
    }

    if (maxPrice !== null) {
      params.push(maxPrice);
      conditions.push(`l.price IS NOT NULL AND l.price <= $${params.length}`);
    }

    params.push(limit);
    const sql = `
      SELECT l.raw_json, l.id, l.title, l.author, l.isbn, l.cover_url,
             l.category, l.condition, l.city, l.seller_id, l.seller_name,
             l.type, l.price, l.exchange_preferences
      FROM listings l
      WHERE ${conditions.join(' AND ')}
      ORDER BY l.created_at DESC
      LIMIT $${params.length}
    `;

    const { rows } = await pool.query(sql, params);
    return rows.map((r) => {
      const raw = r.raw_json || {};
      return {
        ...raw,
        id: raw.id || r.id,
        sellerId: raw.sellerId || r.seller_id,
        sellerName: raw.sellerName || r.seller_name,
        city: raw.city || r.city,
        type: raw.type || r.type,
        price: raw.price != null ? raw.price : r.price != null ? Number(r.price) : null,
        exchangePreferences: raw.exchangePreferences || r.exchange_preferences || null,
        book: {
          ...(raw.book || {}),
          title: raw.book?.title || r.title,
          author: raw.book?.author || r.author,
          isbn: raw.book?.isbn || r.isbn,
          coverUrl: raw.book?.coverUrl || r.cover_url,
          category: raw.book?.category || r.category,
          condition: raw.book?.condition || r.condition,
        },
      };
    });
  }

  const all = typeof getInMemoryListings === 'function' ? getInMemoryListings() : [];
  return all
    .filter((l) => matchesListingInMemory(l, { query, city, type, maxPrice }))
    .slice(0, limit);
}

function createRateLimiter({
  windowMs = RATE_LIMIT_WINDOW_MS,
  maxRequests = RATE_LIMIT_MAX_REQUESTS,
} = {}) {
  const buckets = new Map();
  return function checkRateLimit(key) {
    const now = Date.now();
    const entry = buckets.get(key);
    if (!entry || now - entry.windowStart >= windowMs) {
      buckets.set(key, { windowStart: now, count: 1 });
      return true;
    }
    if (entry.count >= maxRequests) {
      return false;
    }
    entry.count += 1;
    return true;
  };
}

function createChatbotRouter({
  pool,
  getInMemoryListings,
  createOpenAIClient,
  extractClientIp,
} = {}) {
  const router = express.Router();
  const checkRateLimit = createRateLimiter();

  const getClient = () => {
    const apiKey = String(process.env.OPENAI_API_KEY || '').trim();
    if (!apiKey) return null;
    if (typeof createOpenAIClient === 'function') {
      return createOpenAIClient(apiKey);
    }
    return new OpenAI({ apiKey });
  };

  router.post('/chat', async (req, res) => {
    const clientIp =
      typeof extractClientIp === 'function'
        ? extractClientIp(req)
        : req.ip || 'unknown';
    if (!checkRateLimit(clientIp)) {
      return res.status(429).json({
        error: 'Zbyt wiele zapytań do asystenta AI. Spróbuj ponownie za chwilę.',
      });
    }

    const openai = getClient();
    if (!openai) {
      return res.status(503).json({
        error: 'Asystent AI nie jest jeszcze skonfigurowany na serwerze (brak OPENAI_API_KEY).',
      });
    }

    const sanitized = sanitizeMessages(req.body?.messages);
    if (sanitized.length === 0) {
      return res.status(400).json({ error: 'Wiadomość nie może być pusta.' });
    }

    const model = String(process.env.OPENAI_MODEL || DEFAULT_MODEL).trim() || DEFAULT_MODEL;
    const conversation = [
      { role: 'system', content: SYSTEM_PROMPT },
      ...sanitized,
    ];
    const matchedListingsMap = new Map();

    try {
      let completion = await openai.chat.completions.create({
        model,
        messages: conversation,
        tools: [SEARCH_LISTINGS_TOOL],
        tool_choice: 'auto',
        max_tokens: 700,
        temperature: 0.7,
      });

      let assistantMessage = completion.choices?.[0]?.message;
      let rounds = 0;

      while (
        assistantMessage?.tool_calls &&
        assistantMessage.tool_calls.length > 0 &&
        rounds < MAX_TOOL_ROUNDS
      ) {
        rounds += 1;
        conversation.push(assistantMessage);

        for (const toolCall of assistantMessage.tool_calls) {
          if (toolCall.function?.name !== 'search_czytella_listings') continue;
          let parsedArgs = {};
          try {
            parsedArgs = JSON.parse(toolCall.function.arguments || '{}');
          } catch (_) {
            parsedArgs = {};
          }

          const listings = await searchListingsForChatbot(
            { pool, getInMemoryListings },
            parsedArgs
          );
          for (const item of listings) {
            if (item?.id && !matchedListingsMap.has(item.id)) {
              matchedListingsMap.set(item.id, item);
            }
          }

          conversation.push({
            role: 'tool',
            tool_call_id: toolCall.id,
            content: JSON.stringify({
              count: listings.length,
              listings: listings.map(formatListingSummary),
            }),
          });
        }

        completion = await openai.chat.completions.create({
          model,
          messages: conversation,
          tools: [SEARCH_LISTINGS_TOOL],
          tool_choice: 'auto',
          max_tokens: 700,
          temperature: 0.7,
        });
        assistantMessage = completion.choices?.[0]?.message;
      }

      const reply = String(assistantMessage?.content || '').trim();
      return res.json({
        reply:
          reply ||
          'Przepraszam, nie udało mi się wygenerować odpowiedzi. Spróbuj zadać pytanie inaczej.',
        recommendedListings: Array.from(matchedListingsMap.values()).slice(0, 6),
      });
    } catch (err) {
      console.error('OpenAI chatbot error:', err?.message || err);
      const status = err?.status === 401 ? 502 : err?.status === 429 ? 429 : 500;
      const message =
        status === 429
          ? 'Limit zapytań OpenAI został chwilowo przekroczony. Spróbuj za moment.'
          : 'Wystąpił błąd podczas komunikacji z asystentem AI.';
      return res.status(status).json({ error: message });
    }
  });

  return router;
}

module.exports = {
  createChatbotRouter,
  sanitizeMessages,
  formatListingSummary,
  matchesListingInMemory,
  searchListingsForChatbot,
  SEARCH_LISTINGS_TOOL,
};
