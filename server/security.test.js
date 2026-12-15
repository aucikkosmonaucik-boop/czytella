const test = require('node:test');
const assert = require('node:assert/strict');
const {
  signAuthToken,
  verifyAuthToken,
  extractTokenFromRequest,
  attachAuth,
  requireAuth,
  requireAdmin,
  isOwnerOrAdmin,
  createRateLimiter,
  securityHeaders,
  isAllowedCorsOrigin,
} = require('./security');

const TEST_SECRET = 'test-secret-key-for-czytella-jwt-123456';

function createMockRes() {
  const headers = {};
  return {
    statusCode: 200,
    body: null,
    headers,
    setHeader(k, v) {
      headers[k.toLowerCase()] = v;
    },
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(payload) {
      this.body = payload;
      return this;
    },
  };
}

test('signAuthToken and verifyAuthToken round-trip valid payload', () => {
  const nowMs = 1_700_000_000_000;
  const token = signAuthToken(
    { id: 'u-123', email: 'Jan@Example.com', isAdmin: true },
    { secret: TEST_SECRET, expiresInSeconds: 3600, nowMs }
  );
  const decoded = verifyAuthToken(token, { secret: TEST_SECRET, nowMs: nowMs + 1000 });
  assert.deepEqual(decoded, {
    userId: 'u-123',
    email: 'jan@example.com',
    isAdmin: true,
    iat: 1_700_000_000,
    exp: 1_700_003_600,
  });
});

test('verifyAuthToken rejects tampered, wrong-secret, or expired tokens', () => {
  const nowMs = 1_700_000_000_000;
  const token = signAuthToken(
    { id: 'u-1', email: 'anna@czytella.pl', isAdmin: false },
    { secret: TEST_SECRET, expiresInSeconds: 60, nowMs }
  );

  // Wrong secret
  assert.equal(verifyAuthToken(token, { secret: 'other-secret-1234567890', nowMs }), null);

  // Tampered payload
  const parts = token.split('.');
  const fakePayload = Buffer.from(
    JSON.stringify({ sub: 'u-1', email: 'anna@czytella.pl', isAdmin: true, iat: 1, exp: 9999999999 })
  ).toString('base64url');
  assert.equal(verifyAuthToken(`${parts[0]}.${fakePayload}.${parts[2]}`, { secret: TEST_SECRET, nowMs }), null);

  // Expired
  assert.equal(verifyAuthToken(token, { secret: TEST_SECRET, nowMs: nowMs + 61_000 }), null);

  // Malformed
  assert.equal(verifyAuthToken('not-a-jwt', { secret: TEST_SECRET }), null);
  assert.equal(verifyAuthToken('', { secret: TEST_SECRET }), null);
});

test('extractTokenFromRequest reads Bearer header and optional query token', () => {
  assert.equal(
    extractTokenFromRequest({ headers: { authorization: 'Bearer abc.def.ghi' } }),
    'abc.def.ghi'
  );
  assert.equal(
    extractTokenFromRequest({ headers: {}, query: { token: 'q-tok' } }, { allowQueryToken: false }),
    null
  );
  assert.equal(
    extractTokenFromRequest({ headers: {}, query: { token: 'q-tok' } }, { allowQueryToken: true }),
    'q-tok'
  );
});

test('requireAuth and requireAdmin enforce authentication and admin role', () => {
  const authMw = requireAuth();

  // Unauthenticated -> 401
  const res1 = createMockRes();
  let called1 = false;
  authMw({ auth: null, headers: {} }, res1, () => {
    called1 = true;
  });
  assert.equal(called1, false);
  assert.equal(res1.statusCode, 401);
  assert.equal(res1.body.code, 'AUTH_REQUIRED');

  // Authenticated non-admin -> passes requireAuth, blocked by requireAdmin (403)
  const reqUser = { auth: { userId: 'u-2', email: 'user@czytella.pl', isAdmin: false } };
  const res2 = createMockRes();
  let called2 = false;
  authMw(reqUser, res2, () => {
    called2 = true;
  });
  assert.equal(called2, true);

  const res3 = createMockRes();
  let called3 = false;
  requireAdmin(reqUser, res3, () => {
    called3 = true;
  });
  assert.equal(called3, false);
  assert.equal(res3.statusCode, 403);
  assert.equal(res3.body.code, 'ADMIN_REQUIRED');

  // Admin -> passes requireAdmin
  const res4 = createMockRes();
  let called4 = false;
  requireAdmin({ auth: { userId: 'u-admin', email: 'admin@czytella.pl', isAdmin: true } }, res4, () => {
    called4 = true;
  });
  assert.equal(called4, true);
});

