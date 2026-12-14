const test = require('node:test');
const assert = require('node:assert/strict');
const {
  sanitizeMessages,
  formatListingSummary,
  matchesListingInMemory,
  searchListingsForChatbot,
} = require('./chatbot');

test('sanitizeMessages filters empty entries, caps length, and normalizes roles', () => {
  const input = [
    { role: 'user', content: '  Poleć mi kryminał  ' },
    { role: 'system', content: 'Should become user' },
    { role: 'assistant', content: 'Polecam Remigiusza Mroza.' },
    { role: 'user', content: '   ' },
  ];

  const result = sanitizeMessages(input);
  assert.equal(result.length, 3);
  assert.deepEqual(result[0], { role: 'user', content: 'Poleć mi kryminał' });
  assert.deepEqual(result[1], { role: 'user', content: 'Should become user' });
  assert.deepEqual(result[2], { role: 'assistant', content: 'Polecam Remigiusza Mroza.' });
});

test('matchesListingInMemory filters sold, query, city, type, and maxPrice', () => {
  const activeListing = {
    id: 'l-1',
    isSold: false,
    city: 'Warszawa',
    type: 'sale',
    price: 35,
    sellerName: 'Anna',
    book: {
      title: 'Diuna',
      author: 'Frank Herbert',
      category: 'Sci-Fi',
      isbn: '9788381884440',
      description: 'Klasyka science fiction.',
    },
  };
  const soldListing = { ...activeListing, id: 'l-2', isSold: true };

  assert.equal(matchesListingInMemory(soldListing, { query: 'Diuna' }), false);
  assert.equal(matchesListingInMemory(activeListing, { query: 'herbert' }), true);
  assert.equal(matchesListingInMemory(activeListing, { query: 'sci-fi', city: 'warsz' }), true);
  assert.equal(matchesListingInMemory(activeListing, { city: 'Kraków' }), false);
  assert.equal(matchesListingInMemory(activeListing, { type: 'sale', maxPrice: 40 }), true);
  assert.equal(matchesListingInMemory(activeListing, { type: 'sale', maxPrice: 20 }), false);
});

test('searchListingsForChatbot queries PostgreSQL pool when provided', async () => {
  const captured = [];
  const fakePool = {
    async query(sql, params) {
      captured.push({ sql, params });
      return {
        rows: [
          {
            id: 'db-1',
            title: 'Wiedźmin: Ostatnie życzenie',
            author: 'Andrzej Sapkowski',
            isbn: '9788375780635',
            cover_url: null,
            category: 'Fantastyka',
            condition: 'Bardzo dobry',
            city: 'Wrocław',
            seller_id: 'u-1',
            seller_name: 'Jan',
            type: 'both',
            price: '29.00',
            exchange_preferences: 'Inne fantasy',
            raw_json: null,
          },
        ],
      };
    },
  };

  const results = await searchListingsForChatbot(
    { pool: fakePool, getInMemoryListings: () => [] },
    { query: 'Sapkowski', city: 'Wrocław', maxPrice: 50, limit: 5 }
  );

  assert.equal(captured.length, 1);
  assert.match(captured[0].sql, /COALESCE\(l\.is_sold, false\) = false/);
  assert.equal(results.length, 1);
  assert.equal(results[0].id, 'db-1');
  assert.equal(results[0].book.title, 'Wiedźmin: Ostatnie życzenie');
  assert.equal(results[0].price, 29);

  const summary = formatListingSummary(results[0]);
  assert.equal(summary.price, '29.00 zł');
  assert.equal(summary.city, 'Wrocław');
});
