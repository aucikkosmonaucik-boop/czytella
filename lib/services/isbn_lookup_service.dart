import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/book.dart';
import 'api_service.dart';

class SampleIsbn {
  final String isbn;
  final String title;
  final String author;
  final String genre;
  final String? coverUrl;
  final String? description;

  const SampleIsbn({
    required this.isbn,
    required this.title,
    required this.author,
    required this.genre,
    this.coverUrl,
    this.description,
  });
}

class IsbnLookupService {
  @visibleForTesting
  static http.Client? testHttpClient;

  static Future<http.Response> _httpGet(Uri uri, Duration timeout) {
    final client = testHttpClient;
    if (client != null) {
      return client.get(uri).timeout(timeout);
    }
    return http.get(uri).timeout(timeout);
  }

  /// Curated preset books for instant lookup and scanner testing
  static const List<SampleIsbn> demoIsbns = [
    SampleIsbn(
      isbn: '9788308064177',
      title: 'Bieguni',
      author: 'Olga Tokarczuk',
      genre: 'Literatura piękna',
      coverUrl: 'https://covers.openlibrary.org/b/isbn/9788308064177-L.jpg',
      description:
          'Nagrodzona Nagrodą Bookera i Nike powieść Olgi Tokarczuk o współczesnych nomadach, podróżowaniu i ludzkiej potrzebie ciągłego ruchu.',
    ),
    SampleIsbn(
      isbn: '9788375780635',
      title: 'Ostatnie życzenie',
      author: 'Andrzej Sapkowski',
      genre: 'Fantastyka',
      coverUrl: 'https://covers.openlibrary.org/b/isbn/9788375780635-L.jpg',
      description:
          'Pierwszy tom opowiadań o wiedźminie Geralcie z Rivii, otwierający kultową sagę fantasy Andrzeja Sapkowskiego.',
    ),
    SampleIsbn(
      isbn: '9788375155280',
      title: 'Kasacja',
      author: 'Remigiusz Mróz',
      genre: 'Kryminał',
      coverUrl: 'https://covers.openlibrary.org/b/isbn/9788375155280-L.jpg',
      description:
          'Pierwszy tom serii z Joanną Chyłką. Prawniczka podejmuje się obrony syna milionera oskarżonego o podwójne morderstwo.',
    ),
    SampleIsbn(
      isbn: '9788308047972',
      title: 'Lód',
      author: 'Jacek Dukaj',
      genre: 'Fantastyka / Sci-Fi',
      coverUrl: 'https://covers.openlibrary.org/b/isbn/9788308047972-L.jpg',
      description:
          'Monumentalna powieść alternatywnej historii rozgrywająca się w skutej wiecznym lodem Rosji carskiej po upadku meteorytu tunguskiego.',
    ),
    SampleIsbn(
      isbn: '9788308075302',
      title: 'Solaris',
      author: 'Stanisław Lem',
      genre: 'Science Fiction',
      coverUrl: 'https://covers.openlibrary.org/b/isbn/9788308075302-L.jpg',
      description:
          'Klasyka światowej fantastyki naukowej o próbie kontaktu ludzkości z oceanicznym, myślącym organizmem na odległej planecie Solaris.',
    ),
    SampleIsbn(
      isbn: '9788328700581',
      title: '1984',
      author: 'George Orwell',
      genre: 'Klasyka / Dystopia',
      coverUrl: 'https://covers.openlibrary.org/b/isbn/9788328700581-L.jpg',
      description:
          'Słynna antyutopia przedstawiająca totalitarne państwo Oceanii, wszechobecną inwigilację Wielkiego Brata i manipulację językiem.',
    ),
    SampleIsbn(
      isbn: '9788381162470',
      title: 'Lśnienie',
      author: 'Stephen King',
      genre: 'Horror / Thriller',
      coverUrl: 'https://covers.openlibrary.org/b/isbn/9788381162470-L.jpg',
      description:
          'Kultowy horror o rodzinie Torrance’ów uwięzionej na zimę w odciętym od świata hotelu Panorama, gdzie budzą się mroczne siły.',
    ),
    SampleIsbn(
      isbn: '9788324404551',
      title: 'Hobbit, czyli tam i z powrotem',
      author: 'J.R.R. Tolkien',
      genre: 'Fantastyka',
      coverUrl: 'https://covers.openlibrary.org/b/isbn/9788324404551-L.jpg',
      description:
          'Opowieść o niezwykłej wyprawie hobbita Bilbo Bagginsa, czarodzieja Gandalfa i trzynastu krasnoludów po skarb strzeżony przez smoka Smauga.',
    ),
  ];

