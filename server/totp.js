const crypto = require('crypto');
const QRCode = require('qrcode');

const BASE32_ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
const DEFAULT_STEP_SECONDS = 30;
const DEFAULT_DIGITS = 6;

function base32Encode(buffer) {
  const bytes = Buffer.isBuffer(buffer) ? buffer : Buffer.from(buffer);
  let bits = 0;
  let value = 0;
  let output = '';

  for (let i = 0; i < bytes.length; i++) {
    value = (value << 8) | bytes[i];
    bits += 8;
    while (bits >= 5) {
      output += BASE32_ALPHABET[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }

  if (bits > 0) {
    output += BASE32_ALPHABET[(value << (5 - bits)) & 31];
  }

  return output;
}

function base32Decode(input) {
  const cleaned = String(input || '')
    .toUpperCase()
    .replace(/=+$/g, '')
    .replace(/[\s-]+/g, '');

  if (!cleaned) {
    return Buffer.alloc(0);
  }

  let bits = 0;
  let value = 0;
  const bytes = [];

  for (let i = 0; i < cleaned.length; i++) {
    const idx = BASE32_ALPHABET.indexOf(cleaned[i]);
    if (idx === -1) {
      throw new Error(`Invalid Base32 character: ${cleaned[i]}`);
    }
    value = (value << 5) | idx;
    bits += 5;
    if (bits >= 8) {
      bytes.push((value >>> (bits - 8)) & 0xff);
      bits -= 8;
    }
  }

  return Buffer.from(bytes);
}

function generateTotpSecret(byteLength = 20) {
  return base32Encode(crypto.randomBytes(byteLength));
}

function buildOtpAuthUri({ secret, email, issuer = 'Czytella' }) {
  const cleanIssuer = String(issuer || 'Czytella').trim() || 'Czytella';
  const cleanEmail = String(email || '').trim().toLowerCase();
  const label = encodeURIComponent(`${cleanIssuer}:${cleanEmail}`);
  const params = new URLSearchParams({
    secret: String(secret || '').trim().toUpperCase(),
    issuer: cleanIssuer,
    algorithm: 'SHA1',
    digits: String(DEFAULT_DIGITS),
    period: String(DEFAULT_STEP_SECONDS),
  });
  return `otpauth://totp/${label}?${params.toString()}`;
}

function generateTotpCode(
  secret,
  { timeMs = Date.now(), stepSeconds = DEFAULT_STEP_SECONDS, digits = DEFAULT_DIGITS } = {}
) {
  const key = base32Decode(secret);
  if (key.length === 0) {
    throw new Error('TOTP secret cannot be empty.');
  }

  const counter = Math.floor(timeMs / 1000 / stepSeconds);
  const counterBuffer = Buffer.alloc(8);
  counterBuffer.writeBigUInt64BE(BigInt(counter));

  const hmac = crypto.createHmac('sha1', key).update(counterBuffer).digest();
  const offset = hmac[hmac.length - 1] & 0x0f;
  const binary =
    ((hmac[offset] & 0x7f) << 24) |
    ((hmac[offset + 1] & 0xff) << 16) |
    ((hmac[offset + 2] & 0xff) << 8) |
    (hmac[offset + 3] & 0xff);

  const otp = binary % 10 ** digits;
  return String(otp).padStart(digits, '0');
}

function verifyTotpCode(
  secret,
  code,
  {
    timeMs = Date.now(),
    stepSeconds = DEFAULT_STEP_SECONDS,
    digits = DEFAULT_DIGITS,
    window = 1,
  } = {}
) {
  if (!secret) return false;
  const normalizedCode = String(code || '').replace(/\s+/g, '');
  if (!new RegExp(`^\\d{${digits}}$`).test(normalizedCode)) {
    return false;
  }

  const codeBuffer = Buffer.from(normalizedCode, 'utf8');
  for (let offset = -window; offset <= window; offset++) {
    try {
      const candidate = generateTotpCode(secret, {
        timeMs: timeMs + offset * stepSeconds * 1000,
        stepSeconds,
        digits,
      });
      const candidateBuffer = Buffer.from(candidate, 'utf8');
      if (
        candidateBuffer.length === codeBuffer.length &&
        crypto.timingSafeEqual(candidateBuffer, codeBuffer)
      ) {
        return true;
      }
    } catch {
      return false;
    }
  }
  return false;
}

async function generateTotpQrDataUrl(otpauthUri) {
  return QRCode.toDataURL(otpauthUri, {
    width: 220,
    margin: 2,
    color: {
      dark: '#0A0A0B',
      light: '#FFFFFF',
    },
  });
}

module.exports = {
  base32Encode,
  base32Decode,
  generateTotpSecret,
  buildOtpAuthUri,
  generateTotpCode,
  verifyTotpCode,
  generateTotpQrDataUrl,
};
