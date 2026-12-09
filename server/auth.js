const crypto = require('crypto');

const CODE_EXPIRY_MINUTES = 15;

function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(String(password), salt, 64).toString('hex');
  return `${salt}:${derived}`;
}

function verifyPassword(password, storedHash) {
  if (!storedHash || typeof storedHash !== 'string' || !storedHash.includes(':')) {
    return false;
  }
  const [salt, originalHex] = storedHash.split(':');
  if (!salt || !originalHex) return false;
  try {
    const derived = crypto.scryptSync(String(password), salt, 64);
    const original = Buffer.from(originalHex, 'hex');
    if (derived.length !== original.length) return false;
    return crypto.timingSafeEqual(derived, original);
  } catch {
    return false;
  }
}

function generateVerificationCode() {
  return crypto.randomInt(100000, 1000000).toString();
}

function getVerificationExpiry() {
  return new Date(Date.now() + CODE_EXPIRY_MINUTES * 60 * 1000);
}

function isValidEmail(email) {
  if (!email || typeof email !== 'string') return false;
  const trimmed = email.trim();
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(trimmed);
}

async function _sendEmailViaResend({ to, subject, html, fallbackLog }) {
  const resendApiKey = process.env.RESEND_API_KEY;
  const fromEmail = process.env.EMAIL_FROM || 'Czytella <onboarding@resend.dev>';

  if (resendApiKey) {
    try {
      const response = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${resendApiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          from: fromEmail,
          to: [to],
          subject,
          html,
        }),
      });

      if (!response.ok) {
        const errText = await response.text();
        console.error(`❌ Failed to send email via Resend (${response.status}):`, errText);
        return { sent: false, provider: 'resend', error: errText };
      }

      console.log(`📧 Email sent to ${to} via Resend.`);
      return { sent: true, provider: 'resend' };
    } catch (err) {
      console.error('❌ Error calling Resend API:', err.message);
      return { sent: false, provider: 'resend', error: err.message };
    }
  }

  console.warn(fallbackLog);
  return { sent: false, provider: 'console' };
}

function buildSwissEmailHtml({
  eyebrow,
  title,
  introHtml,
  code,
  actionUrl = null,
  actionLabel = null,
  footerText,
}) {
  const safeEyebrow = escapeHtml(eyebrow);
  const safeTitle = escapeHtml(title);
  const safeCode = escapeHtml(code);
  const safeFooter = escapeHtml(footerText);

  const actionHtml = actionUrl && actionLabel
    ? `
      <div style="margin: 24px 0 8px;">
        <a href="${escapeHtml(actionUrl)}" style="display: inline-block; background-color: #E4002B; color: #FFFFFF; text-decoration: none; font-size: 13px; font-weight: 700; letter-spacing: 0.4px; text-transform: uppercase; padding: 13px 24px; border-radius: 0;">${escapeHtml(actionLabel)}</a>
      </div>
      <p style="margin: 12px 0 0; font-size: 12px; line-height: 1.5; color: #52525B;">
        Jeśli przycisk nie działa, otwórz ten link:<br>
        <a href="${escapeHtml(actionUrl)}" style="color: #E4002B; word-break: break-all;">${escapeHtml(actionUrl)}</a>
      </p>
    `
    : '';

  return `
    <div style="background-color: #F7F7F8; padding: 32px 16px; font-family: 'Helvetica Neue', Inter, Arial, sans-serif; color: #0A0A0B;">
      <div style="max-width: 520px; margin: 0 auto; background-color: #FFFFFF; border: 1px solid #E2E2E6; border-top: 4px solid #E4002B; border-radius: 0; padding: 32px 28px;">
        <div style="display: flex; align-items: center; justify-content: space-between; padding-bottom: 16px; margin-bottom: 24px; border-bottom: 1px solid #E2E2E6;">
          <span style="font-size: 13px; font-weight: 800; letter-spacing: 1.6px; text-transform: uppercase; color: #0A0A0B;">CZYTELLA</span>
          <span style="font-size: 11px; font-weight: 700; letter-spacing: 0.8px; text-transform: uppercase; color: #E4002B;">${safeEyebrow}</span>
        </div>
        <h2 style="margin: 0 0 12px; font-size: 22px; font-weight: 800; line-height: 1.25; letter-spacing: -0.3px; color: #0A0A0B;">${safeTitle}</h2>
        <div style="font-size: 14px; line-height: 1.55; color: #0A0A0B;">
          ${introHtml}
        </div>
        <div style="background-color: #F7F7F8; border: 1px solid #E2E2E6; border-left: 4px solid #E4002B; border-radius: 0; padding: 20px 16px; text-align: center; margin: 24px 0;">
          <div style="font-size: 11px; font-weight: 700; letter-spacing: 1px; text-transform: uppercase; color: #52525B; margin-bottom: 8px;">Kod jednorazowy</div>
          <span style="font-size: 32px; font-weight: 800; letter-spacing: 8px; color: #0A0A0B;">${safeCode}</span>
        </div>
        ${actionHtml}
        <p style="margin: 24px 0 0; padding-top: 16px; border-top: 1px solid #E2E2E6; font-size: 12px; line-height: 1.5; color: #52525B;">${safeFooter}</p>
      </div>
    </div>
  `;
}