  /// Normalize ISBN string: remove dashes, spaces, and non-ISBN characters
  static String normalizeIsbn(String input) {
    return input.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase();
  }

  /// Check if string looks like valid ISBN-10 or ISBN-13
  static bool isValidIsbnFormat(String input) {
    final cleaned = normalizeIsbn(input);
    if (cleaned.length == 10) {
      return RegExp(r'^\d{9}[\dX]$').hasMatch(cleaned);
    } else if (cleaned.length == 13) {
      return RegExp(r'^\d{13}$').hasMatch(cleaned);
    }
    return false;
  }

  static String _cleanBnTitle(String rawTitle) {
    var title = rawTitle.trim();
    if (title.contains(' / ')) {
      final parts = title.split(' / ');
      title = parts[0].trim();
    }
    title = title.replaceAll(RegExp(r'[\s\.,;:]+$'), '');
    return title.isEmpty ? rawTitle : title;
  }

  static String _cleanBnAuthor(String rawAuthor) {
    var author = rawAuthor.trim();
    author = author.replaceAll(RegExp(r'\s*\(\s*\d{4}[^)]*\)'), '');
    final commaIndex = author.indexOf(',');
    if (commaIndex != -1) {
      final lastName = author.substring(0, commaIndex).replaceAll(RegExp(r'[\s\.,;:]+$'), '').trim();
      final rest = author.substring(commaIndex + 1).trim();
      final firstName = rest.split(RegExp(r'\s+')).first.replaceAll(RegExp(r'[\s\.,;:]+$'), '');
      author = firstName.isNotEmpty ? '$firstName $lastName' : lastName;
    }
    author = author.replaceAll(RegExp(r'[\s\.,;:]+$'), '');
    return author.isEmpty ? rawAuthor : author;
  }

