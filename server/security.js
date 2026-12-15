const crypto = require('crypto');
const { extractClientIp } = require('./auth');

const DEFAULT_TOKEN_TTL_SECONDS = 30 * 24 * 60 * 60; // 30 days

let _cachedSecret = null;
let _warnedFallback = false;

function getJwtSecret() {
  if (process.env.JWT_SECRET && process.env.JWT_SECRET.trim().length >= 16) {
    return process.env.JWT_SECRET.trim();
  }
  if (_cachedSecret) return _cachedSecret;

  const fallbackSeed =
    process.env.DATABASE_URL ||
    process.env.STRIPE_SECRET_KEY ||
    process.env.RESEND_API_KEY ||
    '';

  if (fallbackSeed) {
    _cachedSecret = crypto
      .createHash('sha256')
      .update(`czytella-jwt-v1:${fallbackSeed}`)
      .digest('hex');
  } else {
    _cachedSecret = crypto.randomBytes(32).toString('hex');
  }

  if (!_warnedFallback && process.env.NODE_ENV !== 'test') {
    _warnedFallback = true;
    console.warn(
      '⚠️  JWT_SECRET is not set. Using derived fallback secret. Set JWT_SECRET env var in production.'
    );
  }
  return _cachedSecret;
}

function base64UrlEncode(input) {
  const buf = Buffer.isBuffer(input) ? input : Buffer.from(String(input), 'utf8');
  return buf.toString('base64').replace(/=/g, '').replace(/\+/g, '-').replace(/\//g, '_');
}

function base64UrlDecodeToBuffer(str) {
  const normalized = String(str || '').replace(/-/g, '+').replace(/_/g, '/');
  const pad = normalized.length % 4 === 0 ? '' : '='.repeat(4 - (normalized.length % 4));
  return Buffer.from(normalized + pad, 'base64');
}

function signAuthToken(user, options = {}) {
  if (!user || !user.email) {
    throw new Error('Cannot sign auth token without user email');
  }
  const secret = options.secret || getJwtSecret();
  const ttlSeconds = Number.isFinite(options.expiresInSeconds)
    ? options.expiresInSeconds
    : DEFAULT_TOKEN_TTL_SECONDS;
  const nowSeconds = Math.floor((options.nowMs ?? Date.now()) / 1000);

  const header = { alg: 'HS256', typ: 'JWT' };
  const payload = {
    sub: String(user.id || '').trim(),
    email: String(user.email || '').trim().toLowerCase(),
    isAdmin: Boolean(user.isAdmin),
    iat: nowSeconds,
    exp: nowSeconds + ttlSeconds,
  };

  const encodedHeader = base64UrlEncode(JSON.stringify(header));
  const encodedPayload = base64UrlEncode(JSON.stringify(payload));
  const signingInput = `${encodedHeader}.${encodedPayload}`;
  const signature = crypto
    .createHmac('sha256', secret)
    .update(signingInput)
    .digest();

  return `${signingInput}.${base64UrlEncode(signature)}`;
}

function verifyAuthToken(token, options = {}) {
  if (!token || typeof token !== 'string') return null;
  const parts = token.trim().split('.');
  if (parts.length !== 3) return null;

  const [encodedHeader, encodedPayload, encodedSig] = parts;
  if (!encodedHeader || !encodedPayload || !encodedSig) return null;

  try {
    const header = JSON.parse(base64UrlDecodeToBuffer(encodedHeader).toString('utf8'));
    if (!header || header.alg !== 'HS256' || header.typ !== 'JWT') {
      return null;
    }

    const secret = options.secret || getJwtSecret();
    const expectedSig = crypto
      .createHmac('sha256', secret)
      .update(`${encodedHeader}.${encodedPayload}`)
      .digest();
    const actualSig = base64UrlDecodeToBuffer(encodedSig);

    if (expectedSig.length !== actualSig.length) return null;
    if (!crypto.timingSafeEqual(expectedSig, actualSig)) return null;

    const payload = JSON.parse(base64UrlDecodeToBuffer(encodedPayload).toString('utf8'));
    if (!payload || typeof payload !== 'object') return null;

    const nowSeconds = Math.floor((options.nowMs ?? Date.now()) / 1000);
    if (typeof payload.exp === 'number' && payload.exp <= nowSeconds) {
      return null;
    }
    if (!payload.email || typeof payload.email !== 'string') {
      return null;
    }

    return {
      userId: String(payload.sub || '').trim(),
      email: payload.email.trim().toLowerCase(),
      isAdmin: Boolean(payload.isAdmin),
      iat: payload.iat,
      exp: payload.exp,
    };
  } catch {
    return null;
  }
}

function extractTokenFromRequest(req, { allowQueryToken = false } = {}) {
  const authHeader = req?.headers?.authorization || req?.headers?.Authorization;
  if (typeof authHeader === 'string') {
    const match = authHeader.trim().match(/^Bearer\s+(.+)$/i);
    if (match && match[1]) {
      return match[1].trim();
    }
  }
  if (allowQueryToken && req?.query?.token) {
    const qToken = String(req.query.token).trim();
    if (qToken) return qToken;
  }
  return null;
}

function attachAuth(req, _res, next) {
  const token = extractTokenFromRequest(req, { allowQueryToken: false });
  req.auth = token ? verifyAuthToken(token) : null;
  next();
}

function requireAuth({ allowQueryToken = false } = {}) {
  return (req, res, next) => {
    let auth = req.auth || null;
    if (!auth && allowQueryToken) {
      const token = extractTokenFromRequest(req, { allowQueryToken: true });
      auth = token ? verifyAuthToken(token) : null;
      if (auth) req.auth = auth;
    }
    if (!auth) {
      return res.status(401).json({
        error: 'Wymagane zalogowanie. Zaloguj się ponownie, aby wykonać tę akcję.',
        code: 'AUTH_REQUIRED',
      });
    }
    return next();
  };
}

function requireAdmin(req, res, next) {
  if (!req.auth) {
    return res.status(401).json({
      error: 'Wymagane zalogowanie.',
      code: 'AUTH_REQUIRED',
    });
  }
  if (!req.auth.isAdmin) {
    return res.status(403).json({
      error: 'Brak uprawnień administratora.',
      code: 'ADMIN_REQUIRED',
    });
  }
  return next();
}

function isOwnerOrAdmin(req, { userId, email } = {}) {
  if (!req || !req.auth) return false;
  if (req.auth.isAdmin) return true;

  const cleanUserId = String(userId || '').trim();
  const cleanEmail = String(email || '').trim().toLowerCase();

  if (cleanUserId && req.auth.userId && req.auth.userId === cleanUserId) {
    return true;
  }
  if (cleanEmail && req.auth.email && req.auth.email === cleanEmail) {
    return true;
  }
  return false;
}

function createRateLimiter({
  windowMs = 15 * 60 * 1000,
  max = 20,
  keyPrefix = 'rl',
  message = 'Zbyt wiele prób. Spróbuj ponownie za kilka minut.',
  nowFn = () => Date.now(),
} = {}) {
  const buckets = new Map();

  const cleanupTimer = setInterval(() => {
    const now = nowFn();
    for (const [key, entry] of buckets.entries()) {
      if (entry.resetAt <= now) {
        buckets.delete(key);
      }
    }
  }, Math.max(windowMs, 60 * 1000));
  if (typeof cleanupTimer.unref === 'function') {
    cleanupTimer.unref();
  }

  return function rateLimitMiddleware(req, res, next) {
    const now = nowFn();
    const ip = extractClientIp(req) || req.ip || 'unknown';
    const key = `${keyPrefix}:${ip}`;

    let entry = buckets.get(key);
    if (!entry || entry.resetAt <= now) {
      entry = { count: 0, resetAt: now + windowMs };
      buckets.set(key, entry);
    }

    entry.count += 1;
    const remaining = Math.max(0, max - entry.count);
    const resetSeconds = Math.ceil(entry.resetAt / 1000);

    res.setHeader('X-RateLimit-Limit', String(max));
    res.setHeader('X-RateLimit-Remaining', String(remaining));
    res.setHeader('X-RateLimit-Reset', String(resetSeconds));

    if (entry.count > max) {
      const retryAfterSec = Math.max(1, Math.ceil((entry.resetAt - now) / 1000));
      res.setHeader('Retry-After', String(retryAfterSec));
      return res.status(429).json({
        error: message,
        code: 'RATE_LIMITED',
        retryAfterSeconds: retryAfterSec,
      });
    }

    return next();
  };
}

function securityHeaders(req, res, next) {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.setHeader('X-DNS-Prefetch-Control', 'off');
  res.setHeader('Permissions-Policy', 'camera=(self), microphone=(), geolocation=(self)');

  // Allow embedded Stripe checkout / InPost geowidget pages inside Czytella webviews/iframes
  const p = req.path || '';
  if (p !== '/api/payments/embedded-checkout' && p !== '/api/inpost/geowidget') {
    res.setHeader('X-Frame-Options', 'SAMEORIGIN');
  }

  const forwardedProto = String(req.headers['x-forwarded-proto'] || '').split(',')[0].trim();
  if (req.secure || forwardedProto === 'https') {
    res.setHeader('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
  }

  next();
}

function isAllowedCorsOrigin(origin, extraOrigins = []) {
  if (!origin) return true; // Mobile apps (Android APK), curl, webhooks, same-origin
  const normalized = String(origin).trim().replace(/\/$/, '').toLowerCase();

  const defaultAllowed = new Set([
    'https://czytella.pl',
    'https://www.czytella.pl',
    'https://czytella.vercel.app',
    'https://czytella-production.up.railway.app',
  ]);

  for (const extra of extraOrigins) {
    const clean = String(extra || '').trim().replace(/\/$/, '').toLowerCase();
    if (clean) defaultAllowed.add(clean);
  }

  if (defaultAllowed.has(normalized)) return true;

  // Local development origins (Flutter web dev server / localhost)
  if (/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(normalized)) {
    return true;
  }

  // Vercel preview deployments for Czytella
  if (/^https:\/\/czytella-[a-z0-9-]+\.vercel\.app$/.test(normalized)) {
    return true;
  }

  return false;
}

function buildCorsOptions({ appBaseUrl = '', envOrigins = process.env.CORS_ALLOWED_ORIGINS || '' } = {}) {
  const extra = [
    appBaseUrl,
    ...String(envOrigins)
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean),
  ];

  return {
    origin(origin, callback) {
      if (isAllowedCorsOrigin(origin, extra)) {
        return callback(null, true);
      }
      return callback(null, false);
    },
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization'],
    credentials: true,
    maxAge: 86400,
  };
}

module.exports = {
  DEFAULT_TOKEN_TTL_SECONDS,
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
  buildCorsOptions,
};
