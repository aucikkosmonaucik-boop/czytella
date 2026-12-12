const test = require('node:test');
const assert = require('node:assert/strict');
const {
  calculateMinimumNextBid,
  validateAuctionSetup,
  validateBidInput,
  applyBidToListing,
  isAuctionActive,
  isAuctionEnded,
} = require('./auctions');

const futureDate = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
const pastDate = new Date(Date.now() - 60 * 1000).toISOString();

test('calculateMinimumNextBid returns startingPrice when no bids yet', () => {
  const listing = {
    type: 'auction',
    startingPrice: 120,
    minBidIncrement: 10,
    currentBid: null,
  };
  assert.equal(calculateMinimumNextBid(listing), 120);
});

test('calculateMinimumNextBid adds minBidIncrement to currentBid', () => {
  const listing = {
    type: 'auction',
    startingPrice: 120,
    minBidIncrement: 10,
    currentBid: 150,
  };
  assert.equal(calculateMinimumNextBid(listing), 160);
});

test('validateAuctionSetup validates prices and end date', () => {
  assert.equal(
    validateAuctionSetup({
      type: 'auction',
      startingPrice: 0,
      minBidIncrement: 5,
      auctionEndsAt: futureDate,
    }).ok,
    false
  );

  assert.equal(
    validateAuctionSetup({
      type: 'auction',
      startingPrice: 100,
      minBidIncrement: 5,
      buyNowPrice: 90,
      auctionEndsAt: futureDate,
    }).ok,
    false
  );

  assert.equal(
    validateAuctionSetup({
      type: 'auction',
      startingPrice: 100,
      minBidIncrement: 5,
      buyNowPrice: 250,
      auctionEndsAt: futureDate,
    }).ok,
    true
  );
});

test('validateBidInput rejects seller bidding on own auction', () => {
  const listing = {
    id: 'l1',
    type: 'auction',
    sellerId: 'seller-1',
    startingPrice: 100,
    minBidIncrement: 5,
    auctionEndsAt: futureDate,
  };
  const res = validateBidInput({
    listing,
    bidderId: 'seller-1',
    bidderName: 'Jan',
    amount: 105,
  });
  assert.equal(res.ok, false);
  assert.equal(res.status, 403);
});

test('validateBidInput rejects ended auction and too-low bids', () => {
  const endedListing = {
    id: 'l1',
    type: 'auction',
    sellerId: 'seller-1',
    startingPrice: 100,
    minBidIncrement: 5,
    auctionEndsAt: pastDate,
  };
  assert.equal(isAuctionEnded(endedListing), true);
  assert.equal(isAuctionActive(endedListing), false);
  assert.equal(
    validateBidInput({
      listing: endedListing,
      bidderId: 'buyer-1',
      bidderName: 'Anna',
      amount: 120,
    }).status,
    409
  );

  const activeListing = {
    id: 'l2',
    type: 'auction',
    sellerId: 'seller-1',
    startingPrice: 100,
    currentBid: 120,
    minBidIncrement: 10,
    auctionEndsAt: futureDate,
  };
  const lowBid = validateBidInput({
    listing: activeListing,
    bidderId: 'buyer-1',
    bidderName: 'Anna',
    amount: 125,
  });
  assert.equal(lowBid.ok, false);
  assert.equal(lowBid.minNextBid, 130);
});

test('applyBidToListing updates currentBid, highestBidder, price and bidsCount', () => {
  const listing = {
    id: 'l2',
    type: 'auction',
    sellerId: 'seller-1',
    startingPrice: 100,
    price: 100,
    minBidIncrement: 10,
    bidsCount: 0,
    auctionEndsAt: futureDate,
  };
  const updated = applyBidToListing(listing, {
    bidderId: 'buyer-1',
    bidderName: 'Anna',
    amount: 115,
  });
  assert.equal(updated.currentBid, 115);
  assert.equal(updated.price, 115);
  assert.equal(updated.highestBidderId, 'buyer-1');
  assert.equal(updated.highestBidderName, 'Anna');
  assert.equal(updated.bidsCount, 1);
});
