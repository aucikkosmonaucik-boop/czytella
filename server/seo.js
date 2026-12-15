const {
  escapeXml,
  normalizeIsbnToGtin,
  resolveImageLink,
} = require('./merchantFeed');

const MAX_SITEMAP_URLS = 45000;

function formatIsoDate(value, fallbackDate = new Date()) {
  if (value) {
    const parsed = new Date(value);
    if (!Number.isNaN(parsed.getTime())) {
      return parsed.toISOString().slice(0, 10);
    }
  }
  return fallbackDate.toISOString().slice(0, 10);
}

function buildListingCanonicalUrl(listingId, baseUrl = 'https://czytella.pl') {
  const cleanBase = String(baseUrl || 'https://czytella.pl').replace(/\/$/, '');
  return `${cleanBase}/ogloszenie/${encodeURIComponent(String(listingId || '').trim())}`;
}

function mapConditionToSchemaOrg(condition) {
  const normalized = String(condition || '').trim().toLowerCase();
  if (normalized === 'new' || normalized === 'nowa') {
    return 'https://schema.org/NewCondition';
  }
  if (normalized === 'refurbished') {
    return 'https://schema.org/RefurbishedCondition';
  }
  return 'https://schema.org/UsedCondition';
}

function buildSitemapXml(listings = [], options = {}) {
  const baseUrl = String(options.baseUrl || 'https://czytella.pl').replace(/\/$/, '');
  const now = options.now instanceof Date ? options.now : new Date();
  const todayStr = formatIsoDate(now, now);

  const lines = [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"',
    '        xmlns:image="http://www.google.com/schemas/sitemap-image/1.1">',
    '  <url>',
    `    <loc>${escapeXml(`${baseUrl}/`)}</loc>`,
    `    <lastmod>${todayStr}</lastmod>`,
    '    <changefreq>daily</changefreq>',
    '    <priority>1.0</priority>',
    '    <image:image>',
    `      <image:loc>${escapeXml(`${baseUrl}/icons/og-image.png`)}</image:loc>`,
    '      <image:title>Czytella – Marketplace Książek: Kupno, Sprzedaż i Wymiana</image:title>',
    '      <image:caption>Platforma Czytella – książki, skaner ISBN, InPost i bezpieczny czat</image:caption>',
    '    </image:image>',
    '  </url>',
    '  <url>',
    `    <loc>${escapeXml(`${baseUrl}/zasady-zwrotow`)}</loc>`,
    `    <lastmod>${todayStr}</lastmod>`,
    '    <changefreq>monthly</changefreq>',
    '    <priority>0.4</priority>',
    '  </url>',
  ];

  const activeListings = (Array.isArray(listings) ? listings : [])
    .filter((l) => l && l.id && !l.isSold)
    .slice(0, MAX_SITEMAP_URLS);

  for (const listing of activeListings) {
    const book = listing.book || {};
    const title = String(book.title || listing.title || 'Książka').trim();
    const author = String(book.author || listing.author || '').trim();
    const coverUrl = book.coverUrl || listing.coverUrl || '';
    const loc = buildListingCanonicalUrl(listing.id, baseUrl);
    const lastmod = formatIsoDate(listing.updatedAt || listing.createdAt, now);
    const imageLoc = resolveImageLink(coverUrl, listing.id, baseUrl);
    const imageTitle = author ? `${title} – ${author}` : title;

    lines.push('  <url>');
    lines.push(`    <loc>${escapeXml(loc)}</loc>`);
    lines.push(`    <lastmod>${lastmod}</lastmod>`);
    lines.push('    <changefreq>weekly</changefreq>');
    lines.push('    <priority>0.8</priority>');
    lines.push('    <image:image>');
    lines.push(`      <image:loc>${escapeXml(imageLoc)}</image:loc>`);
    lines.push(`      <image:title>${escapeXml(imageTitle)}</image:title>`);
    lines.push('    </image:image>');
    lines.push('  </url>');
  }

  lines.push('</urlset>');
  return lines.join('\n');
}

