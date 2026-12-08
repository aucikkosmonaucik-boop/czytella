const test = require('node:test');
const assert = require('node:assert/strict');
const {
  sanitizeDataPayload,
  deduplicateTokens,
  sendPushToTokens,
} = require('./push');

test('deduplicateTokens removes empty and duplicate entries', () => {
  const result = deduplicateTokens(['  tok1 ', '', null, 'tok1', 'tok2', undefined]);
  assert.deepEqual(result, ['tok1', 'tok2']);
});

test('sanitizeDataPayload converts values to strings and drops nullish keys', () => {
  const result = sanitizeDataPayload({
    type: 'order',
    amount: 42.5,
    empty: null,
    missing: undefined,
  });
  assert.deepEqual(result, { type: 'order', amount: '42.5' });
});

test('sendPushToTokens sends multicast and reports invalid tokens', async () => {
  let capturedPayload = null;
  let cleanedTokens = null;

  const fakeClient = {
    async sendEachForMulticast(payload) {
      capturedPayload = payload;
      return {
        successCount: 1,
        failureCount: 1,
        responses: [
          { success: true },
          {
            success: false,
            error: { code: 'messaging/registration-token-not-registered' },
          },
        ],
      };
    },
  };

  const res = await sendPushToTokens({
    tokens: ['good-token', 'dead-token', 'good-token'],
    title: 'Nowe zamówienie!',
    body: 'Ktoś kupił Twoją książkę.',
    data: { type: 'order', orderId: 123 },
    messagingClient: fakeClient,
    onInvalidTokens: async (tokens) => {
      cleanedTokens = tokens;
    },
  });

  assert.equal(res.sent, 1);
  assert.equal(res.failed, 1);
  assert.equal(res.skipped, false);
  assert.deepEqual(res.invalidTokens, ['dead-token']);
  assert.deepEqual(cleanedTokens, ['dead-token']);
  assert.deepEqual(capturedPayload.tokens, ['good-token', 'dead-token']);
  assert.deepEqual(capturedPayload.data, { type: 'order', orderId: '123' });
});
