const { initializeApp, getApps, cert } = require('firebase-admin/app');
const { getStorage } = require('firebase-admin/storage');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const MAX_COVER_SIZE_BYTES = 5 * 1024 * 1024; // 5 MB
const ALLOWED_IMAGE_MIME_TYPES = new Set([
  'image/jpeg',
  'image/jpg',
  'image/png',
  'image/webp',
]);

const STORAGE_APP_NAME = 'czytella-storage';

function getBucketName() {
  const raw = String(process.env.FIREBASE_STORAGE_BUCKET || '').trim();
  if (!raw) return '';
  return raw.replace(/^gs:\/\//i, '').replace(/\/+$/, '');
}

function normalizeServiceAccount(parsed) {
  if (!parsed || typeof parsed !== 'object') return null;
  if (typeof parsed.private_key === 'string') {
    parsed.private_key = parsed.private_key.replace(/\\n/g, '\n');
  }
  return parsed;
}

function parseServiceAccountConfig() {
  const inlineJson = String(process.env.FIREBASE_SERVICE_ACCOUNT_JSON || '').trim();
  if (inlineJson) {
    try {
      if (inlineJson.startsWith('{')) {
        return normalizeServiceAccount(JSON.parse(inlineJson));
      }
      const decoded = Buffer.from(inlineJson, 'base64').toString('utf8');
      return normalizeServiceAccount(JSON.parse(decoded));
    } catch {
      return null;
    }
  }

  const accountPath = String(process.env.FIREBASE_SERVICE_ACCOUNT_PATH || '').trim();
  if (accountPath) {
    try {
      const resolved = path.isAbsolute(accountPath)
        ? accountPath
        : path.resolve(__dirname, accountPath);
      if (!fs.existsSync(resolved)) return null;
      return normalizeServiceAccount(JSON.parse(fs.readFileSync(resolved, 'utf8')));
    } catch {
      return null;
    }
  }

  return null;
}

function isFirebaseStorageConfigured() {
  return Boolean(getBucketName() && parseServiceAccountConfig());
}

function getExtensionForMime(mimetype) {
  const normalized = String(mimetype || '').toLowerCase().trim();
  if (normalized === 'image/png') return 'png';
  if (normalized === 'image/webp') return 'webp';
  return 'jpg';
}

function sanitizeUserSegment(userId) {
  const clean = String(userId || '')
    .trim()
    .replace(/[^a-zA-Z0-9_-]/g, '_');
  return clean || 'anonymous';
}

function validateUploadFile(file) {
  if (!file || !file.buffer || file.buffer.length === 0) {
    return {
      ok: false,
      status: 400,
      error: 'Nie wybrano pliku ze zdjęciem.',
    };
  }

  const mime = String(file.mimetype || '').toLowerCase().trim();
  if (!ALLOWED_IMAGE_MIME_TYPES.has(mime)) {
    return {
      ok: false,
      status: 400,
      error: 'Dozwolone są wyłącznie obrazy JPG, PNG lub WEBP.',
    };
  }

  const size = typeof file.size === 'number' ? file.size : file.buffer.length;
  if (size > MAX_COVER_SIZE_BYTES) {
    return {
      ok: false,
      status: 400,
      error: 'Zdjęcie jest zbyt duże. Maksymalny rozmiar to 5 MB.',
    };
  }

  return { ok: true };
}

function buildDownloadUrl(bucketName, objectPath, downloadToken) {
  return (
    `https://firebasestorage.googleapis.com/v0/b/${encodeURIComponent(bucketName)}` +
    `/o/${encodeURIComponent(objectPath)}?alt=media&token=${encodeURIComponent(downloadToken)}`
  );
}

function getStorageBucket() {
  const bucketName = getBucketName();
  const serviceAccount = parseServiceAccountConfig();
  if (!bucketName || !serviceAccount) {
    throw new Error('Firebase Storage is not configured on the server.');
  }

  let app = getApps().find((a) => a && a.name === STORAGE_APP_NAME);
  if (!app) {
    app = initializeApp(
      {
        credential: cert(serviceAccount),
        storageBucket: bucketName,
      },
      STORAGE_APP_NAME
    );
  }

  return { bucket: getStorage(app).bucket(bucketName), bucketName };
}

async function uploadCoverImage({ buffer, mimetype, userId }) {
  const { bucket, bucketName } = getStorageBucket();
  const ext = getExtensionForMime(mimetype);
  const safeUser = sanitizeUserSegment(userId);
  const uniqueSuffix = crypto.randomBytes(6).toString('hex');
  const objectPath = `covers/${safeUser}/${Date.now()}-${uniqueSuffix}.${ext}`;
  const downloadToken = crypto.randomUUID();

  const file = bucket.file(objectPath);
  await file.save(buffer, {
    resumable: false,
    metadata: {
      contentType: mimetype,
      cacheControl: 'public, max-age=31536000',
      metadata: {
        firebaseStorageDownloadTokens: downloadToken,
      },
    },
  });

  return {
    url: buildDownloadUrl(bucketName, objectPath, downloadToken),
    path: objectPath,
    size: buffer.length,
    contentType: mimetype,
  };
}

module.exports = {
  MAX_COVER_SIZE_BYTES,
  ALLOWED_IMAGE_MIME_TYPES,
  getBucketName,
  parseServiceAccountConfig,
  isFirebaseStorageConfigured,
  getExtensionForMime,
  sanitizeUserSegment,
  validateUploadFile,
  buildDownloadUrl,
  uploadCoverImage,
};
