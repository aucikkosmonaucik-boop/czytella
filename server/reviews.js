const { moderatePayload } = require('./moderation');

const MAX_REVIEW_COMMENT_LENGTH = 500;

/**
 * Validates and normalizes a seller review submission.
 *
 * @param {{ sellerId: string, reviewerId: string, rating: number, comment: string }} params
 * @returns {{ ok: boolean, error?: string, rating?: number, comment?: string }}
 */
function validateSellerReviewInput({ sellerId, reviewerId, rating, comment }) {
  const cleanSellerId = String(sellerId || '').trim();
  const cleanReviewerId = String(reviewerId || '').trim();
  if (!cleanSellerId) {
    return { ok: false, error: 'Brak identyfikatora sprzedawcy.' };
  }
  if (!cleanReviewerId) {
    return { ok: false, error: 'Tylko zarejestrowani użytkownicy mogą wystawiać oceny i komentarze.' };
  }
  if (cleanSellerId === cleanReviewerId) {
    return { ok: false, error: 'Nie możesz ocenić własnego konta.' };
  }

  const parsedRating = Number(rating);
  if (!Number.isInteger(parsedRating) || parsedRating < 1 || parsedRating > 5) {
    return { ok: false, error: 'Ocena musi być liczbą całkowitą od 1 do 5.' };
  }

  const cleanComment = String(comment || '').trim();
  if (cleanComment.length < 2) {
    return { ok: false, error: 'Napisz krótki komentarz (min. 2 znaki).' };
  }
  if (cleanComment.length > MAX_REVIEW_COMMENT_LENGTH) {
    return {
      ok: false,
      error: `Komentarz może mieć maksymalnie ${MAX_REVIEW_COMMENT_LENGTH} znaków.`,
    };
  }

  const moderation = moderatePayload({ comment: cleanComment });
  if (!moderation.ok) {
    return { ok: false, error: moderation.reason || 'Komentarz zawiera niedozwolone treści.' };
  }

  return {
    ok: true,
    rating: parsedRating,
    comment: cleanComment,
  };
}

/**
 * Computes average rating (rounded to 1 decimal place) and count from reviews.
 *
 * @param {Array<{ rating: number }>} reviews
 * @param {number} [fallbackRating=5.0]
 * @returns {{ averageRating: number, reviewCount: number }}
 */
function computeSellerRatingStats(reviews, fallbackRating = 5.0) {
  const list = Array.isArray(reviews) ? reviews : [];
  if (list.length === 0) {
    return {
      averageRating: Number(Number(fallbackRating || 5.0).toFixed(1)),
      reviewCount: 0,
    };
  }
  const sum = list.reduce((acc, r) => acc + Number(r.rating || 0), 0);
  return {
    averageRating: Number((sum / list.length).toFixed(1)),
    reviewCount: list.length,
  };
}

module.exports = {
  MAX_REVIEW_COMMENT_LENGTH,
  validateSellerReviewInput,
  computeSellerRatingStats,
};
