const DEFAULT_MIN_BID_INCREMENT = 5.0;

function roundCurrency(value) {
  return Math.round(Number(value) * 100) / 100;
}

function isAuctionListing(listing) {
  return Boolean(listing && listing.type === 'auction');
}

function isAuctionEnded(listing, now = new Date()) {
  if (!isAuctionListing(listing)) return false;
  if (listing.auctionStatus === 'ended' || listing.auctionStatus === 'sold') {
    return true;
  }
  if (!listing.auctionEndsAt) return false;
  const endsAt = new Date(listing.auctionEndsAt);
  if (Number.isNaN(endsAt.getTime())) return false;
  return now.getTime() >= endsAt.getTime();
}

function isAuctionActive(listing, now = new Date()) {
  if (!isAuctionListing(listing)) return false;
  if (listing.isSold) return false;
  return !isAuctionEnded(listing, now);
}

function calculateMinimumNextBid(listing) {
  if (!listing) return 1.0;
  const starting = Number(listing.startingPrice ?? listing.price ?? 1.0);
  const current = listing.currentBid != null ? Number(listing.currentBid) : null;
  const increment = Number(listing.minBidIncrement ?? DEFAULT_MIN_BID_INCREMENT);
  const safeIncrement = increment > 0 ? increment : DEFAULT_MIN_BID_INCREMENT;
  if (current == null || Number.isNaN(current)) {
    return roundCurrency(starting > 0 ? starting : 1.0);
  }
  return roundCurrency(current + safeIncrement);
}

function validateAuctionSetup(listing) {
  if (!isAuctionListing(listing)) return { ok: true };

  const startingPrice = Number(listing.startingPrice ?? listing.price);
  if (!Number.isFinite(startingPrice) || startingPrice <= 0) {
    return {
      ok: false,
      error: 'Cena wywoławcza aukcji musi być większa od 0 zł.',
    };
  }

  const increment =
    listing.minBidIncrement != null
      ? Number(listing.minBidIncrement)
      : DEFAULT_MIN_BID_INCREMENT;
  if (!Number.isFinite(increment) || increment < 1) {
    return {
      ok: false,
      error: 'Minimalne postąpienie musi wynosić co najmniej 1 zł.',
    };
  }

  if (listing.buyNowPrice != null) {
    const buyNow = Number(listing.buyNowPrice);
    if (!Number.isFinite(buyNow) || buyNow <= startingPrice) {
      return {
        ok: false,
        error: 'Cena „Kup teraz” musi być wyższa niż cena wywoławcza.',
      };
    }
  }

  if (!listing.auctionEndsAt) {
    return {
      ok: false,
      error: 'Aukcja musi mieć określoną datę zakończenia.',
    };
  }

  const endsAt = new Date(listing.auctionEndsAt);
  if (Number.isNaN(endsAt.getTime())) {
    return {
      ok: false,
      error: 'Nieprawidłowa data zakończenia aukcji.',
    };
  }

  return { ok: true };
}

function validateBidInput({ listing, bidderId, bidderName, amount, now = new Date() }) {
  if (!listing) {
    return { ok: false, status: 404, error: 'Nie znaleziono ogłoszenia.' };
  }
  if (!isAuctionListing(listing)) {
    return { ok: false, status: 400, error: 'To ogłoszenie nie jest aukcją.' };
  }
  if (listing.isSold || listing.auctionStatus === 'sold') {
    return { ok: false, status: 409, error: 'Ta aukcja została już zakończona sprzedażą.' };
  }
  if (isAuctionEnded(listing, now)) {
    return { ok: false, status: 409, error: 'Czas tej aukcji już minął.' };
  }

  const cleanBidderId = String(bidderId || '').trim();
  const cleanBidderName = String(bidderName || '').trim();
  if (!cleanBidderId || !cleanBidderName) {
    return { ok: false, status: 401, error: 'Zaloguj się, aby licytować.' };
  }

  if (listing.sellerId && String(listing.sellerId) === cleanBidderId) {
    return { ok: false, status: 403, error: 'Nie możesz licytować własnego egzemplarza.' };
  }

  const parsedAmount = Number(amount);
  if (!Number.isFinite(parsedAmount) || parsedAmount <= 0) {
    return { ok: false, status: 400, error: 'Podaj poprawną kwotę oferty.' };
  }

  const minNext = calculateMinimumNextBid(listing);
  const roundedAmount = roundCurrency(parsedAmount);
  if (roundedAmount < minNext) {
    return {
      ok: false,
      status: 409,
      error: `Minimalna oferta w tej chwili to ${minNext.toFixed(2)} zł.`,
      minNextBid: minNext,
    };
  }

  return {
    ok: true,
    amount: roundedAmount,
    bidderId: cleanBidderId,
    bidderName: cleanBidderName,
  };
}

function applyBidToListing(listing, { bidderId, bidderName, amount }) {
  const roundedAmount = roundCurrency(amount);
  const nextCount = Number(listing.bidsCount || 0) + 1;
  return {
    ...listing,
    price: roundedAmount,
    currentBid: roundedAmount,
    highestBidderId: bidderId,
    highestBidderName: bidderName,
    bidsCount: nextCount,
    auctionStatus: listing.auctionStatus || 'active',
  };
}

module.exports = {
  DEFAULT_MIN_BID_INCREMENT,
  roundCurrency,
  isAuctionListing,
  isAuctionEnded,
  isAuctionActive,
  calculateMinimumNextBid,
  validateAuctionSetup,
  validateBidInput,
  applyBidToListing,
};
