const test = require('node:test');
const assert = require('node:assert/strict');
const {
  buildListingCanonicalUrl,
  mapConditionToSchemaOrg,
  buildSitemapXml,
  buildListingJsonLd,
  serializeJsonLdSafe,
  injectSeoIntoHtml,
} = require('./seo');

test('buildListingCanonicalUrl builds clean /ogloszenie/:id URL', () => {
  assert.equal(
    buildListingCanonicalUrl('book 123', 'https://czytella.pl/'),
    'https://czytella.pl/ogloszenie/book%20123'
  );
});

test('mapConditionToSchemaOrg maps book conditions to Schema.org URIs', () => {
  assert.equal(mapConditionToSchemaOrg('new'), 'https://schema.org/NewCondition');
  assert.equal(mapConditionToSchemaOrg('asNew'), 'https://schema.org/UsedCondition');
  assert.equal(mapConditionToSchemaOrg('good'), 'https://schema.org/UsedCondition');
});

test('buildSitemapXml includes homepage, return policy, and active listings only', () => {
  const xml = buildSitemapXml(
    [
      {
        id: 'l-1',
        title: 'Solaris & Golem',
        author: 'Stanisław Lem',
        coverUrl: 'https://example.com/solaris.jpg',
        createdAt: '2026-10-01T10:00:00.000Z',
        isSold: false,
      },
      {
        id: 'l-sold',
        title: 'Sprzedana książka',
        author: 'Autor',
        isSold: true,
      },
    ],
    { baseUrl: 'https://czytella.pl', now: new Date('2026-12-15T12:00:00Z') }
  );

  assert.ok(xml.includes('<loc>https://czytella.pl/</loc>'));
  assert.ok(xml.includes('<loc>https://czytella.pl/zasady-zwrotow</loc>'));
  assert.ok(xml.includes('<loc>https://czytella.pl/ogloszenie/l-1</loc>'));
  assert.ok(xml.includes('<lastmod>2026-10-01</lastmod>'));
  assert.ok(xml.includes('Solaris &amp; Golem'));
  assert.ok(!xml.includes('l-sold'));
});

test('buildListingJsonLd generates valid Book/Product + Offer + BreadcrumbList schema', () => {
  const jsonLd = buildListingJsonLd(
    {
      id: 'l-42',
      type: 'sale',
      price: 34.5,
      sellerName: 'Anna K.',
      isSold: false,
      quantity: 2,
      book: {
        title: 'Lód',
        author: 'Jacek Dukaj',
        isbn: '978-83-08-04123-9',
        category: 'Fantastyka',
        condition: 'veryGood',
        description: 'Wydanie w twardej oprawie.',
        pageCount: 1054,
        publishedYear: 2007,
        coverUrl: 'https://cdn.example.com/lod.jpg',
      },
    },
    { baseUrl: 'https://czytella.pl' }
  );

  assert.equal(jsonLd['@context'], 'https://schema.org');
  assert.equal(jsonLd['@graph'].length, 2);

  const product = jsonLd['@graph'][0];
  assert.deepEqual(product['@type'], ['Product', 'Book']);
  assert.equal(product.name, 'Lód');
  assert.equal(product.author.name, 'Jacek Dukaj');
  assert.equal(product.isbn, '9788308041239');
  assert.equal(product.gtin13, '9788308041239');
  assert.equal(product.offers.price, '34.50');
  assert.equal(product.offers.priceCurrency, 'PLN');
  assert.equal(product.offers.availability, 'https://schema.org/InStock');
  assert.equal(product.offers.itemCondition, 'https://schema.org/UsedCondition');

  const breadcrumb = jsonLd['@graph'][1];
  assert.equal(breadcrumb['@type'], 'BreadcrumbList');
  assert.equal(breadcrumb.itemListElement.length, 2);
});

test('serializeJsonLdSafe escapes closing script tags to prevent XSS', () => {
  const out = serializeJsonLdSafe({ name: '</script><script>alert(1)</script>' });
  assert.ok(!out.includes('</script>'));
  assert.ok(out.includes('\\u003c/script\\u003e'));
});

test('injectSeoIntoHtml updates canonical link and inserts JSON-LD script before </head>', () => {
  const html =
    '<html><head><link rel="canonical" href="https://czytella.pl/"></head><body></body></html>';
  const result = injectSeoIntoHtml(html, {
    canonicalUrl: 'https://czytella.pl/ogloszenie/l-42',
    jsonLd: { '@context': 'https://schema.org', '@type': 'Book', name: 'Test' },
  });

  assert.ok(result.includes('<link rel="canonical" href="https://czytella.pl/ogloszenie/l-42">'));
  assert.ok(result.includes('<script type="application/ld+json" id="czytella-listing-jsonld">'));
  assert.ok(result.indexOf('czytella-listing-jsonld') < result.indexOf('</head>'));
});