/**
 * Sends a verification email using Resend API if RESEND_API_KEY is configured.
 * Falls back to logging the code on the server console when no email provider is set.
 */
async function sendVerificationEmail({ email, name, code, baseUrl }) {
  const cleanEmail = email.trim().toLowerCase();
  const verifyLink = baseUrl
    ? `${baseUrl.replace(/\/$/, '')}/api/auth/verify?email=${encodeURIComponent(cleanEmail)}&code=${encodeURIComponent(code)}`
    : null;

  const html = buildSwissEmailHtml({
    eyebrow: 'Rejestracja',
    title: `Witaj w Czytelli, ${name || 'Czytelniku'}!`,
    introHtml:
      '<p style="margin: 0;">Aby dokończyć rejestrację i uzyskać dostęp do panelu czytelnika, wpisz poniższy kod weryfikacyjny w aplikacji:</p>',
    code,
    actionUrl: verifyLink,
    actionLabel: 'Potwierdź adres e-mail',
    footerText: `Kod jest ważny przez ${CODE_EXPIRY_MINUTES} minut. Jeśli to nie Ty zakładałeś konto, zignoruj tę wiadomość.`,
  });

  return _sendEmailViaResend({
    to: cleanEmail,
    subject: `Czytella – kod weryfikacyjny: ${code}`,
    html,
    fallbackLog:
      `⚠️ RESEND_API_KEY not configured. Verification code for ${cleanEmail}: ${code}` +
      (verifyLink ? ` (link: ${verifyLink})` : ''),
  });
}

/**
 * Sends a password reset code email using Resend API if RESEND_API_KEY is configured.
 * Falls back to logging the code on the server console when no email provider is set.
 */
async function sendPasswordResetEmail({ email, name, code }) {
  const cleanEmail = email.trim().toLowerCase();
  const html = buildSwissEmailHtml({
    eyebrow: 'Zmiana hasła',
    title: 'Ustawienie nowego hasła w Czytelli',
    introHtml: `
      <p style="margin: 0 0 10px;">Cześć ${escapeHtml(name || 'Czytelniku')}! Otrzymaliśmy prośbę o ustawienie nowego hasła dla Twojego konta.</p>
      <p style="margin: 0;">Wpisz poniższy kod w aplikacji, aby ustawić nowe hasło:</p>
    `,
    code,
    footerText: `Kod jest ważny przez ${CODE_EXPIRY_MINUTES} minut. Jeśli to nie Ty prosiłeś o zmianę hasła, zignoruj tę wiadomość.`,
  });

  return _sendEmailViaResend({
    to: cleanEmail,
    subject: `Czytella – kod do zmiany hasła: ${code}`,
    html,
    fallbackLog: `⚠️ RESEND_API_KEY not configured. Password reset code for ${cleanEmail}: ${code}`,
  });
}

