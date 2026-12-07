import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:czytella/models/book.dart';
import 'package:czytella/services/isbn_lookup_service.dart';

void main() {
  group('IsbnLookupService Tests', () {
    test('normalizes ISBN with various spaces, dashes and case', () {
      expect(IsbnLookupService.normalizeIsbn(' 978-83-7578-063-5 '), '9788375780635');
      expect(IsbnLookupService.normalizeIsbn('0-306-40615-2'), '0306406152');
      expect(IsbnLookupService.normalizeIsbn('0-19-853453-x'), '019853453X');
      expect(IsbnLookupService.normalizeIsbn('ISBN: 978 83 240 7984 1'), '9788324079841');
    });

    test('validates correct ISBN-10 and ISBN-13 formats', () {
      expect(IsbnLookupService.isValidIsbnFormat('9788375780635'), isTrue);
      expect(IsbnLookupService.isValidIsbnFormat('019853453X'), isTrue);
      expect(IsbnLookupService.isValidIsbnFormat('978-83-7578-063-5'), isTrue);
      expect(IsbnLookupService.isValidIsbnFormat('123'), isFalse);
      expect(IsbnLookupService.isValidIsbnFormat('9788375780635999'), isFalse);
    });

    test('instant lookup for curated demo ISBNs', () async {
      final book = await IsbnLookupService.lookupIsbn('9788375780635');
      expect(book, isNotNull);
      expect(book!.title, contains('Ostatnie życzenie'));
      expect(book.author, contains('Sapkowski'));
    });

    test('fallback book object returned for novel ISBNs', () async {
      IsbnLookupService.testHttpClient = MockClient(
        (_) async => http.Response('Not found', 404),
      );
      addTearDown(() => IsbnLookupService.testHttpClient = null);

      // 13-digit dummy ISBN that does not exist in any catalog
      const dummyIsbn = '9788390000000';
      final book = await IsbnLookupService.lookupIsbn(dummyIsbn);
      expect(book, isNotNull);
      expect(book!.isbn, dummyIsbn);
      expect(book.title, contains('ISBN: $dummyIsbn'));
    });

    test('fetches cover and description automatically from backend /api/isbn/:isbn', () async {
      IsbnLookupService.testHttpClient = MockClient((request) async {
        if (request.url.path == '/api/isbn/9788324079841') {
          return http.Response.bytes(
            utf8.encode(json.encode({
              'found': true,
              'book': {
                'isbn': '9788324079841',
                'title': 'Empuzjon',
                'author': 'Olga Tokarczuk',
                'description': 'Powieść grozy osadzona w uzdrowisku Görbersdorf.',
                'coverUrl': 'https://books.google.com/books/content?id=test123',
                'categories': ['Literatura piękna'],
              },
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });
      addTearDown(() => IsbnLookupService.testHttpClient = null);

      final book = await IsbnLookupService.lookupIsbn('978-83-240-7984-1');
      expect(book, isNotNull);
      expect(book!.title, 'Empuzjon');
      expect(book.author, 'Olga Tokarczuk');
      expect(book.description, contains('Görbersdorf'));
      expect(book.coverUrl, 'https://books.google.com/books/content?id=test123');
    });

    test('enriches Biblioteka Narodowa result with Google Books cover and description when backend is unavailable', () async {
      IsbnLookupService.testHttpClient = MockClient((request) async {
        if (request.url.path.startsWith('/api/isbn/')) {
          return http.Response('Server unavailable', 503);
        }
        if (request.url.host == 'data.bn.org.pl') {
          return http.Response.bytes(
            utf8.encode(json.encode({
              'bibs': [
                {
                  'title': 'Księgi Jakubowe / Olga Tokarczuk.',
                  'author': 'Tokarczuk, Olga (1962- ).',
                  'publisher': 'Wydawnictwo Literackie,',
                  'publicationYear': '2014',
                  'genre': 'Powieść historyczna',
                }
              ],
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.host == 'www.googleapis.com') {
          return http.Response.bytes(
            utf8.encode(json.encode({
              'totalItems': 1,
              'items': [
                {
                  'volumeInfo': {
                    'title': 'Księgi Jakubowe',
                    'authors': ['Olga Tokarczuk'],
                    'description': 'Monumentalna opowieść o Jakubie Franku.',
                    'imageLinks': {
                      'thumbnail': 'http://books.google.com/books/content?id=kj1',
                    },
                  },
                }
              ],
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });
      addTearDown(() => IsbnLookupService.testHttpClient = null);

      final book = await IsbnLookupService.lookupIsbn('9788308054192');
      expect(book, isNotNull);
      expect(book!.title, 'Księgi Jakubowe');
      expect(book.author, 'Olga Tokarczuk');
      expect(book.description, 'Monumentalna opowieść o Jakubie Franku.');
      expect(book.coverUrl, 'https://books.google.com/books/content?id=kj1');
    });

    test('fetchBookDescription ignores placeholder ISBN and falls back to title+author', () async {
      final queriedUrls = <String>[];
      IsbnLookupService.testHttpClient = MockClient((request) async {
        queriedUrls.add(request.url.toString());
        if (request.url.host == 'www.googleapis.com' &&
            (request.url.queryParameters['q']?.contains('intitle:') ?? false)) {
          return http.Response.bytes(
            utf8.encode(json.encode({
              'totalItems': 1,
              'items': [
                {
                  'volumeInfo': {
                    'description':
                        '<p>Kultowa powieść science fiction o planecie Arrakis.</p>',
                  },
                }
              ],
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });
      addTearDown(() => IsbnLookupService.testHttpClient = null);

      final book = Book(
        id: 'b_test',
        isbn: IsbnLookupService.placeholderIsbn,
        title: 'Diuna',
        author: 'Frank Herbert',
      );
      final desc = await IsbnLookupService.fetchBookDescription(book);

      expect(desc, 'Kultowa powieść science fiction o planecie Arrakis.');
      expect(
        queriedUrls.any((u) => u.contains(IsbnLookupService.placeholderIsbn)),
        isFalse,
      );
    });

    test('fetchBookDescription uses backend /api/books/description when available', () async {
      IsbnLookupService.testHttpClient = MockClient((request) async {
        if (request.url.path == '/api/books/description' &&
            request.url.queryParameters['title'] == 'Zbrodnia i kara') {
          return http.Response.bytes(
            utf8.encode(json.encode({
              'found': true,
              'description': 'Powieść Fiodora Dostojewskiego o Rodionie Raskolnikowie.',
              'source': 'wikipedia_pl',
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });
      addTearDown(() => IsbnLookupService.testHttpClient = null);

      final book = Book(
        id: 'b_backend_desc',
        isbn: IsbnLookupService.placeholderIsbn,
        title: 'Zbrodnia i kara',
        author: 'Fiodor Dostojewski',
      );
      final desc = await IsbnLookupService.fetchBookDescription(book);

      expect(desc, 'Powieść Fiodora Dostojewskiego o Rodionie Raskolnikowie.');
    });

    test('fetchBookDescription falls back to Polish Wikipedia search on 429 + disambiguation', () async {
      IsbnLookupService.testHttpClient = MockClient((request) async {
        if (request.url.path == '/api/books/description') {
          return http.Response('Unavailable', 503);
        }
        if (request.url.host == 'www.googleapis.com') {
          return http.Response('Too Many Requests', 429);
        }
        if (request.url.host == 'openlibrary.org') {
          return http.Response(json.encode({'docs': []}), 200);
        }
        if (request.url.host == 'pl.wikipedia.org' &&
            request.url.path == '/api/rest_v1/page/summary/Diuna') {
          return http.Response.bytes(
            utf8.encode(json.encode({'type': 'disambiguation'})),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.host == 'pl.wikipedia.org' &&
            request.url.path == '/w/api.php') {
          return http.Response.bytes(
            utf8.encode(json.encode({
              'query': {
                'search': [
                  {'title': 'Frank Herbert'},
                  {'title': 'Diuna (powieść)'},
                ],
              },
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.host == 'pl.wikipedia.org' &&
            request.url.path == '/api/rest_v1/page/summary/Diuna_(powie%C5%9B%C4%87)') {
          return http.Response.bytes(
            utf8.encode(json.encode({
              'type': 'standard',
              'extract':
                  'Diuna – powieść fantastycznonaukowa napisana przez Franka Herberta, uhonorowana nagrodą Nebula i Hugo.',
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });
      addTearDown(() => IsbnLookupService.testHttpClient = null);

      final book = Book(
        id: 'b_wiki_search',
        isbn: IsbnLookupService.placeholderIsbn,
        title: 'Diuna',
        author: 'Frank Herbert',
      );
      final desc = await IsbnLookupService.fetchBookDescription(book);

      expect(desc, contains('powieść fantastycznonaukowa'));
    });

    test('fetchBookDescription translates English fallback description to Polish', () async {
      IsbnLookupService.testHttpClient = MockClient((request) async {
        if (request.url.host == 'openlibrary.org' &&
            request.url.path == '/search.json') {
          return http.Response.bytes(
            utf8.encode(json.encode({
              'docs': [
                {'key': '/works/OL123W'},
              ],
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.host == 'openlibrary.org' &&
            request.url.path == '/works/OL123W.json') {
          return http.Response.bytes(
            utf8.encode(json.encode({
              'description':
                  'A classic science fiction novel set on a desert planet.',
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.host == 'translate.googleapis.com') {
          return http.Response.bytes(
            utf8.encode(json.encode([
              [
                [
                  'Klasyczna powieść science fiction osadzona na pustynnej planecie.',
                  'A classic science fiction novel set on a desert planet.',
                ],
              ],
            ])),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });
      addTearDown(() => IsbnLookupService.testHttpClient = null);

      final book = Book(
        id: 'b_translate_test',
        isbn: IsbnLookupService.placeholderIsbn,
        title: 'Unknown SciFi Book',
        author: 'Jane Doe',
      );
      final desc = await IsbnLookupService.fetchBookDescription(book);

      expect(
        desc,
        'Klasyczna powieść science fiction osadzona na pustynnej planecie.',
      );
    });
  });
}
