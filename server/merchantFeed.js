const CONDITION_LABELS_PL = {
  new: 'Nowa',
  asNew: 'Jak nowa',
  veryGood: 'Bardzo dobry',
  good: 'Dobry',
  acceptable: 'Ślady używania',
};

/**
 * Strips invalid XML 1.0 control characters and escapes XML entities.
 * @param {unknown} value
 * @returns {string}
 */
function escapeXml(value) {
  if (value == null) return '';
  return String(value)
    // eslint-disable-next-line no-control-regex
    .replace(/[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]/g, '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

/**
 * Truncates text to maxLen characters cleanly.
 * @param {string} text
 * @param {number} maxLen
 * @returns {string}
 */
function truncateText(text, maxLen) {
  const clean = String(text || '').trim();
  if (clean.length <= maxLen) return clean;
  return `${clean.slice(0, Math.max(0, maxLen - 1)).trimEnd()}…`;
}

/**
 * Normalizes an ISBN string for Google Merchant Center g:gtin (10 or 13 chars).
 * @param {unknown} isbn
 * @returns {string|null}
 */
function normalizeIsbnToGtin(isbn) {
  if (!isbn) return null;
  const cleaned = String(isbn).replace(/[^0-9xX]/g, '').toUpperCase();
  if (/^\d{13}$/.test(cleaned) || /^\d{9}[\dX]$/.test(cleaned)) {
    return cleaned;
  }
  return null;
}

/**
 * Maps Czytella book condition values to Google Merchant Center g:condition values.
 * @param {unknown} condition
 * @returns {'new'|'used'|'refurbished'}
 */
function mapConditionToGmc(condition) {
  const normalized = String(condition || '').trim().toLowerCase();
  if (normalized === 'new' || normalized === 'nowa') return 'new';
  if (normalized === 'refurbished') return 'refurbished';
  return 'used';
}

/**
 * Resolves the public base URL from Express request headers or fallback.
 * @param {import('express').Request} req
 * @param {string} [fallbackUrl]
 * @returns {string}
 */
function resolveBaseUrl(req, fallbackUrl = 'https://czytella.pl') {
  if (!req) return fallbackUrl.replace(/\/$/, '');
  const forwardedProto = req.headers?.['x-forwarded-proto'];
  const protocol = forwardedProto
    ? String(forwardedProto).split(',')[0].trim()
    : (req.secure ? 'https' : 'http');
  const forwardedHost = req.headers?.['x-forwarded-host'];
  const host = forwardedHost
    ? String(forwardedHost).split(',')[0].trim()
    : (typeof req.get === 'function' ? req.get('host') : req.headers?.host) || '';

  if (!host || host.includes('railway.app')) {
    return fallbackUrl.replace(/\/$/, '');
  }
  return `${protocol}://${host}`.replace(/\/$/, '');
}

/**
 * Resolves a crawlable HTTPS/HTTP image URL for Google Merchant Center.
 * Base64 data URIs are routed through /api/listings/:id/cover.
 * @param {string|null|undefined} coverUrl
 * @param {string} listingId
 * @param {string} baseUrl
 * @returns {string}
 */
function resolveImageLink(coverUrl, listingId, baseUrl) {
  const raw = String(coverUrl || '').trim();
  if (raw.startsWith('https://') || raw.startsWith('http://')) {
    return raw;
  }
  if (raw.startsWith('//')) {
    return `https:${raw}`;
  }
  if (raw.startsWith('data:image/')) {
    return `${baseUrl}/api/listings/${encodeURIComponent(listingId)}/cover`;
  }
  return `${baseUrl}/icons/og-image.png`;
}

/**
 * Builds an RSS 2.0 XML product feed compatible with Google Merchant Center.
 * Includes only active, non-auction listings with a positive fixed price.
 *
 * @param {Array<Record<string, any>>} listings
 * @param {{ baseUrl?: string, title?: string, description?: string }} [options]
 * @returns {string}
 */
function buildMerchantFeedXml(listings, options = {}) {
  const baseUrl = (options.baseUrl || 'https://czytella.pl').replace(/\/$/, '');
  const channelTitle = options.title || 'Czytella – Książki';
  const channelDescription =
    options.description || 'Katalog książek dostępnych do zakupu w serwisie Czytella';

  const itemsXml = (Array.isArray(listings) ? listings : [])
    .filter((item) => {
      if (!item || !item.id) return false;
      if (item.isSold === true) return false;
      if (item.isAuction === true) return false;
      if (item.type === 'exchange') return false;
      const priceNum = Number(item.price);
      return Number.isFinite(priceNum) && priceNum > 0;
    })
    .map((item) => {
      const book = item.book || {};
      const id = String(item.id).trim();
      const rawTitle = String(book.title || item.title || 'Książka').trim();
      const rawAuthor = String(book.author || item.author || '').trim();
      const fullTitle = truncateText(
        rawAuthor && rawAuthor !== 'Autor nieznany' ? `${rawTitle} – ${rawAuthor}` : rawTitle,
        150
      );

      const conditionKey = book.condition || item.condition || 'veryGood';
      const conditionLabel = CONDITION_LABELS_PL[conditionKey] || 'Dobry';
      const city = String(item.city || 'Polska').trim();
      const rawDesc = String(book.description || item.description || '').trim();
      const descriptionText = truncateText(
        rawDesc || `${fullTitle}. Stan: ${conditionLabel}. Lokalizacja: ${city}.`,
        5000
      );

      const productLink = `${baseUrl}/?listing=${encodeURIComponent(id)}`;
      const imageLink = resolveImageLink(book.coverUrl || item.coverUrl, id, baseUrl);
      const priceFormatted = `${Number(item.price).toFixed(2)} PLN`;
      const gmcCondition = mapConditionToGmc(conditionKey);
      const gtin = normalizeIsbnToGtin(book.isbn || item.isbn);
      const category = String(book.category || item.category || '').trim();

      const lines = [
        '    <item>',
        `      <g:id>${escapeXml(truncateText(id, 50))}</g:id>`,
        `      <g:title>${escapeXml(fullTitle)}</g:title>`,
        `      <g:description>${escapeXml(descriptionText)}</g:description>`,
        `      <g:link>${escapeXml(productLink)}</g:link>`,
        `      <g:image_link>${escapeXml(imageLink)}</g:image_link>`,
        '      <g:availability>in_stock</g:availability>',
        `      <g:price>${escapeXml(priceFormatted)}</g:price>`,
        `      <g:condition>${escapeXml(gmcCondition)}</g:condition>`,
        '      <g:google_product_category>784</g:google_product_category>',
      ];

      if (category) {
        lines.push(`      <g:product_type>${escapeXml(`Książki > ${category}`)}</g:product_type>`);
      }

      if (rawAuthor && rawAuthor !== 'Autor nieznany') {
        lines.push(`      <g:brand>${escapeXml(truncateText(rawAuthor, 70))}</g:brand>`);
      }

      if (gtin) {
        lines.push(`      <g:gtin>${escapeXml(gtin)}</g:gtin>`);
      } else {
        lines.push('      <g:identifier_exists>no</g:identifier_exists>');
      }

      lines.push('    </item>');
      return lines.join('\n');
    })
    .join('\n');

  return [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<rss xmlns:g="http://base.google.com/ns/1.0" version="2.0">',
    '  <channel>',
    `    <title>${escapeXml(channelTitle)}</title>`,
    `    <link>${escapeXml(baseUrl)}</link>`,
    `    <description>${escapeXml(channelDescription)}</description>`,
    itemsXml,
    '  </channel>',
    '</rss>',
    '',
  ]
    .filter((line) => line !== '')
    .join('\n');
}

module.exports = {
  escapeXml,
  normalizeIsbnToGtin,
  mapConditionToGmc,
  resolveBaseUrl,
  resolveImageLink,
  buildMerchantFeedXml,
};
