import 'package:flutter_test/flutter_test.dart';
import 'package:czytella/services/content_filter_service.dart';

void main() {
  group('ContentFilterService', () {
    test('blocks Polish and English profanity including obfuscations', () {
      const samples = [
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
      for (final s in samples) {
        final res = ContentFilterService.checkText(s);
        expect(res.isAllowed, isFalse, reason: 'Expected "$s" to be blocked');
        expect(res.category, equals('profanity'));
      }
    });

    test('blocks insults and hate speech', () {
      const samples = [
        'ty debilu',
        'jesteś kretynem',
        'frajer i lamus',
        'ty śmieciu',
        'kill yourself',
      ];
      for (final s in samples) {
        final res = ContentFilterService.checkText(s);
        expect(res.isAllowed, isFalse, reason: 'Expected "$s" to be blocked');
        expect(res.category, equals('insult'));
      }
    });

    test('blocks nudity and 18+ content', () {
      const samples = [
        'zdjęcia nago',
        'nagość i erotyka',
        'porno filmiki',
        'treści 18+ tylko dla dorosłych',
        'onlyfans link',
        'send nudes',
        'naked boobs',
      ];
      for (final s in samples) {
        final res = ContentFilterService.checkText(s);
        expect(res.isAllowed, isFalse, reason: 'Expected "$s" to be blocked');
        expect(res.category, equals('nudity'));
      }
    });

    test('allows legitimate Polish book titles and descriptions', () {
      const samples = [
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
      for (final s in samples) {
        final res = ContentFilterService.checkText(s);
        expect(res.isAllowed, isTrue, reason: 'Expected "$s" to be allowed');
      }
    });

    test('validates image URLs and data URIs', () {
      expect(
        ContentFilterService.checkImageUrl('https://pornhub.com/img/cover.jpg').isAllowed,
        isFalse,
      );
      expect(
        ContentFilterService.checkImageUrl('https://example.com/nsfw_nude.png').isAllowed,
        isFalse,
      );
      expect(
        ContentFilterService.checkImageUrl('data:text/html;base64,PGgxPkhlbGxvPC9oMT4=').isAllowed,
        isFalse,
      );
      expect(
        ContentFilterService.checkImageUrl('https://covers.openlibrary.org/b/isbn/9788308064177-L.jpg').isAllowed,
        isTrue,
      );
      expect(
        ContentFilterService.checkImageUrl('data:image/jpeg;base64,/9j/4AAQSkZJRg==').isAllowed,
        isTrue,
      );
    });
  });
}