test('isOwnerOrAdmin matches userId, email, or admin', () => {
  const userReq = { auth: { userId: 'u-7', email: 'kasia@czytella.pl', isAdmin: false } };
  assert.equal(isOwnerOrAdmin(userReq, { userId: 'u-7' }), true);
  assert.equal(isOwnerOrAdmin(userReq, { email: 'KASIA@czytella.pl' }), true);
  assert.equal(isOwnerOrAdmin(userReq, { userId: 'u-99', email: 'other@czytella.pl' }), false);

  const adminReq = { auth: { userId: 'u-1', email: 'admin@czytella.pl', isAdmin: true } };
  assert.equal(isOwnerOrAdmin(adminReq, { userId: 'u-99', email: 'other@czytella.pl' }), true);
});

test('createRateLimiter blocks requests exceeding max within window and resets after window', () => {
  let now = 1_000_000;
  const limiter = createRateLimiter({
    windowMs: 60_000,
    max: 2,
    keyPrefix: 'test-auth',
    nowFn: () => now,
  });

  const req = { headers: { 'x-forwarded-for': '203.0.113.10' } };

  for (let i = 0; i < 2; i++) {
    const res = createMockRes();
    let nextCalled = false;
    limiter(req, res, () => {
      nextCalled = true;
    });
    assert.equal(nextCalled, true);
    assert.equal(res.headers['x-ratelimit-limit'], '2');
  }

  // 3rd request blocked with 429
  const resBlocked = createMockRes();
  let nextBlocked = false;
  limiter(req, resBlocked, () => {
    nextBlocked = true;
  });
  assert.equal(nextBlocked, false);
  assert.equal(resBlocked.statusCode, 429);
  assert.equal(resBlocked.body.code, 'RATE_LIMITED');
  assert.ok(Number(resBlocked.headers['retry-after']) >= 1);

  // Advance clock past window -> allowed again
  now += 61_000;
  const resAfter = createMockRes();
  let nextAfter = false;
  limiter(req, resAfter, () => {
    nextAfter = true;
  });
  assert.equal(nextAfter, true);
});

test('securityHeaders sets hardening headers and omits X-Frame-Options for embedded routes', () => {
  const res = createMockRes();
  let called = false;
  securityHeaders(
    { path: '/api/listings', headers: { 'x-forwarded-proto': 'https' }, secure: false },
    res,
    () => {
      called = true;
    }
  );
  assert.equal(called, true);
  assert.equal(res.headers['x-content-type-options'], 'nosniff');
  assert.equal(res.headers['x-frame-options'], 'SAMEORIGIN');
  assert.equal(res.headers['referrer-policy'], 'strict-origin-when-cross-origin');
  assert.ok(res.headers['strict-transport-security']);

  const resEmbed = createMockRes();
  securityHeaders({ path: '/api/payments/embedded-checkout', headers: {}, secure: false }, resEmbed, () => {});
  assert.equal(resEmbed.headers['x-frame-options'], undefined);
});

test('isAllowedCorsOrigin allows Czytella domains, localhost, and blocks unknown origins', () => {
  assert.equal(isAllowedCorsOrigin(undefined), true);
  assert.equal(isAllowedCorsOrigin('https://czytella.pl'), true);
  assert.equal(isAllowedCorsOrigin('https://www.czytella.pl'), true);
  assert.equal(isAllowedCorsOrigin('https://czytella.vercel.app'), true);
  assert.equal(isAllowedCorsOrigin('https://czytella-preview-123.vercel.app'), true);
  assert.equal(isAllowedCorsOrigin('http://localhost:5000'), true);
  assert.equal(isAllowedCorsOrigin('https://evil.example.com'), false);
});

test('attachAuth attaches decoded auth when valid Bearer token is present', () => {
  const prev = process.env.JWT_SECRET;
  process.env.JWT_SECRET = TEST_SECRET;
  try {
    const token = signAuthToken({ id: 'u-9', email: 'marek@czytella.pl', isAdmin: false });
    const req = { headers: { authorization: `Bearer ${token}` } };
    let called = false;
    attachAuth(req, createMockRes(), () => {
      called = true;
    });
    assert.equal(called, true);
    assert.equal(req.auth.userId, 'u-9');
    assert.equal(req.auth.email, 'marek@czytella.pl');
  } finally {
    if (prev === undefined) delete process.env.JWT_SECRET;
    else process.env.JWT_SECRET = prev;
  }
});
