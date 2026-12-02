const PLATFORM_COMMISSION_RATE = 0.05;
const COMMISSION_RECIPIENT_URL = 'https://czytella.pl';

/**
 * Calculates the 5% platform commission and seller payout in PLN (rounded to grosze)
 * for a single sold book price.
 *
 * @param {number} price
 * @returns {{ price: number, platformFee: number, sellerPayout: number }}
 */
function calculateBookCommission(price) {
  const numericPrice = Number(price || 0);
  if (!Number.isFinite(numericPrice) || numericPrice <= 0) {
    return { price: 0, platformFee: 0, sellerPayout: 0 };
  }
  const priceCents = Math.round(numericPrice * 100);
  const feeCents = Math.round(priceCents * PLATFORM_COMMISSION_RATE);
  const payoutCents = Math.max(0, priceCents - feeCents);

  return {
    price: Number((priceCents / 100).toFixed(2)),
    platformFee: Number((feeCents / 100).toFixed(2)),
    sellerPayout: Number((payoutCents / 100).toFixed(2)),
  };
}

/**
 * Calculates order-level 5% commission across all sold book items,
 * returning enriched items with per-book `platformFee` and `sellerPayout`.
 *
 * @param {Array<{ price: number }>} items
 * @returns {{
 *   itemsTotal: number,
 *   platformFee: number,
 *   sellerPayout: number,
 *   commissionRate: number,
 *   commissionRecipient: string,
 *   items: Array<object>
 * }}
 */
function calculateOrderCommission(items) {
  const safeItems = Array.isArray(items) ? items : [];
  let itemsTotalCents = 0;
  let platformFeeCents = 0;
  let sellerPayoutCents = 0;

  const enrichedItems = safeItems.map((item) => {
    const breakdown = calculateBookCommission(item?.price);
    itemsTotalCents += Math.round(breakdown.price * 100);
    platformFeeCents += Math.round(breakdown.platformFee * 100);
    sellerPayoutCents += Math.round(breakdown.sellerPayout * 100);

    return {
      ...item,
      price: breakdown.price,
      platformFee: breakdown.platformFee,
      sellerPayout: breakdown.sellerPayout,
    };
  });

  return {
    itemsTotal: Number((itemsTotalCents / 100).toFixed(2)),
    platformFee: Number((platformFeeCents / 100).toFixed(2)),
    sellerPayout: Number((sellerPayoutCents / 100).toFixed(2)),
    commissionRate: PLATFORM_COMMISSION_RATE,
    commissionRecipient: COMMISSION_RECIPIENT_URL,
    items: enrichedItems,
  };
}

module.exports = {
  PLATFORM_COMMISSION_RATE,
  COMMISSION_RECIPIENT_URL,
  calculateBookCommission,
  calculateOrderCommission,
};
