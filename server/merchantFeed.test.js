const test = require('node:test');
const assert = require('node:assert/strict');
const {
  escapeXml,
  normalizeIsbnToGtin,
  mapConditionToGmc,
  resolveBaseUrl,
  resolveImageLink,
  buildMerchantFeedXml,
} = require('./merchantFeed');

test('escapeXml escapes special XML characters and strips control chars', () => {
  assert.equal(escapeXml('A & B <tag> "q" \'s\'\x00\x07'), 'A &amp; B &lt;tag&gt; &quot;q&quot; &apos;s&apos;');
});

test('normalizeIsbnToGtin accepts valid ISBN-13 and ISBN-10 and rejects invalid', () => {
  assert.equal(normalizeIsbnToGtin('978-83-246-7761-0'), '9788324677610');
  assert.equal(normalizeIsbnToGtin('83-246-7761-x'), '832467761X');
  assert.equal(normalizeIsbnToGtin('12345'), null);
  assert.equal(normalizeIsbnToGtin(''), null);
});

test('mapConditionToGmc maps Czytella conditions properly', () => {
  assert.equal(mapConditionToGmc('new'), 'new');
  assert.equal(mapConditionToGmc('asNew'), 'used');
  assert.equal(mapConditionToGmc('veryGood'), 'used');
  assert.equal(mapConditionToGmc('good'), 'used');
  assert.equal(mapConditionToGmc('acceptable'), 'used');
  assert.equal(mapConditionToGmc('refurbished'), 'refurbished');
});

test('resolveBaseUrl falls back to czytella.pl on railway.app host', () => {
  const req = {
    headers: { 'x-forwarded-proto': 'https', 'x-forwarded-host': 'czytella-production.up.railway.app' },
    get: () => 'czytella-production.up.railway.app',
  };
  assert.equal(resolveBaseUrl(req), 'https://czytella.pl');
});

test('resolveImageLink handles https, data URI, and missing cover', () => {
  assert.equal(resolveImageLink('https://cdn.example.com/a.jpg', '1', 'https://czytella.pl'), 'https://cdn.example.com/a.jpg');
  assert.equal(
    resolveImageLink('data:image/png;base64,AAA', 'book 1', 'https://czytella.pl'),
    'https://czytella.pl/api/listings/book%201/cover'
  );
  assert.equal(resolveImageLink('', '1', 'https://czytella.pl'), 'https://czytella.pl/icons/og-image.png');
});

test('buildMerchantFeedXml includes only active non-auction listings with positive price', () => {
  const xml = buildMerchantFeedXml(
    [
      {
        id: 'list-1',
        type: 'sale',
        price: 35.5,
        city: 'Kraków',
        isSold: false,
        book: {
          title: 'Wiedźmin & Miecz',
          author: 'Andrzej Sapkowski',
          isbn: '978-83-7578-063-5',
          condition: 'veryGood',
          category: 'Fantastyka',
          description: 'Świetny stan',
          coverUrl: 'https://example.com/cover.jpg',
        },
      },
      {
        id: 'list-sold',
        type: 'sale',
        price: 20,
        isSold: true,
        book: { title: 'Sprzedana' },
      },
      {
        id: 'list-exchange',
        type: 'exchange',
        price: null,
        isSold: false,
        book: { title: 'Tylko wymiana' },
      },
      {
        id: 'list-auction',
        type: 'sale',
        price: 50,
        isAuction: true,
        isSold: false,
        book: { title: 'Aukcja' },
      },
      {
        id: 'list-no-isbn',
        type: 'both',
        price: 15,
        isSold: false,
        book: {
          title: 'Stara książka',
          author: 'Autor nieznany',
          condition: 'acceptable',
          coverUrl: 'data:image/jpeg;base64,abc',
        },
      },
    ],
    { baseUrl: 'https://czytella.pl' }
  );

  assert.match(xml, /<rss xmlns:g="http:\/\/base\.google\.com\/ns\/1\.0" version="2\.0">/);
  assert.match(xml, /<g:id>list-1<\/g:id>/);
  assert.match(xml, /<g:title>Wiedźmin &amp; Miecz – Andrzej Sapkowski<\/g:title>/);
  assert.match(xml, /<g:price>35\.50 PLN<\/g:price>/);
  assert.match(xml, /<g:gtin>9788375780635<\/g:gtin>/);
  assert.match(xml, /<g:google_product_category>784<\/g:google_product_category>/);
  assert.match(xml, /<g:product_type>Książki &gt; Fantastyka<\/g:product_type>/);
  assert.match(xml, /<g:id>list-no-isbn<\/g:id>/);
  assert.match(xml, /<g:image_link>https:\/\/czytella\.pl\/api\/listings\/list-no-isbn\/cover<\/g:image_link>/);
  assert.match(xml, /<g:identifier_exists>no<\/g:identifier_exists>/);
  assert.doesNotMatch(xml, /list-sold/);
  assert.doesNotMatch(xml, /list-exchange/);
  assert.doesNotMatch(xml, /list-auction/);
});
