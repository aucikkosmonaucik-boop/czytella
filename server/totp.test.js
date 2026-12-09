const test = require('node:test');
const assert = require('node:assert/strict');
const {
  base32Encode,
  base32Decode,
  generateTotpSecret,
  buildOtpAuthUri,
  generateTotpCode,
  verifyTotpCode,
  generateTotpQrDataUrl,
} = require('./totp');

test('base32Encode and base32Decode round-trip RFC 4648 test vectors', () => {
  // RFC 6238 ASCII seed: "12345678901234567890" -> GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ
  const secret = base32Encode(Buffer.from('12345678901234567890', 'ascii'));
  assert.equal(secret, 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ');
  const decoded = base32Decode(secret);
  assert.equal(decoded.toString('ascii'), '12345678901234567890');
});

test('generateTotpSecret produces valid 32-char Base32 secret', () => {
  const secret = generateTotpSecret();
  assert.match(secret, /^[A-Z2-7]{32}$/);
  assert.equal(base32Decode(secret).length, 20);
});

test('buildOtpAuthUri builds valid Google Authenticator otpauth URI', () => {
  const uri = buildOtpAuthUri({
    secret: 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
    email: 'Jan@Example.com',
    issuer: 'Czytella',
  });
  assert.ok(uri.startsWith('otpauth://totp/Czytella%3Ajan%40example.com?'));
  assert.ok(uri.includes('secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ'));
  assert.ok(uri.includes('issuer=Czytella'));
  assert.ok(uri.includes('algorithm=SHA1'));
  assert.ok(uri.includes('digits=6'));
  assert.ok(uri.includes('period=30'));
});

test('generateTotpCode matches RFC 6238 SHA1 test vector at t=59s', () => {
  const secret = 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ';
  // RFC 6238 Appendix B: T=59s -> 8-digit 94287082, 6-digit -> 287082
  const code = generateTotpCode(secret, { timeMs: 59 * 1000 });
  assert.equal(code, '287082');
});

test('verifyTotpCode accepts current and +/-1 step codes and rejects invalid or expired codes', () => {
  const secret = generateTotpSecret();
  const now = 1700000010000;
  const currentCode = generateTotpCode(secret, { timeMs: now });
  const prevCode = generateTotpCode(secret, { timeMs: now - 30000 });
  const nextCode = generateTotpCode(secret, { timeMs: now + 30000 });
  const oldCode = generateTotpCode(secret, { timeMs: now - 120000 });

  assert.equal(verifyTotpCode(secret, currentCode, { timeMs: now }), true);
  assert.equal(verifyTotpCode(secret, prevCode, { timeMs: now }), true);
  assert.equal(verifyTotpCode(secret, nextCode, { timeMs: now }), true);
  assert.equal(verifyTotpCode(secret, oldCode, { timeMs: now }), false);
  assert.equal(verifyTotpCode(secret, '000000', { timeMs: now }) && currentCode !== '000000', false);
  assert.equal(verifyTotpCode(secret, 'abc123', { timeMs: now }), false);
  assert.equal(verifyTotpCode('', currentCode, { timeMs: now }), false);
});

test('generateTotpQrDataUrl produces a PNG data URL', async () => {
  const uri = buildOtpAuthUri({
    secret: 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
    email: 'jan@example.com',
  });
  const dataUrl = await generateTotpQrDataUrl(uri);
  assert.ok(dataUrl.startsWith('data:image/png;base64,'));
});
