const test = require('node:test');
const assert = require('node:assert/strict');
const {
  PLATFORM_COMMISSION_RATE,
  COMMISSION_RECIPIENT_URL,
  calculateBookCommission,
  calculateOrderCommission,
} = require('./commission');

test('PLATFORM_COMMISSION_RATE is 5% for https://czytella.pl', () => {
  assert.equal(PLATFORM_COMMISSION_RATE, 0.05);
  assert.equal(COMMISSION_RECIPIENT_URL, 'https://czytella.pl');
});

test('calculateBookCommission deducts 5% rounded to grosze', () => {
  const res = calculateBookCommission(35.0);
  assert.equal(res.price, 35.0);
  assert.equal(res.platformFee, 1.75);
  assert.equal(res.sellerPayout, 33.25);

  const odd = calculateBookCommission(19.99);
  assert.equal(odd.price, 19.99);
  assert.equal(odd.platformFee, 1.0);
  assert.equal(odd.sellerPayout, 18.99);

  const zero = calculateBookCommission(0);
  assert.deepEqual(zero, { price: 0, platformFee: 0, sellerPayout: 0 });
});

test('calculateOrderCommission calculates 5% per sold book and sums totals', () => {
  const result = calculateOrderCommission([
    { listingId: 'l_1', title: 'Solaris', price: 40.0 },
    { listingId: 'l_2', title: 'Lalka', price: 25.0 },
  ]);

  assert.equal(result.itemsTotal, 65.0);
  assert.equal(result.platformFee, 3.25);
  assert.equal(result.sellerPayout, 61.75);
  assert.equal(result.commissionRate, 0.05);
  assert.equal(result.commissionRecipient, 'https://czytella.pl');
  assert.equal(result.items.length, 2);
  assert.equal(result.items[0].platformFee, 2.0);
  assert.equal(result.items[0].sellerPayout, 38.0);
  assert.equal(result.items[1].platformFee, 1.25);
  assert.equal(result.items[1].sellerPayout, 23.75);
});