function buildListingJsonLd(listing, options = {}) {
  const baseUrl = String(options.baseUrl || 'https://czytella.pl').replace(/\/$/, '');
  const book = (listing && listing.book) || {};
  const id = String(listing?.id || '').trim();
  const pageUrl = options.pageUrl || buildListingCanonicalUrl(id, baseUrl);

  const title = String(book.title || listing?.title || 'Książka').trim();
  const author = String(book.author || listing?.author || 'Nieznany autor').trim();
  const description = String(
    book.description || listing?.description || `${title} – ${author} w Czytelli.`
  ).trim();
  const category = String(book.category || listing?.category || '').trim();
  const isbn = normalizeIsbnToGtin(book.isbn || listing?.isbn);
  const coverUrl = book.coverUrl || listing?.coverUrl || '';
  const imageUrl = options.imageUrl || resolveImageLink(coverUrl, id, baseUrl);
  const condition = book.condition || listing?.condition || 'good';
  const sellerName = String(listing?.sellerName || 'Czytelnik Czytella').trim();
  const isSold = Boolean(listing?.isSold);
  const quantity = Number(listing?.quantity);
  const inStock = !isSold && (!Number.isFinite(quantity) || quantity > 0);

  const rawPrice =
    listing?.type === 'auction'
      ? Number(listing?.currentBid ?? listing?.startingPrice ?? listing?.price)
      : Number(listing?.price);

  const productNode = {
    '@type': ['Product', 'Book'],
    '@id': `${pageUrl}#book`,
    name: title,
    url: pageUrl,
    image: imageUrl,
    description,
    inLanguage: 'pl',
    author: {
      '@type': 'Person',
      name: author,
    },
  };

  if (category) {
    productNode.genre = category;
    productNode.category = category;
  }
  if (isbn) {
    productNode.isbn = isbn;
    if (isbn.length === 13) {
      productNode.gtin13 = isbn;
    }
  }
  if (book.pageCount && Number(book.pageCount) > 0) {
    productNode.numberOfPages = Number(book.pageCount);
  }
  if (book.publishedYear && Number(book.publishedYear) > 0) {
    productNode.datePublished = String(book.publishedYear);
  }

  const offer = {
    '@type': 'Offer',
    url: pageUrl,
    priceCurrency: 'PLN',
    availability: inStock
      ? 'https://schema.org/InStock'
      : 'https://schema.org/OutOfStock',
    itemCondition: mapConditionToSchemaOrg(condition),
    seller: {
      '@type': 'Person',
      name: sellerName,
    },
  };

  if (Number.isFinite(rawPrice) && rawPrice > 0) {
    offer.price = rawPrice.toFixed(2);
  } else if (listing?.type === 'exchange') {
    offer.price = '0.00';
  }

  productNode.offers = offer;

  const breadcrumbNode = {
    '@type': 'BreadcrumbList',
    itemListElement: [
      {
        '@type': 'ListItem',
        position: 1,
        name: 'Czytella',
        item: `${baseUrl}/`,
      },
      {
        '@type': 'ListItem',
        position: 2,
        name: title,
        item: pageUrl,
      },
    ],
  };

  return {
    '@context': 'https://schema.org',
    '@graph': [productNode, breadcrumbNode],
  };
}

function serializeJsonLdSafe(data) {
  return JSON.stringify(data)
    .replace(/</g, '\\u003c')
    .replace(/>/g, '\\u003e')
    .replace(/&/g, '\\u0026')
    .replace(/\u2028/g, '\\u2028')
    .replace(/\u2029/g, '\\u2029');
}

function injectSeoIntoHtml(html, { canonicalUrl, jsonLd } = {}) {
  let updated = String(html || '');

  if (canonicalUrl) {
    const safeCanonical = String(canonicalUrl)
      .replace(/&/g, '&amp;')
      .replace(/"/g, '&quot;');
    if (/<link\s+rel=["']canonical["'][^>]*>/i.test(updated)) {
      updated = updated.replace(
        /<link\s+rel=["']canonical["'][^>]*>/i,
        `<link rel="canonical" href="${safeCanonical}">`
      );
    } else if (/<\/head>/i.test(updated)) {
      updated = updated.replace(
        /<\/head>/i,
        `  <link rel="canonical" href="${safeCanonical}">\n</head>`
      );
    }
  }

  if (jsonLd) {
    const scriptTag = `<script type="application/ld+json" id="czytella-listing-jsonld">${serializeJsonLdSafe(jsonLd)}</script>`;
    if (/<\/head>/i.test(updated)) {
      updated = updated.replace(/<\/head>/i, `  ${scriptTag}\n</head>`);
    } else {
      updated += `\n${scriptTag}`;
    }
  }

  return updated;
}

module.exports = {
  buildListingCanonicalUrl,
  mapConditionToSchemaOrg,
  buildSitemapXml,
  buildListingJsonLd,
  serializeJsonLdSafe,
  injectSeoIntoHtml,
};
