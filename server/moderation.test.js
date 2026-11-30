'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { checkText, checkImageUrl, moderatePayload } = require('./moderation');

test('blocks Polish and English profanity including obfuscations', () => {
  const blockedSamples = [
    'kurwa mać',
    'k*rwa',
    'k.u.r.w.a',
    'kuuuurwa',
    'chuj ci w oko',
    'p1zd4',
    'wypierdalaj stąd',
    'what the fuck',
    'bitch please',
  ];

  for (const sample of blockedSamples) {
    const res = checkText(sample);
    assert.equal(res.ok, false, `Expected "${sample}" to be blocked`);
    assert.equal(res.category, 'profanity');
  }
});

test('blocks insults and hate speech', () => {
  const blockedSamples = [
    'ty debilu',
    'jesteś kretynem',
    'frajer i lamus',
    'ty śmieciu',
    'nigger',
    'kill yourself',
  ];

  for (const sample of blockedSamples) {
    const res = checkText(sample);
    assert.equal(res.ok, false, `Expected "${sample}" to be blocked`);
    assert.equal(res.category, 'insult');
  }
});

test('blocks nudity, sexual and 18+ content', () => {
  const blockedSamples = [
    'zdjęcia nago',
    'nagość i erotyka',
    'porno filmiki',
    'treści 18+ tylko dla dorosłych',
    'onlyfans link',
    'send nudes',
    'naked boobs',
  ];

  for (const sample of blockedSamples) {
    const res = checkText(sample);
    assert.equal(res.ok, false, `Expected "${sample}" to be blocked`);
    assert.equal(res.category, 'nudity');
  }
});

test('allows legitimate Polish book titles and normal descriptions', () => {
  const safeSamples = [
    'Zbrodnia i kara - Fiodor Dostojewski',
    'W pustyni i w puszczy',
    'Pan Tadeusz - Adam Mickiewicz',
    'Lalka - Bolesław Prus',
    'Skup książek używanych Warszawa Mokotów',
    'Szukam tomów z serii Wiedźmin, stan bardzo dobry',
    'Kura domowa i inne opowiadania',
    'Analiza matematyczna dla studentów',
    'Sextant i nawigacja morska',
    'Chętnie wymienię na Stephena Kinga lub Jacka Dukaja.',
  ];

  for (const sample of safeSamples) {
    const res = checkText(sample);
    assert.equal(res.ok, true, `Expected "${sample}" to be allowed, got: ${res.reason}`);
  }
});

test('blocks NSFW image URLs and non-image data URIs, allows safe book covers', () => {
  assert.equal(checkImageUrl('https://pornhub.com/img/cover.jpg').ok, false);
  assert.equal(checkImageUrl('https://example.com/uploads/nsfw_nude.png').ok, false);
  assert.equal(checkImageUrl('data:text/html;base64,PGgxPkhlbGxvPC9oMT4=').ok, false);

  assert.equal(checkImageUrl('https://covers.openlibrary.org/b/isbn/9788308064177-L.jpg').ok, true);
  assert.equal(checkImageUrl('data:image/jpeg;base64,/9j/4AAQSkZJRg==').ok, true);
});

test('moderatePayload identifies the offending field', () => {
  const res = moderatePayload(
    { title: 'Wiedźmin', author: 'Andrzej Sapkowski', description: 'Ale gówno' },
    { coverUrl: 'https://covers.openlibrary.org/b/isbn/9788375780635-L.jpg' }
  );
  assert.equal(res.ok, false);
  assert.equal(res.field, 'description');
  assert.equal(res.category, 'profanity');
});