  /// Look up book details by ISBN.
  /// 1) Checks preset catalog for instant recognition
  /// 2) Queries Czytella backend (/api/isbn/:isbn) which merges BN, Google Books & Open Library (CORS-free on Web)
  /// 3) Falls back to direct Biblioteka Narodowa + Google Books + Open Library enrichment
  /// 4) Generates editable fallback book record
  static Future<Book?> lookupIsbn(String rawIsbn) async {
    final isbn = normalizeIsbn(rawIsbn);
    if (isbn.isEmpty) return null;

    // 1) Check fast preset catalog first
    final presetMatch = demoIsbns.firstWhere(
      (p) => normalizeIsbn(p.isbn) == isbn,
      orElse: () => const SampleIsbn(isbn: '', title: '', author: '', genre: ''),
    );

    if (presetMatch.isbn.isNotEmpty) {
      return Book(
        id: 'book_${DateTime.now().millisecondsSinceEpoch}',
        isbn: isbn,
        title: presetMatch.title,
        author: presetMatch.author,
        categories: [presetMatch.genre],
        coverUrl: presetMatch.coverUrl,
        description: presetMatch.description ??
            'Książka: ${presetMatch.title} autorstwa ${presetMatch.author}. Gatunek: ${presetMatch.genre}.',
        condition: BookCondition.veryGood,
      );
    }

    // 2) Try Czytella backend proxy endpoint (works identically on APK, Android browser & Web without CORS)
    final backendBook = await _lookupViaBackend(isbn);
    if (backendBook != null) {
      return backendBook;
    }

    // 3) Direct client-side multi-source lookup & enrichment
    String? bnTitle;
    String? bnAuthor;
    String? bnPublisher;
    int? bnPublishYear;
    String? bnGenre;

    try {
      final bnUrl = Uri.parse(
        'https://data.bn.org.pl/api/institutions/bibs.json?isbnIssn=$isbn',
      );
      final response = await _httpGet(bnUrl, const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final data = json.decode(utf8.decode(response.bodyBytes));
        final bibs = data['bibs'] as List<dynamic>?;
        if (bibs != null && bibs.isNotEmpty) {
          final firstBib = bibs[0] as Map<String, dynamic>;
          final rawTitle = firstBib['title'] as String?;
          final rawAuthor = firstBib['author'] as String?;

          if (rawTitle != null && rawTitle.isNotEmpty) {
            bnTitle = _cleanBnTitle(rawTitle);
            bnAuthor = rawAuthor != null && rawAuthor.isNotEmpty
                ? _cleanBnAuthor(rawAuthor)
                : 'Autor nieznany';
            bnPublisher = (firstBib['publisher'] as String?)
                ?.replaceAll(RegExp(r'[\s\.,;:]+$'), '');
            final pubYearStr = firstBib['publicationYear'] as String?;
            if (pubYearStr != null) {
              final yearMatch = RegExp(r'\b\d{4}\b').firstMatch(pubYearStr);
              if (yearMatch != null) {
                bnPublishYear = int.tryParse(yearMatch.group(0)!);
              }
            }
            bnGenre = (firstBib['genre'] as String?) ??
                (firstBib['domain'] as String?) ??
                'Literatura';
          }
        }
      }
    } catch (e) {
      debugPrint('Biblioteka Narodowa lookup error: $e');
    }

    // Query Google Books (by ISBN first, and by title+author if BN gave us title)
    final gbIsbn = await _fetchGoogleBooksVolume('isbn:$isbn');
    Map<String, dynamic>? gbByTitle;
    if (bnTitle != null &&
        (gbIsbn == null ||
            (gbIsbn['description'] as String? ?? '').isEmpty ||
            gbIsbn['coverUrl'] == null)) {
      final cleanTitle = Uri.encodeComponent(bnTitle);
      final authorQuery = (bnAuthor != null &&
              bnAuthor.isNotEmpty &&
              !bnAuthor.toLowerCase().contains('nieznan'))
          ? '+inauthor:${Uri.encodeComponent(bnAuthor)}'
          : '';
      gbByTitle = await _fetchGoogleBooksVolume('intitle:$cleanTitle$authorQuery');
    }

    final gbMerged = gbIsbn ?? gbByTitle;
    final gbDescription = (gbIsbn?['description'] as String? ?? '').isNotEmpty
        ? gbIsbn!['description'] as String
        : (gbByTitle?['description'] as String? ?? '');
    final gbCover =
        (gbIsbn?['coverUrl'] as String?) ?? (gbByTitle?['coverUrl'] as String?);

    // If Biblioteka Narodowa found the book, return it enriched with Google Books / Open Library cover & description
    if (bnTitle != null) {
      String description = gbDescription;
      String? coverUrl = gbCover;

      if (description.isEmpty || coverUrl == null) {
        final olExtra = await _fetchOpenLibraryExtra(isbn);
        if (description.isEmpty && (olExtra['description'] as String? ?? '').isNotEmpty) {
          description = olExtra['description'] as String;
        }
        coverUrl ??= olExtra['coverUrl'] as String?;
      }

      coverUrl ??= 'https://covers.openlibrary.org/b/isbn/$isbn-M.jpg?default=false';

      return Book(
        id: 'book_${DateTime.now().millisecondsSinceEpoch}',
        isbn: isbn,
        title: bnTitle,
        author: bnAuthor ?? 'Autor nieznany',
        publisher: bnPublisher,
        publishYear: bnPublishYear ?? (gbMerged?['publishYear'] as int?),
        pageCount: gbMerged?['pageCount'] as int?,
        categories: [bnGenre ?? 'Literatura'],
        description: description.isNotEmpty
            ? description
            : 'Książka: $bnTitle, autor: ${bnAuthor ?? 'Autor nieznany'}.',
        coverUrl: coverUrl,
        condition: BookCondition.veryGood,
      );
    }

    // 4) If Google Books found the book directly
    if (gbMerged != null && (gbMerged['title'] as String? ?? '').isNotEmpty) {
      String description = gbDescription;
      String? coverUrl = gbCover;
      if (description.isEmpty || coverUrl == null) {
        final olExtra = await _fetchOpenLibraryExtra(isbn);
        if (description.isEmpty && (olExtra['description'] as String? ?? '').isNotEmpty) {
          description = olExtra['description'] as String;
        }
        coverUrl ??= olExtra['coverUrl'] as String?;
      }
      coverUrl ??= 'https://covers.openlibrary.org/b/isbn/$isbn-M.jpg?default=false';

      final categories = (gbMerged['categories'] as List<String>?) ?? [];
      return Book(
        id: 'book_${DateTime.now().millisecondsSinceEpoch}',
        isbn: isbn,
        title: gbMerged['title'] as String,
        author: (gbMerged['author'] as String?) ?? 'Nieznany autor',
        description: description,
        coverUrl: coverUrl,
        publisher: gbMerged['publisher'] as String?,
        publishYear: gbMerged['publishYear'] as int?,
        pageCount: gbMerged['pageCount'] as int?,
        categories: categories.isNotEmpty ? categories : ['Literatura'],
        condition: BookCondition.veryGood,
      );
    }

    // 5) Try Open Library API directly
    try {
      final openLibUrl = Uri.parse(
        'https://openlibrary.org/api/books?bibkeys=ISBN:$isbn&format=json&jscmd=data',
      );
      final response = await _httpGet(openLibUrl, const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final key = 'ISBN:$isbn';
        if (data.containsKey(key)) {
          final bookData = data[key];
          final title = bookData['title'] ?? 'Nieznany tytuł';
          final authorsList = bookData['authors'] as List<dynamic>?;
          final author = authorsList != null && authorsList.isNotEmpty
              ? authorsList.map((a) => a['name']).join(', ')
              : 'Nieznany autor';
          final numberOfPages = bookData['number_of_pages'] as int?;
          final publishDate = bookData['publish_date'] as String?;
          int? publishYear;
          if (publishDate != null) {
            final match = RegExp(r'\b\d{4}\b').firstMatch(publishDate);
            if (match != null) {
              publishYear = int.tryParse(match.group(0)!);
            }
          }

          String? coverUrl;
          if (bookData['cover'] != null) {
            coverUrl = bookData['cover']['large'] ??
                bookData['cover']['medium'] ??
                bookData['cover']['small'];
            if (coverUrl != null && coverUrl.startsWith('http://')) {
              coverUrl = coverUrl.replaceFirst('http://', 'https://');
            }
          }
          final olExtra = await _fetchOpenLibraryExtra(isbn);
          final description = (olExtra['description'] as String?) ?? '';
          coverUrl ??= await _searchGoogleBooksCover(isbn: isbn, title: title, author: author);
          coverUrl ??= 'https://covers.openlibrary.org/b/isbn/$isbn-M.jpg?default=false';

          return Book(
            id: 'book_${DateTime.now().millisecondsSinceEpoch}',
            isbn: isbn,
            title: title,
            author: author,
            description: description,
            coverUrl: coverUrl,
            pageCount: numberOfPages,
            publishYear: publishYear,
            categories: ['Literatura'],
            condition: BookCondition.veryGood,
          );
        }
      }
    } catch (e) {
      debugPrint('OpenLibrary lookup failed: $e');
    }

    // 6) Fallback book with the ISBN so user can still add it
    return Book(
      id: 'book_${DateTime.now().millisecondsSinceEpoch}',
      isbn: isbn,
      title: 'Książka ISBN: $isbn',
      author: 'Autor do uzupełnienia',
      description: 'Zeskanowano kod ISBN: $isbn. Możesz edytować tytuł i dane książki.',
      coverUrl: 'https://covers.openlibrary.org/b/isbn/$isbn-M.jpg?default=false',
      condition: BookCondition.veryGood,
    );
  }