function escapeHtml(text) {
  return String(text || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function sanitizeUserProfile(profile) {
  if (!profile) return null;
  const {
    passwordHash,
    password_hash,
    verificationCode,
    verification_code,
    verificationExpiresAt,
    verification_expires_at,
    twoFactorSecret,
    two_factor_secret,
    twoFactorPendingSecret,
    two_factor_pending_secret,
    two_factor_enabled,
    ...safe
  } = profile;
  return {
    ...safe,
    twoFactorEnabled: Boolean(safe.twoFactorEnabled ?? two_factor_enabled ?? false),
  };
}

function extractClientIp(req) {
  if (!req || typeof req !== 'object') return 'Nieznane IP';
  const headers = req.headers || {};
  const forwarded = headers['x-forwarded-for'] || headers['X-Forwarded-For'];
  if (typeof forwarded === 'string' && forwarded.trim()) {
    const first = forwarded.split(',')[0].trim();
    if (first) return first.replace(/^::ffff:/, '');
  }
  const realIp = headers['x-real-ip'] || headers['X-Real-IP'];
  if (typeof realIp === 'string' && realIp.trim()) {
    return realIp.trim().replace(/^::ffff:/, '');
  }
  const rawIp = req.ip || (req.socket && req.socket.remoteAddress) || '';
  if (typeof rawIp === 'string' && rawIp.trim()) {
    return rawIp.trim().replace(/^::ffff:/, '');
  }
  return 'Nieznane IP';
}

function parseDeviceLabel(userAgent) {
  const ua = String(userAgent || '').trim();
  if (!ua) return 'Nieznane urządzenie';

  if (ua.includes('Dart/') || ua.toLowerCase().includes('flutter')) {
    if (ua.toLowerCase().includes('android')) return 'Aplikacja Czytella • Android';
    if (ua.toLowerCase().includes('ios') || ua.toLowerCase().includes('iphone') || ua.toLowerCase().includes('ipad')) {
      return 'Aplikacja Czytella • iOS';
    }
    if (ua.toLowerCase().includes('windows')) return 'Aplikacja Czytella • Windows';
    if (ua.toLowerCase().includes('macos')) return 'Aplikacja Czytella • macOS';
    return 'Aplikacja mobilna / desktop';
  }

  let browser = 'Przeglądarka';
  if (ua.includes('Edg/')) browser = 'Edge';
  else if (ua.includes('OPR/') || ua.includes('Opera')) browser = 'Opera';
  else if (ua.includes('Chrome/') && !ua.includes('Chromium')) browser = 'Chrome';
  else if (ua.includes('Firefox/')) browser = 'Firefox';
  else if (ua.includes('Safari/') && !ua.includes('Chrome/')) browser = 'Safari';

  let os = 'Nieznany system';
  if (ua.includes('Windows')) os = 'Windows';
  else if (ua.includes('Android')) os = 'Android';
  else if (ua.includes('iPhone') || ua.includes('iPad') || ua.includes('iOS')) os = 'iOS';
  else if (ua.includes('Mac OS X') || ua.includes('Macintosh')) os = 'macOS';
  else if (ua.includes('Linux')) os = 'Linux';

  return `${browser} • ${os}`;
}

function validatePasswordChangeInput({ currentPassword, newPassword }) {
  if (!currentPassword || String(currentPassword).length === 0) {
    return { valid: false, error: 'Podaj obecne hasło.' };
  }
  if (!newPassword || String(newPassword).length < 6) {
    return { valid: false, error: 'Nowe hasło musi mieć minimum 6 znaków.' };
  }
  if (String(currentPassword) === String(newPassword)) {
    return { valid: false, error: 'Nowe hasło musi różnić się od obecnego.' };
  }
  return { valid: true };
}

module.exports = {
  CODE_EXPIRY_MINUTES,
  hashPassword,
  verifyPassword,
  generateVerificationCode,
  getVerificationExpiry,
  isValidEmail,
  buildSwissEmailHtml,
  sendVerificationEmail,
  sendPasswordResetEmail,
  sanitizeUserProfile,
  extractClientIp,
  parseDeviceLabel,
  validatePasswordChangeInput,
};
