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
  extractClientIp,
  parseDeviceLabel,
  validatePasswordChangeInput,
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
    twoFactorSecret: 'SECRET123',
    two_factor_secret: 'SECRET123',
    twoFactorPendingSecret: 'PENDING123',
    two_factor_pending_secret: 'PENDING123',
    twoFactorEnabled: true,
    isVerified: true,
  });

  assert.equal(clean.id, 'user_1');
  assert.equal(clean.isVerified, true);
  assert.equal(clean.twoFactorEnabled, true);
  assert.equal('passwordHash' in clean, false);
  assert.equal('password_hash' in clean, false);
  assert.equal('verificationCode' in clean, false);
  assert.equal('verification_code' in clean, false);
  assert.equal('verificationExpiresAt' in clean, false);
  assert.equal('verification_expires_at' in clean, false);
  assert.equal('twoFactorSecret' in clean, false);
  assert.equal('two_factor_secret' in clean, false);
  assert.equal('twoFactorPendingSecret' in clean, false);
  assert.equal('two_factor_pending_secret' in clean, false);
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

test('extractClientIp parses x-forwarded-for and strips IPv6 prefix', () => {
  assert.equal(
    extractClientIp({ headers: { 'x-forwarded-for': '203.0.113.5, 10.0.0.1' } }),
    '203.0.113.5'
  );
  assert.equal(
    extractClientIp({ ip: '::ffff:192.168.1.10' }),
    '192.168.1.10'
  );
  assert.equal(extractClientIp(null), 'Nieznane IP');
});

test('parseDeviceLabel detects browsers, OS and Dart client', () => {
  assert.equal(
    parseDeviceLabel('Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/120.0.0.0 Safari/537.36'),
    'Chrome • Windows'
  );
  assert.equal(
    parseDeviceLabel('Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) Safari/604.1'),
    'Safari • iOS'
  );
  assert.equal(parseDeviceLabel('Dart/3.3 (dart:io)'), 'Aplikacja mobilna / desktop');
  assert.equal(parseDeviceLabel(''), 'Nieznane urządzenie');
});

test('validatePasswordChangeInput validates current and new password', () => {
  assert.equal(validatePasswordChangeInput({ currentPassword: '', newPassword: 'abcdef' }).valid, false);
  assert.equal(validatePasswordChangeInput({ currentPassword: 'old123', newPassword: '123' }).valid, false);
  assert.equal(validatePasswordChangeInput({ currentPassword: 'same123', newPassword: 'same123' }).valid, false);
  assert.equal(validatePasswordChangeInput({ currentPassword: 'old123', newPassword: 'new1234' }).valid, true);
});
