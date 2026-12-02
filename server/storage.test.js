const test = require('node:test');
const assert = require('node:assert/strict');
const {
  MAX_COVER_SIZE_BYTES,
  getExtensionForMime,
  sanitizeUserSegment,
  validateUploadFile,
  buildDownloadUrl,
} = require('./storage');

test('validateUploadFile rejects missing or empty file', () => {
  assert.equal(validateUploadFile(null).ok, false);
  assert.equal(validateUploadFile({ buffer: Buffer.alloc(0), mimetype: 'image/jpeg' }).ok, false);
});

test('validateUploadFile rejects unsupported mime types', () => {
  const res = validateUploadFile({
    buffer: Buffer.from('abc'),
    mimetype: 'application/pdf',
    size: 3,
  });
  assert.equal(res.ok, false);
  assert.equal(res.status, 400);
});

test('validateUploadFile rejects files larger than 5 MB', () => {
  const res = validateUploadFile({
    buffer: Buffer.from('abc'),
    mimetype: 'image/png',
    size: MAX_COVER_SIZE_BYTES + 1,
  });
  assert.equal(res.ok, false);
  assert.equal(res.status, 400);
});

test('validateUploadFile accepts valid image', () => {
  const res = validateUploadFile({
    buffer: Buffer.from('abc'),
    mimetype: 'image/webp',
    size: 1024,
  });
  assert.deepEqual(res, { ok: true });
});

test('getExtensionForMime maps supported image types', () => {
  assert.equal(getExtensionForMime('image/jpeg'), 'jpg');
  assert.equal(getExtensionForMime('image/jpg'), 'jpg');
  assert.equal(getExtensionForMime('image/png'), 'png');
  assert.equal(getExtensionForMime('image/webp'), 'webp');
});

test('sanitizeUserSegment cleans unsafe characters', () => {
  assert.equal(sanitizeUserSegment('user/../123'), 'user____123');
  assert.equal(sanitizeUserSegment(''), 'anonymous');
});

test('buildDownloadUrl formats standard Firebase Storage download URL', () => {
  const url = buildDownloadUrl(
    'czytella-media.firebasestorage.app',
    'covers/u1/photo.jpg',
    'tok-123'
  );
  assert.equal(
    url,
    'https://firebasestorage.googleapis.com/v0/b/czytella-media.firebasestorage.app/o/covers%2Fu1%2Fphoto.jpg?alt=media&token=tok-123'
  );
});
