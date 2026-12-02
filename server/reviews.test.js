const test = require('node:test');
const assert = require('node:assert/strict');
const {
  validateSellerReviewInput,
  computeSellerRatingStats,
} = require('./reviews');

test('validateSellerReviewInput rejects unauthenticated or self reviews', () => {
  const noUser = validateSellerReviewInput({
    sellerId: 'u_seller',
    reviewerId: '',
    rating: 5,
    comment: 'Super sprzedawca!',
  });
  assert.equal(noUser.ok, false);

  const selfReview = validateSellerReviewInput({
    sellerId: 'u_1',
    reviewerId: 'u_1',
    rating: 5,
    comment: 'Super sprzedawca!',
  });
  assert.equal(selfReview.ok, false);
});

test('validateSellerReviewInput validates rating 1..5, comment length and profanity', () => {
  assert.equal(
    validateSellerReviewInput({
      sellerId: 'u_seller',
      reviewerId: 'u_buyer',
      rating: 6,
      comment: 'Fajna książka',
    }).ok,
    false
  );

  assert.equal(
    validateSellerReviewInput({
      sellerId: 'u_seller',
      reviewerId: 'u_buyer',
      rating: 5,
      comment: 'a',
    }).ok,
    false
  );

  assert.equal(
    validateSellerReviewInput({
      sellerId: 'u_seller',
      reviewerId: 'u_buyer',
      rating: 1,
      comment: 'To jest kurwa oszust',
    }).ok,
    false
  );

  const valid = validateSellerReviewInput({
    sellerId: 'u_seller',
    reviewerId: 'u_buyer',
    rating: 5,
    comment: '  Szybka wysyłka i świetny stan książki!  ',
  });
  assert.equal(valid.ok, true);
  assert.equal(valid.rating, 5);
  assert.equal(valid.comment, 'Szybka wysyłka i świetny stan książki!');
});

test('computeSellerRatingStats computes average rounded to 1 decimal', () => {
  assert.deepEqual(computeSellerRatingStats([]), {
    averageRating: 5.0,
    reviewCount: 0,
  });

  assert.deepEqual(
    computeSellerRatingStats([{ rating: 5 }, { rating: 4 }, { rating: 5 }]),
    { averageRating: 4.7, reviewCount: 3 }
  );
});
