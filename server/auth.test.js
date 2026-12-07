const test = require('node:test');
const assert = require('node:assert/strict');
const {
  hashPassword,
  verifyPassword,
  generateVerificationCode,
  isValidEmail,
  buildSwissEmailHtml,
  sendVerificationEmail,
  sendPasswordResetEmail,
  sanitizeUserProfile,
} = require('./auth');

test('hashPassword and verifyPassword work for valid and invalid passwords', () => {
  const hash = hashPassword('SekretneHaslo123!');
  assert.ok(hash.includes(':'));
  assert.equal(verifyPassword('SekretneHaslo123!', hash), true);
  assert.equal(verifyPassword('ZleHaslo', hash), false);
  assert.equal(verifyPassword('', hash), false);
  assert.equal(verifyPassword('SekretneHaslo123!', 'invalid-hash'), false);
});

test('generateVerificationCode produces 6-digit numeric string', () => {
  for (let i = 0; i < 20; i++) {
    const code = generateVerificationCode();
    assert.match(code, /^\d{6}$/);
  }
});

test('isValidEmail validates email format', () => {
  assert.equal(isValidEmail('jan.kowalski@example.com'), true);
  assert.equal(isValidEmail('invalid-email'), false);
  assert.equal(isValidEmail(''), false);
  assert.equal(isValidEmail(null), false);
});

test('sanitizeUserProfile strips sensitive auth fields', () => {
  const clean = sanitizeUserProfile({
    id: 'user_1',
    name: 'Anna',
    email: 'anna@example.com',
    passwordHash: 'salt:hash',
    password_hash: 'salt:hash',
    verificationCode: '123456',
    verification_code: '123456',
    verificationExpiresAt: '2026-01-01',
    verification_expires_at: '2026-01-01',
    isVerified: true,
  });

  assert.equal(clean.id, 'user_1');
  assert.equal(clean.isVerified, true);
  assert.equal('passwordHash' in clean, false);
  assert.equal('password_hash' in clean, false);
  assert.equal('verificationCode' in clean, false);
  assert.equal('verification_code' in clean, false);
  assert.equal('verificationExpiresAt' in clean, false);
  assert.equal('verification_expires_at' in clean, false);
});

test('buildSwissEmailHtml uses Swiss palette and escapes dynamic values', () => {
  const html = buildSwissEmailHtml({
    eyebrow: 'Rejestracja',
    title: 'Witaj <script>',
    introHtml: '<p>Test</p>',
    code: '123456',
    actionUrl: 'https://czytella.pl/api/auth/verify?code=123456',
    actionLabel: 'Potwierdź',
    footerText: 'Stopka',
  });

  assert.ok(html.includes('#E4002B'));
  assert.ok(html.includes('#0A0A0B'));
  assert.ok(html.includes('#F7F7F8'));
  assert.ok(html.includes('#FFFFFF'));
  assert.ok(html.includes('#E2E2E6'));
  assert.ok(html.includes('#52525B'));
  assert.ok(html.includes('Witaj &lt;script&gt;'));
  assert.equal(html.includes('#2E7D32'), false);
  assert.equal(html.includes('#F1F8E9'), false);
});

test('sendVerificationEmail and sendPasswordResetEmail send unified Swiss HTML', async () => {
  const originalKey = process.env.RESEND_API_KEY;
  const originalFetch = global.fetch;
  const sentBodies = [];

  process.env.RESEND_API_KEY = 'test-key';
  global.fetch = async (_url, options) => {
    sentBodies.push(JSON.parse(options.body));
    return { ok: true, status: 200, text: async () => '' };
  };

  try {
    const regResult = await sendVerificationEmail({
      email: 'jan@example.com',
      name: 'Jan',
      code: '654321',
      baseUrl: 'https://czytella.pl',
    });
    const resetResult = await sendPasswordResetEmail({
      email: 'jan@example.com',
      name: 'Jan',
      code: '112233',
    });

    assert.equal(regResult.sent, true);
    assert.equal(resetResult.sent, true);
    assert.equal(sentBodies.length, 2);

    for (const payload of sentBodies) {
      assert.ok(payload.html.includes('#E4002B'));
      assert.ok(payload.html.includes('#0A0A0B'));
      assert.ok(payload.html.includes('#F7F7F8'));
      assert.equal(payload.html.includes('#2E7D32'), false);
      assert.equal(payload.html.includes('#1B5E20'), false);
      assert.equal(payload.html.includes('#AED581'), false);
    }
    assert.ok(sentBodies[0].html.includes('654321'));
    assert.ok(sentBodies[0].html.includes('Potwierdź adres e-mail'));
    assert.ok(sentBodies[1].html.includes('112233'));
  } finally {
    if (originalKey === undefined) {
      delete process.env.RESEND_API_KEY;
    } else {
      process.env.RESEND_API_KEY = originalKey;
    }
    global.fetch = originalFetch;
  }
});