  static Future<Book?> _lookupViaBackend(String isbn) async {
    try {
      final base = ApiService.baseUrl.endsWith('/')
          ? ApiService.baseUrl.substring(0, ApiService.baseUrl.length - 1)
          : ApiService.baseUrl;
      final uri = Uri.parse('$base/api/isbn/$isbn');
      final response = await _httpGet(uri, const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final data = json.decode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        if (data['found'] == true && data['book'] is Map<String, dynamic>) {
          final b = data['book'] as Map<String, dynamic>;
          final title = (b['title'] as String?)?.trim() ?? '';
          if (title.isEmpty) return null;
          final rawCats = b['categories'] as List<dynamic>?;
          final categories = rawCats
                  ?.map((e) => e.toString())
                  .where((e) => e.isNotEmpty)
                  .toList() ??
              ['Literatura'];
          return Book(
            id: 'book_${DateTime.now().millisecondsSinceEpoch}',
            isbn: isbn,
            title: title,
            author: (b['author'] as String?)?.trim().isNotEmpty == true
                ? (b['author'] as String).trim()
                : 'Autor nieznany',
            description: (b['description'] as String?)?.trim() ?? '',
            coverUrl: b['coverUrl'] as String?,
            publisher: b['publisher'] as String?,
            publishYear: b['publishYear'] is int ? b['publishYear'] as int : null,
            pageCount: b['pageCount'] is int ? b['pageCount'] as int : null,
            categories: categories.isNotEmpty ? categories : ['Literatura'],
            condition: BookCondition.veryGood,
          );
        }
      }
    } catch (e) {
      debugPrint('Backend ISBN lookup failed: $e');
    }
    return null;
  }

