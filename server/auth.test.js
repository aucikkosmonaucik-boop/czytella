const test = require('node:test');
const assert = require('node:assert/strict');
const {
  hashPassword,
  verifyPassword,
  generateVerificationCode,
  isValidEmail,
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
