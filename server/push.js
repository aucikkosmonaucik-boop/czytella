const { initializeApp, getApps, cert } = require('firebase-admin/app');
const { getMessaging } = require('firebase-admin/messaging');
const fs = require('fs');
const path = require('path');
const { parseServiceAccountConfig } = require('./storage');

const MESSAGING_APP_NAME = 'czytella-messaging';
const MAX_MULTICAST_BATCH = 500;
const INVALID_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

function resolvePushServiceAccount() {
  const fromEnv = parseServiceAccountConfig();
  if (fromEnv) return fromEnv;

  const localPath = path.join(__dirname, 'firebase-service-account.json');
  if (fs.existsSync(localPath)) {
    try {
      const parsed = JSON.parse(fs.readFileSync(localPath, 'utf8'));
      if (parsed && typeof parsed.private_key === 'string') {
        parsed.private_key = parsed.private_key.replace(/\\n/g, '\n');
      }
      return parsed;
    } catch {
      return null;
    }
  }
  return null;
}

function isPushConfigured() {
  return Boolean(resolvePushServiceAccount());
}

function getMessagingClient() {
  const serviceAccount = resolvePushServiceAccount();
  if (!serviceAccount) {
    throw new Error('Firebase Messaging is not configured on the server.');
  }

  let app = getApps().find((a) => a && a.name === MESSAGING_APP_NAME);
  if (!app) {
    app = initializeApp(
      {
        credential: cert(serviceAccount),
      },
      MESSAGING_APP_NAME
    );
  }
  return getMessaging(app);
}

function sanitizeDataPayload(data) {
  if (!data || typeof data !== 'object') return {};
  const result = {};
  for (const [key, value] of Object.entries(data)) {
    if (value === undefined || value === null) continue;
    result[String(key)] = String(value);
  }
  return result;
}

function deduplicateTokens(tokens) {
  if (!Array.isArray(tokens)) return [];
  const seen = new Set();
  const out = [];
  for (const raw of tokens) {
    const clean = String(raw || '').trim();
    if (!clean || seen.has(clean)) continue;
    seen.add(clean);
    out.push(clean);
  }
  return out;
}

async function sendPushToTokens({
  tokens,
  title,
  body,
  data = {},
  onInvalidTokens,
  messagingClient,
}) {
  const uniqueTokens = deduplicateTokens(tokens);
  if (uniqueTokens.length === 0) {
    return { sent: 0, failed: 0, invalidTokens: [], skipped: true };
  }

  let client = messagingClient;
  if (!client) {
    if (!isPushConfigured()) {
      return { sent: 0, failed: 0, invalidTokens: [], skipped: true };
    }
    client = getMessagingClient();
  }

  const cleanTitle = String(title || 'Czytella').trim().slice(0, 200);
  const cleanBody = String(body || '').trim().slice(0, 1000);
  const stringData = sanitizeDataPayload(data);

  let sent = 0;
  let failed = 0;
  const invalidTokens = [];

  for (let i = 0; i < uniqueTokens.length; i += MAX_MULTICAST_BATCH) {
    const batch = uniqueTokens.slice(i, i + MAX_MULTICAST_BATCH);
    const response = await client.sendEachForMulticast({
      tokens: batch,
      notification: {
        title: cleanTitle,
        body: cleanBody,
      },
      data: stringData,
      android: {
        priority: 'high',
        notification: {
          channelId: 'czytella_default',
          sound: 'default',
          color: '#E4002B',
          tag: stringData.conversationId || undefined,
        },
      },
      apns: {
        payload: {
          aps: {
            sound: 'default',
          },
        },
      },
      webpush: {
        notification: {
          icon: 'https://czytella.pl/icons/Icon-192.png',
          badge: 'https://czytella.pl/favicon.png',
          tag: stringData.conversationId || 'czytella',
          renotify: true,
        },
        fcmOptions: {
          link: stringData.url
            ? (stringData.url.startsWith('http')
                ? stringData.url
                : `https://czytella.pl${stringData.url.startsWith('/') ? '' : '/'}${stringData.url}`)
            : 'https://czytella.pl/',
        },
      },
    });

    sent += response.successCount || 0;
    failed += response.failureCount || 0;

    if (Array.isArray(response.responses)) {
      response.responses.forEach((resp, idx) => {
        if (!resp.success && resp.error && INVALID_TOKEN_CODES.has(resp.error.code)) {
          invalidTokens.push(batch[idx]);
        }
      });
    }
  }

  if (invalidTokens.length > 0 && typeof onInvalidTokens === 'function') {
    await onInvalidTokens(invalidTokens);
  }

  return { sent, failed, invalidTokens, skipped: false };
}

module.exports = {
  isPushConfigured,
  resolvePushServiceAccount,
  sanitizeDataPayload,
  deduplicateTokens,
  sendPushToTokens,
};