  static Future<Map<String, dynamic>?> _fetchGoogleBooksVolume(String query) async {
    try {
      final googleUrl = Uri.parse(
        'https://www.googleapis.com/books/v1/volumes?q=$query&maxResults=3',
      );
      final response = await _httpGet(googleUrl, const Duration(seconds: 5));
      if (response.statusCode != 200) return null;

      final data = json.decode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final items = data['items'] as List<dynamic>?;
      if (items == null || items.isEmpty) return null;

      Map<String, dynamic>? best;
      int bestScore = -1;

      for (final item in items) {
        final volumeInfo = (item as Map<String, dynamic>)['volumeInfo'] as Map<String, dynamic>? ?? {};
        final title = volumeInfo['title'] as String?;
        final authors = (volumeInfo['authors'] as List<dynamic>?)?.join(', ');
        final description = (volumeInfo['description'] as String?)?.trim() ?? '';
        String? coverUrl;
        if (volumeInfo['imageLinks'] != null) {
          coverUrl = (volumeInfo['imageLinks']['thumbnail'] ??
              volumeInfo['imageLinks']['smallThumbnail']) as String?;
          if (coverUrl != null && coverUrl.startsWith('http://')) {
            coverUrl = coverUrl.replaceFirst('http://', 'https://');
          }
        }
        final score = (description.isNotEmpty ? 2 : 0) +
            (coverUrl != null ? 2 : 0) +
            (title != null && title.isNotEmpty ? 1 : 0);
        if (score > bestScore) {
          bestScore = score;
          final publishedDate = volumeInfo['publishedDate'] as String?;
          int? publishYear;
          if (publishedDate != null && publishedDate.length >= 4) {
            publishYear = int.tryParse(publishedDate.substring(0, 4));
          }
          final categories = (volumeInfo['categories'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .toList() ??
              <String>[];
          best = {
            'title': title,
            'author': authors,
            'description': description,
            'coverUrl': coverUrl,
            'publisher': volumeInfo['publisher'] as String?,
            'pageCount': volumeInfo['pageCount'] as int?,
            'publishYear': publishYear,
            'categories': categories,
          };
        }
      }
      return best;
    } catch (e) {
      debugPrint('Google Books lookup failed: $e');
      return null;
    }
  }

  static Future<Map<String, dynamic>> _fetchOpenLibraryExtra(String isbn) async {
    String description = '';
    String? coverUrl;
    try {
      final editionRes = await _httpGet(
        Uri.parse('https://openlibrary.org/isbn/$isbn.json'),
        const Duration(seconds: 4),
      );
      if (editionRes.statusCode == 200) {
        final ed = json.decode(utf8.decode(editionRes.bodyBytes)) as Map<String, dynamic>;
        final rawDesc = ed['description'];
        if (rawDesc is String) {
          description = rawDesc.trim();
        } else if (rawDesc is Map && rawDesc['value'] is String) {
          description = (rawDesc['value'] as String).trim();
        }
        if (ed['covers'] is List && (ed['covers'] as List).isNotEmpty) {
          final coverId = (ed['covers'] as List).first;
          if (coverId != null) {
            coverUrl = 'https://covers.openlibrary.org/b/id/$coverId-L.jpg?default=false';
          }
        }
        if (description.isEmpty && ed['works'] is List && (ed['works'] as List).isNotEmpty) {
          final workKey = (ed['works'] as List).first['key'];
          if (workKey is String && workKey.isNotEmpty) {
            final workRes = await _httpGet(
              Uri.parse('https://openlibrary.org$workKey.json'),
              const Duration(seconds: 3),
            );
            if (workRes.statusCode == 200) {
              final work = json.decode(utf8.decode(workRes.bodyBytes)) as Map<String, dynamic>;
              final wDesc = work['description'];
              if (wDesc is String) {
                description = wDesc.trim();
              } else if (wDesc is Map && wDesc['value'] is String) {
                description = (wDesc['value'] as String).trim();
              }
            }
          }
        }
      }
    } catch (_) {}
    return {'description': description, 'coverUrl': coverUrl};
  }

  static const String placeholderIsbn = '9788300000000';

  static bool needsDescriptionEnrichment(Book book) {
    final desc = book.description.trim();
    if (desc.isEmpty) return true;
    if (desc.startsWith('Książka:') && desc.contains('autor:')) return true;
    return desc.length < 40;
  }

  static String _cleanDescriptionQueryPart(String raw) {
    return raw
        .replaceAll(RegExp(r'[/]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _stripHtml(String raw) {
    return raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static bool isLikelyPolish(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    if (RegExp(r'[ąćęłńóśźżĄĆĘŁŃÓŚŹŻ]').hasMatch(trimmed)) return true;
    return RegExp(
      r'\b(jest|sie|przez|powiesc|ksiazka|ktory|ktora|ktore|oraz|jako|dla|jego|jej|swiata|historia|opowiesc|autorstwa)\b',
      caseSensitive: false,
    ).hasMatch(trimmed);
  }

  static Future<String?> _translateToPolish(String raw) async {
    final cleaned = _stripHtml(raw);
    if (cleaned.isEmpty) return null;
    if (isLikelyPolish(cleaned)) return cleaned;

    final truncated =
        cleaned.length > 1800 ? '${cleaned.substring(0, 1800)}...' : cleaned;
    try {
      final uri = Uri.parse(
        'https://translate.googleapis.com/translate_a/single'
        '?client=gtx&sl=auto&tl=pl&dt=t&q=${Uri.encodeQueryComponent(truncated)}',
      );
      final res = await _httpGet(uri, const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data is List && data.isNotEmpty && data[0] is List) {
          final translated = (data[0] as List)
              .whereType<List>()
              .map((part) => part.isNotEmpty && part[0] is String ? part[0] as String : '')
              .join()
              .trim();
          if (translated.length >= 20) return translated;
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _fetchGoogleBooksDescription(
    String query, {
    String? langRestrict,
  }) async {
    try {
      final langParam = langRestrict != null ? '&langRestrict=$langRestrict' : '';
      final gbUri = Uri.parse(
        'https://www.googleapis.com/books/v1/volumes?q=$query&maxResults=1$langParam',
      );
      final res = await _httpGet(gbUri, const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data =
            jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final items = data['items'] as List<dynamic>?;
        if (items != null && items.isNotEmpty) {
          final volumeInfo =
              (items.first as Map<String, dynamic>)['volumeInfo']
                  as Map<String, dynamic>?;
          final desc = volumeInfo?['description'] as String?;
          if (desc != null && desc.trim().length >= 30) {
            return _stripHtml(desc);
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _fetchDescriptionViaBackend({
    required String isbn,
    required bool hasRealIsbn,
    required String title,
    required String author,
  }) async {
    try {
      final base = ApiService.baseUrl.endsWith('/')
          ? ApiService.baseUrl.substring(0, ApiService.baseUrl.length - 1)
          : ApiService.baseUrl;
      final params = <String, String>{};
      if (hasRealIsbn) params['isbn'] = isbn;
      if (title.isNotEmpty) params['title'] = title;
      if (author.isNotEmpty) params['author'] = author;
      if (params.isEmpty) return null;

      final uri = Uri.parse('$base/api/books/description')
          .replace(queryParameters: params);
      final res = await _httpGet(uri, const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data =
            jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        if (data['found'] == true) {
          final desc = data['description'] as String?;
          if (desc != null && desc.trim().length >= 30) {
            return _stripHtml(desc);
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _fetchPolishWikiSummary(String pageTitle) async {
    try {
      final wikiUri = Uri.parse(
        'https://pl.wikipedia.org/api/rest_v1/page/summary/${Uri.encodeComponent(pageTitle.replaceAll(' ', '_'))}',
      );
      final res = await _httpGet(wikiUri, const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data =
            jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final type = data['type'] as String?;
        final extract = data['extract'] as String?;
        if (type == 'standard' &&
            extract != null &&
            extract.trim().length >= 60) {
          return extract.trim();
        }
      }
    } catch (_) {}
    return null;
  }

  /// Automatically fetches a book description using curated catalog, backend proxy,
  /// Google Books, OpenLibrary, and Polish Wikipedia (with search fallback).
  static Future<String?> fetchBookDescription(Book book) async {
    final cleanIsbn = normalizeIsbn(book.isbn);
    final hasRealIsbn = cleanIsbn.length >= 10 && cleanIsbn != placeholderIsbn;
    final cleanTitle = _cleanDescriptionQueryPart(book.title);
    final cleanAuthor = _cleanDescriptionQueryPart(book.author);

    // 0. Instant match in curated preset catalog
    for (final preset in demoIsbns) {
      final presetDesc = preset.description?.trim() ?? '';
      if (presetDesc.length < 30) continue;
      if (hasRealIsbn && normalizeIsbn(preset.isbn) == cleanIsbn) {
        return presetDesc;
      }
      if (cleanTitle.isNotEmpty &&
          preset.title.toLowerCase() == cleanTitle.toLowerCase() &&
          (cleanAuthor.isEmpty ||
              preset.author.toLowerCase().contains(cleanAuthor.toLowerCase()) ||
              cleanAuthor.toLowerCase().contains(preset.author.toLowerCase()))) {
        return presetDesc;
      }
    }

    // 1. Backend proxy (/api/books/description) - CORS-free and avoids client rate limits
    final backendDesc = await _fetchDescriptionViaBackend(
      isbn: cleanIsbn,
      hasRealIsbn: hasRealIsbn,
      title: cleanTitle,
      author: cleanAuthor,
    );
    if (backendDesc != null) return backendDesc;

    // 2. Native Polish Google Books (by real ISBN first, then title + author)
    if (hasRealIsbn) {
      final byIsbnPl = await _fetchGoogleBooksDescription(
        'isbn:$cleanIsbn',
        langRestrict: 'pl',
      );
      if (byIsbnPl != null && isLikelyPolish(byIsbnPl)) return byIsbnPl;
    }

    final hasAuthor = cleanAuthor.isNotEmpty &&
        !cleanAuthor.toLowerCase().contains('nieznan');
    final titleAuthorQuery = hasAuthor
        ? 'intitle:${Uri.encodeQueryComponent(cleanTitle)}+inauthor:${Uri.encodeQueryComponent(cleanAuthor)}'
        : 'intitle:${Uri.encodeQueryComponent(cleanTitle)}';

    if (cleanTitle.isNotEmpty) {
      final byTitlePl = await _fetchGoogleBooksDescription(
        titleAuthorQuery,
        langRestrict: 'pl',
      );
      if (byTitlePl != null && isLikelyPolish(byTitlePl)) return byTitlePl;
    }

    // 3. Native Polish Wikipedia summary + search fallback
    if (cleanTitle.isNotEmpty) {
      final directWiki = await _fetchPolishWikiSummary(cleanTitle);
      if (directWiki != null) return directWiki;

      try {
        final searchQuery = [
          cleanTitle,
          if (hasAuthor) cleanAuthor,
          'powieść',
        ].join(' ');
        final searchUri = Uri.parse(
          'https://pl.wikipedia.org/w/api.php?action=query&list=search&srsearch=${Uri.encodeQueryComponent(searchQuery)}&format=json&origin=*&srlimit=5',
        );
        final res = await _httpGet(searchUri, const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data =
              jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          final queryMap = data['query'] as Map<String, dynamic>?;
          final hits = queryMap?['search'] as List<dynamic>? ?? [];
          final lowerTitle = cleanTitle.toLowerCase();
          final lowerAuthor = cleanAuthor.toLowerCase();

          final sortedHits = List<Map<String, dynamic>>.from(
            hits.whereType<Map<String, dynamic>>(),
          )..sort((a, b) {
              final aTitle = (a['title'] as String? ?? '').toLowerCase();
              final bTitle = (b['title'] as String? ?? '').toLowerCase();
              final aMatch = aTitle.contains(lowerTitle) ? 1 : 0;
              final bMatch = bTitle.contains(lowerTitle) ? 1 : 0;
              return bMatch - aMatch;
            });

          for (final hit in sortedHits) {
            final hitTitle = (hit['title'] as String? ?? '').trim();
            if (hitTitle.isEmpty) continue;
            if (lowerAuthor.isNotEmpty &&
                hitTitle.toLowerCase() == lowerAuthor) {
              continue;
            }
            final summary = await _fetchPolishWikiSummary(hitTitle);
            if (summary != null) return summary;
          }
        }
      } catch (_) {}
    }

    // 4. Fallback to any-language Google Books / OpenLibrary and translate to Polish
    String? rawFallback;
    if (hasRealIsbn) {
      rawFallback = await _fetchGoogleBooksDescription('isbn:$cleanIsbn');
    }
    if (rawFallback == null && cleanTitle.isNotEmpty) {
      rawFallback = await _fetchGoogleBooksDescription(titleAuthorQuery);
    }
    if (rawFallback == null && hasRealIsbn) {
      final olExtra = await _fetchOpenLibraryExtra(cleanIsbn);
      final olDesc = (olExtra['description'] as String? ?? '').trim();
      if (olDesc.length >= 30) {
        rawFallback = _stripHtml(olDesc);
      }
    }
    if (rawFallback == null && cleanTitle.isNotEmpty) {
      try {
        final q = cleanAuthor.isNotEmpty ? '$cleanTitle $cleanAuthor' : cleanTitle;
        final olSearchUri = Uri.parse(
          'https://openlibrary.org/search.json?q=${Uri.encodeQueryComponent(q)}&limit=3',
        );
        final res = await _httpGet(olSearchUri, const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data =
              jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          final docs = data['docs'] as List<dynamic>?;
          if (docs != null) {
            for (final doc in docs) {
              final workKey = (doc as Map<String, dynamic>)['key'] as String?;
              if (workKey == null || !workKey.startsWith('/works/')) continue;
              final workRes = await _httpGet(
                Uri.parse('https://openlibrary.org$workKey.json'),
                const Duration(seconds: 4),
              );
              if (workRes.statusCode == 200) {
                final workData =
                    jsonDecode(utf8.decode(workRes.bodyBytes)) as Map<String, dynamic>;
                final rawDesc = workData['description'];
                String? parsed;
                if (rawDesc is String) {
                  parsed = rawDesc;
                } else if (rawDesc is Map<String, dynamic>) {
                  parsed = rawDesc['value'] as String?;
                }
                if (parsed != null && parsed.trim().length >= 30) {
                  rawFallback = _stripHtml(parsed);
                  break;
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    if (rawFallback != null) {
      return await _translateToPolish(rawFallback);
    }

    return null;
  }

  /// Helper to search Google Books for cover thumbnail by ISBN and by title+author
  static Future<String?> _searchGoogleBooksCover({
    required String isbn,
    String? title,
    String? author,
  }) async {
    final byIsbn = await _fetchGoogleBooksVolume('isbn:$isbn');
    if (byIsbn != null && byIsbn['coverUrl'] != null) {
      return byIsbn['coverUrl'] as String;
    }

    if (title != null && title.trim().isNotEmpty && !title.contains('ISBN:')) {
      final cleanTitle = Uri.encodeComponent(title.trim());
      final authorQuery = (author != null &&
              author.trim().isNotEmpty &&
              !author.toLowerCase().contains('nieznan'))
          ? '+inauthor:${Uri.encodeComponent(author.trim())}'
          : '';
      final byTitle = await _fetchGoogleBooksVolume('intitle:$cleanTitle$authorQuery');
      if (byTitle != null && byTitle['coverUrl'] != null) {
        return byTitle['coverUrl'] as String;
      }
    }

    return null;
  }
}
