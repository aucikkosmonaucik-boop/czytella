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

/**
 * Sends a verification email using Resend API if RESEND_API_KEY is configured.
 * Falls back to logging the code on the server console when no email provider is set.
 */
async function sendVerificationEmail({ email, name, code, baseUrl }) {
  const cleanEmail = email.trim().toLowerCase();
  const verifyLink = baseUrl
    ? `${baseUrl.replace(/\/$/, '')}/api/auth/verify?email=${encodeURIComponent(cleanEmail)}&code=${encodeURIComponent(code)}`
    : null;

  const html = `
    <div style="font-family: Arial, sans-serif; max-width: 520px; margin: 0 auto; padding: 24px; color: #222;">
      <h2 style="color: #2E7D32; margin-bottom: 8px;">Witaj w Czytelli, ${escapeHtml(name || 'Czytelniku')}!</h2>
      <p>Aby dokończyć rejestrację i uzyskać dostęp do panelu czytelnika, wpisz poniższy kod weryfikacyjny w aplikacji:</p>
      <div style="background: #F1F8E9; border: 1px solid #AED581; border-radius: 10px; padding: 16px; text-align: center; margin: 20px 0;">
        <span style="font-size: 32px; font-weight: bold; letter-spacing: 6px; color: #1B5E20;">${code}</span>
      </div>
      ${verifyLink ? `<p>Możesz też kliknąć poniższy link, aby od razu potwierdzić adres e-mail:<br><a href="${verifyLink}" style="color: #2E7D32;">Potwierdź adres e-mail</a></p>` : ''}
      <p style="font-size: 12px; color: #666;">Kod jest ważny przez ${CODE_EXPIRY_MINUTES} minut. Jeśli to nie Ty zakładałeś konto, zignoruj tę wiadomość.</p>
    </div>
  `;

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
  const html = `
    <div style="font-family: Arial, sans-serif; max-width: 520px; margin: 0 auto; padding: 24px; color: #222;">
      <h2 style="color: #2E7D32; margin-bottom: 8px;">Ustawienie nowego hasła w Czytelli</h2>
      <p>Cześć ${escapeHtml(name || 'Czytelniku')}! Otrzymaliśmy prośbę o ustawienie nowego hasła dla Twojego konta.</p>
      <p>Wpisz poniższy kod w aplikacji, aby ustawić nowe hasło:</p>
      <div style="background: #F1F8E9; border: 1px solid #AED581; border-radius: 10px; padding: 16px; text-align: center; margin: 20px 0;">
        <span style="font-size: 32px; font-weight: bold; letter-spacing: 6px; color: #1B5E20;">${code}</span>
      </div>
      <p style="font-size: 12px; color: #666;">Kod jest ważny przez ${CODE_EXPIRY_MINUTES} minut. Jeśli to nie Ty prosiłeś o zmianę hasła, zignoruj tę wiadomość.</p>
    </div>
  `;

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
    ...safe
  } = profile;
  return safe;
}

module.exports = {
  CODE_EXPIRY_MINUTES,
  hashPassword,
  verifyPassword,
  generateVerificationCode,
  getVerificationExpiry,
  isValidEmail,
  sendVerificationEmail,
  sendPasswordResetEmail,
  sanitizeUserProfile,
};
